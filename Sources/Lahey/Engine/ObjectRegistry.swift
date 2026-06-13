// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import Foundation
import Darwin

/// The extensibility seam: maps an object name + arguments to a value provider.
/// This is the Swift analog of Conky's `construct_text_object`
/// (`../conky/src/core.cc`) and the `OBJ` / `OBJ_ARG` macro family.
///
/// Every Conky object — `${cpu}`, `${mem}`, `${fs_used /}`, `${time %H:%M}`,
/// `${battery}`, bars/graphs/gauges, `${if_*}` conditionals — registers here.
/// The authoritative list to port against is `../conky/doc/variables.yaml`.
struct ObjectContext {
    /// The argument string after the object name, if any (e.g. "/" in `${fs_used /}`).
    let argument: String?
    // Future: access to the active DataSources, the color/font stack, etc.
}

/// What an object can emit. Conky objects are not all plain text — many render
/// bars, gauges, or graphs — so this is a small render-fragment enum, not `String`.
enum ObjectValue: Equatable {
    case text(String)
    case bar(fraction: Double)          // 0...1
    case gauge(fraction: Double)        // 0...1, ring
    case graph(history: [Double])       // scrolling history
    case color(Color?)                  // style change: nil = reset to default
    case outlineColor(Color?)           // text outline color: nil = no outline
    case shadeColor(Color?)             // text shadow color: nil = no shadow
    case font(FontSpec?)                // style change: nil = reset to default
    case align(AlignKind, Double)       // align the rest of the line (offset px)
    case offset(Double)                 // advance cursor right by px
    case goto(Double)                   // cursor to absolute x = px
    case voffset(Double)                // add px of vertical space
    case hr(Double)                     // horizontal rule of given thickness
    case tab(width: Double, start: Double)   // advance cursor to the next tab stop
    case stippledHr(thickness: Double, space: Double, width: Double)  // dashed rule
    case image(ImageSpec)               // render an image (inline or absolute)
    case none
}

protocol LaheyObject {
    /// Object name without the `$`/braces (e.g. "time", "cpu", "fs_used").
    static var name: String { get }
    func evaluate(_ context: ObjectContext) -> ObjectValue
}

/// A boolean predicate for `${if_* args}` conditionals (e.g. `if_existing`,
/// `if_empty`). `registry` is passed so predicates that evaluate their argument
/// as a sub-template (like `if_empty`) can resolve nested objects.
protocol LaheyCondition {
    func test(argument: String?, registry: ObjectRegistry) -> Bool
}

/// Registry of available objects, keyed by name.
final class ObjectRegistry {
    private var objects: [String: LaheyObject] = [:]
    private var conditions: [String: LaheyCondition] = [:]

    func register(_ object: LaheyObject, as name: String) {
        objects[name] = object
    }

    func object(named name: String) -> LaheyObject? {
        objects[name]
    }

    func registerCondition(_ condition: LaheyCondition, as name: String) {
        conditions[name] = condition
    }

    func condition(named name: String) -> LaheyCondition? {
        conditions[name]
    }

    /// Builds a registry with the objects implemented so far.
    /// More objects added per the parity matrix (`docs/parity-matrix.md`).
    static func standard() -> ObjectRegistry {
        let registry = ObjectRegistry()
        registry.register(TimeObject(), as: TimeObject.name)
        registry.register(UTimeObject(), as: UTimeObject.name)
        registry.register(TZTimeObject(), as: TZTimeObject.name)
        registry.register(FontObject(), as: FontObject.name)
        registry.register(AlignObject(kind: .right), as: "alignr")
        registry.register(AlignObject(kind: .center), as: "alignc")
        registry.register(OffsetObject(), as: "offset")
        registry.register(GotoObject(), as: "goto")
        registry.register(VoffsetObject(), as: "voffset")
        registry.register(HrObject(), as: "hr")
        registry.register(TabObject(), as: "tab")
        registry.register(StippledHrObject(), as: "stippled_hr")
        registry.register(ImageObject(), as: "image")
        registry.register(CurlObject(), as: "curl")
        registry.register(StockObject(), as: "stock")
        registry.register(ExecObject(), as: "exec")
        registry.register(ExeciObject(), as: "execi")
        registry.register(FormatTimeObject(), as: FormatTimeObject.name)
        registry.registerCondition(IfExistingCondition(), as: "if_existing")
        registry.registerCondition(IfEmptyCondition(), as: "if_empty")
        return registry
    }
}

/// `${time [strftime-format]}` — local time formatted with the C `strftime`
/// grammar, matching Conky's `${time}` (`../conky/doc/variables.yaml`,
/// `../conky/src/data/timeinfo.cc`).
private struct TimeObject: LaheyObject {
    static let name = "time"
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        let format = context.argument.map { $0.isEmpty ? defaultFormat : $0 } ?? defaultFormat
        return .text(strftimeLocal(format))
    }
    private var defaultFormat: String { "%a %b %e %H:%M:%S" }
}

/// `${utime [strftime-format]}` — current time in UTC, using `gmtime_r`.
/// Default format `%F %T` (scan_time / timeinfo.cc:53–56).
/// Matches `print_utime` (timeinfo.cc:90–95).
private struct UTimeObject: LaheyObject {
    static let name = "utime"
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        let fmt = context.argument.map { $0.isEmpty ? Self.defaultFormat : $0 } ?? Self.defaultFormat
        return .text(strftimeUTC(fmt))
    }
    private static let defaultFormat = "%F %T"
}

/// `${tztime timezone [strftime-format]}` — local time in the named timezone.
/// Argument: first token is a POSIX TZ name (e.g. `America/New_York`);
/// optional remainder is the strftime format (default `%F %T`).
/// Temporarily sets `TZ`, calls `tzset()`, then restores — matching
/// `scan_tztime` + `print_tztime` (timeinfo.cc:58–123).
private struct TZTimeObject: LaheyObject {
    static let name = "tztime"
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        let (tz, fmt) = parseTZTimeArg(context.argument)
        return .text(strftimeInTZ(fmt, tz: tz))
    }
}

/// Parse a `tztime` argument: `"timezone [format]"` → (tz, format).
/// Matches `scan_tztime` in timeinfo.cc:58–80.
func parseTZTimeArg(_ arg: String?) -> (tz: String?, fmt: String) {
    guard let arg = arg, !arg.isEmpty else { return (nil, "%F %T") }
    let parts = arg.trimmingCharacters(in: .whitespaces)
        .split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
    switch parts.count {
    case 2:  return (String(parts[0]), String(parts[1]))
    case 1:  return (String(parts[0]), "%F %T")
    default: return (nil, "%F %T")
    }
}

/// Format the current local time with a C `strftime` format string.
func strftimeLocal(_ format: String, date: Date = Date()) -> String {
    var t = time_t(date.timeIntervalSince1970)
    var tmValue = tm()
    localtime_r(&t, &tmValue)
    var buffer = [CChar](repeating: 0, count: 256)
    let written = strftime(&buffer, buffer.count, format, &tmValue)
    return written > 0 ? String(cString: buffer) : ""
}

/// Format the current UTC time with a C `strftime` format string.
/// Uses `gmtime_r` — matches `print_utime` (timeinfo.cc:90–95).
func strftimeUTC(_ format: String, date: Date = Date()) -> String {
    var t = time_t(date.timeIntervalSince1970)
    var tmValue = tm()
    gmtime_r(&t, &tmValue)
    var buffer = [CChar](repeating: 0, count: 256)
    let written = strftime(&buffer, buffer.count, format, &tmValue)
    return written > 0 ? String(cString: buffer) : ""
}

/// Format local time in the given timezone (nil = current local TZ).
/// Temporarily adjusts the `TZ` env var and restores it after — matching
/// `print_tztime` (timeinfo.cc:98–123). Not thread-safe (env var mutation).
func strftimeInTZ(_ format: String, tz: String?, date: Date = Date()) -> String {
    let oldTZ: String? = getenv("TZ").map { String(cString: $0) }
    if let tz = tz {
        setenv("TZ", tz, 1)
        tzset()
    }
    var t = time_t(date.timeIntervalSince1970)
    var tmValue = tm()
    localtime_r(&t, &tmValue)
    var buffer = [CChar](repeating: 0, count: 256)
    let written = strftime(&buffer, buffer.count, format, &tmValue)
    let result = written > 0 ? String(cString: buffer) : ""
    if tz != nil {
        if let old = oldTZ { setenv("TZ", old, 1) } else { unsetenv("TZ") }
        tzset()
    }
    return result
}

/// `${format_time seconds "format"}` — render a duration (given in seconds) with
/// Conky's escape grammar. Faithful port of `do_format_time`
/// (`../conky/src/data/timeinfo.cc:154–315`).
///
/// In the double-quoted format, `\w \d \h \m \s` expand to weeks/days/hours/
/// minutes/seconds; `\S<n>` shows seconds with `n` decimal places, `\Sx` shows
/// all decimals with trailing zeros trimmed; `\( \) \\` are literal `( ) \`.
/// Text inside `(...)` is hidden when a unit it references is 0. Omitting a unit
/// folds its value down into the next-lower unit that *is* shown.
///
/// Conky gates this on the `times_in_seconds` config setting (timeinfo.cc:163);
/// Lahey does not yet model config settings, so the grammar is always available.
struct FormatTimeObject: LaheyObject {
    static let name = "format_time"
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        .text(formatTime(context.argument ?? ""))
    }
}

/// Parse a leading `strtod`-style double from `s`; returns the value and the
/// number of UTF-8 bytes consumed, or nil if no number is present
/// (matches the `obj->data.s != currentchar` guard at timeinfo.cc:170).
private func parseLeadingDouble(_ s: String) -> (value: Double, consumed: Int)? {
    return s.withCString { cstr -> (Double, Int)? in
        var end: UnsafeMutablePointer<CChar>? = nil
        errno = 0
        let v = strtod(cstr, &end)
        guard let endPtr = end, errno == 0,
              UnsafePointer(endPtr) != cstr else { return nil }
        return (v, cstr.distance(to: UnsafePointer(endPtr)))
    }
}

/// Port of `do_format_time` (timeinfo.cc:154–315). Operates on UTF-8 bytes to
/// mirror Conky's `char*` walk exactly.
func formatTime(_ arg: String) -> String {
    let bs = Array(arg.utf8)
    let q = UInt8(ascii: "\""), bsl = UInt8(ascii: "\\")

    // Leading seconds value (timeinfo.cc:169–170).
    guard let (secondsValue, consumed) = parseLeadingDouble(arg),
          secondsValue.isFinite else { return "" }

    // Skip to the opening quote (timeinfo.cc:171–173). No quote → no format.
    var i = consumed
    while i < bs.count && bs[i] != q { i += 1 }
    guard i < bs.count else { return "" }
    i += 1
    let fmtStart = i

    // Break the duration into units (timeinfo.cc:174–181).
    var seconds = secondsValue
    var minutes = Int(seconds / 60); seconds -= Double(minutes) * 60
    var hours = minutes / 60; minutes %= 60
    var days = hours / 24; hours %= 24
    let weeks = days / 7; days %= 7

    // First pass: which units appear in the format (timeinfo.cc:182–202).
    var showWeeks = false, showDays = false, showHours = false, showMinutes = false
    var t = fmtStart
    while t < bs.count && bs[t] != q {
        if bs[t] == bsl && t + 1 < bs.count {
            switch bs[t + 1] {
            case bsl: t += 1
            case UInt8(ascii: "w"): showWeeks = true
            case UInt8(ascii: "d"): showDays = true
            case UInt8(ascii: "h"): showHours = true
            case UInt8(ascii: "m"): showMinutes = true
            default: break
            }
        }
        t += 1
    }
    // Fold omitted higher units into the next-lower one (timeinfo.cc:203–206).
    if !showWeeks { days += weeks * 7 }
    if !showDays { hours += days * 24 }
    if !showHours { minutes += hours * 60 }
    if !showMinutes { seconds += Double(minutes) * 60 }

    // Output pass (timeinfo.cc:208–305).
    var out = [UInt8]()
    func emit(_ s: String) { out.append(contentsOf: Array(s.utf8)) }
    var hide = false
    i = fmtStart
    while i < bs.count && bs[i] != q {
        let c = bs[i]
        if c == bsl && !hide {
            i += 1
            guard i < bs.count else { break }
            switch bs[i] {
            case UInt8(ascii: "w"): emit(String(weeks))
            case UInt8(ascii: "d"): emit(String(days))
            case UInt8(ascii: "h"): emit(String(hours))
            case UInt8(ascii: "m"): emit(String(minutes))
            case UInt8(ascii: "s"): emit(String(Int(seconds)))
            case UInt8(ascii: "S"):
                i += 1
                if i < bs.count && bs[i] >= UInt8(ascii: "0") && bs[i] <= UInt8(ascii: "9") {
                    let prec = Int(bs[i] - UInt8(ascii: "0"))
                    emit(String(format: "%.\(prec)f", seconds))
                } else if i < bs.count && bs[i] == UInt8(ascii: "x") {
                    if seconds == Double(Int(seconds)) {
                        emit(String(Int(seconds)))
                    } else {
                        var s = String(format: "%.9f", seconds)
                        while s.hasSuffix("0") || s.hasSuffix(".") { s.removeLast() }
                        emit(s)
                    }
                } else {
                    i -= 1  // no precision digit: Conky logs and backs up (timeinfo.cc:244)
                }
            case bsl, UInt8(ascii: "("), UInt8(ascii: ")"):
                out.append(bs[i])
            default:
                break  // unknown special char: Conky logs and emits nothing (timeinfo.cc:257)
            }
        } else if c == UInt8(ascii: "(") {
            // Hide the parenthesized run if a unit it names is 0 (timeinfo.cc:260–283).
            var p = i + 1
            while p < bs.count && bs[p] != UInt8(ascii: ")") {
                if bs[p - 1] == bsl {
                    switch bs[p] {
                    case UInt8(ascii: "w"): if weeks == 0 { hide = true }
                    case UInt8(ascii: "d"): if days == 0 { hide = true }
                    case UInt8(ascii: "h"): if hours == 0 { hide = true }
                    case UInt8(ascii: "m"): if minutes == 0 { hide = true }
                    case UInt8(ascii: "s"), UInt8(ascii: "S"): if seconds == 0 { hide = true }
                    default: break
                    }
                }
                p += 1
            }
        } else if c == UInt8(ascii: ")") {
            hide = false
        } else if !hide {
            out.append(c)
        }
        i += 1
    }
    return String(decoding: out, as: UTF8.self)
}
