// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import Foundation
import Darwin

// Objects whose argument is itself `conky.text`: Conky renders the argument with
// `evaluate(obj->data.s, …)` before acting on it, so `${lowercase ${nodename}}`
// lowercases the *resolved* host name, not the literal `${nodename}`. The shared
// seam here is a registry back-reference (injected by `Engine` after
// registration, the same pattern as `ScrollObject` / `IfEmptyCondition`): the
// argument is parsed as a sub-template and flattened to plain text, then the
// object's own rule is applied.

/// `${lowercase}` / `${uppercase}` / `${startcase}` / `${rstrip}` — evaluate the
/// argument as a sub-template, then apply an ASCII text transform. Mirrors
/// `print_lowercase` / `print_uppercase` / `print_startcase` /
/// `strip_trailing_whitespace` (`../conky/src/data/misc.cc:89-128`), which all
/// `evaluate()` first and then walk the bytes with C `tolower`/`toupper`/`isspace`
/// — so the case mapping is deliberately ASCII-only, matching Conky byte-for-byte.
final class TextTransformObject: LaheyObject {
    static let name = ""   // registered under explicit names by Engine

    /// Injected by Engine after registration; enables `${...}` in the argument.
    weak var registry: ObjectRegistry?
    private let transform: (String) -> String

    init(transform: @escaping (String) -> String) { self.transform = transform }

    func evaluate(_ context: ObjectContext) -> ObjectValue {
        guard let arg = context.argument, !arg.isEmpty else { return .text("") }
        return .text(transform(renderSubtemplate(arg, registry: registry)))
    }
}

/// `${eval string}` — evaluate the argument as conky.text, then evaluate the
/// result a second time. Faithful to `print_evaluate` (`../conky/src/common.cc`),
/// which calls `evaluate()` twice in succession (so `$`-objects produced by the
/// first pass are themselves expanded).
final class EvalObject: LaheyObject {
    static let name = "eval"
    weak var registry: ObjectRegistry?

    func evaluate(_ context: ObjectContext) -> ObjectValue {
        guard let arg = context.argument, !arg.isEmpty else { return .text("") }
        let pass1 = renderSubtemplate(arg, registry: registry)
        return .text(renderSubtemplate(pass1, registry: registry))
    }
}

/// `${catp file}` — read a file and evaluate its contents as conky.text. Mirrors
/// `print_catp` (`../conky/src/data/misc.cc:77-87`): `read_file` then a single
/// `evaluate()`. Differs from `${cat}`, which emits the file's bytes verbatim.
final class CatpObject: LaheyObject {
    static let name = "catp"
    weak var registry: ObjectRegistry?

    func evaluate(_ context: ObjectContext) -> ObjectValue {
        guard let path = context.argument?.trimmingCharacters(in: .whitespaces), !path.isEmpty,
              let contents = try? String(contentsOfFile: path, encoding: .utf8)
        else { return .text("") }
        return .text(renderSubtemplate(contents, registry: registry))
    }
}

/// `${uid_name uid}` / `${gid_name gid}` — resolve a numeric uid/gid to a
/// username/group name. Like all `*_name` objects, conky evaluates the argument
/// as conky.text first (`generate_text_internal(*obj->sub)`), so
/// `${uid_name ${pid_uid 1234}}` resolves the nested object, then `strtol(…, 10)`
/// parses the integer and `getpwuid`/`getgrgid` looks it up
/// (`../conky/src/data/user.cc:39-81`). Both POSIX calls are available on macOS
/// unrestricted. An empty/non-numeric argument, or an id with no passwd/group
/// entry, yields empty text — conky logs a warning and emits nothing.
final class UidNameObject: LaheyObject {
    static let name = "uid_name"
    weak var registry: ObjectRegistry?
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        guard let arg = context.argument, !arg.isEmpty else { return .text("") }
        let resolved = renderSubtemplate(arg, registry: registry)
        guard let id = parseLeadingLong(resolved),
              let pw = getpwuid(uid_t(truncatingIfNeeded: id)) else { return .text("") }
        return .text(String(cString: pw.pointee.pw_name))
    }
}

final class GidNameObject: LaheyObject {
    static let name = "gid_name"
    weak var registry: ObjectRegistry?
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        guard let arg = context.argument, !arg.isEmpty else { return .text("") }
        let resolved = renderSubtemplate(arg, registry: registry)
        guard let id = parseLeadingLong(resolved),
              let gr = getgrgid(gid_t(truncatingIfNeeded: id)) else { return .text("") }
        return .text(String(cString: gr.pointee.gr_name))
    }
}

/// Parse a leading `strtol`-style base-10 integer from `s`, mirroring conky's
/// `strtol(objbuf, &firstinvalid, 10)` guard (`user.cc:47-49`): the value is
/// accepted only when `errno == 0` and at least one character was consumed
/// (so an empty or non-numeric string is rejected). Trailing junk is ignored,
/// exactly as `strtol` stops at the first invalid digit.
private func parseLeadingLong(_ s: String) -> Int? {
    return s.withCString { cstr -> Int? in
        var end: UnsafeMutablePointer<CChar>? = nil
        errno = 0
        let v = strtol(cstr, &end, 10)
        guard let endPtr = end, errno == 0,
              UnsafePointer(endPtr) != cstr else { return nil }
        return v
    }
}

/// Render a string as a sub-template against `registry`, flattened to plain text.
/// Falls back to the raw string when no registry is wired (matching the
/// `ScrollObject` fallback). This is Lahey's analog of Conky's `evaluate()`;
/// also used by `${execp}` / `${execpi}` / `${combine}` to parse their inputs.
func renderSubtemplate(_ source: String, registry: ObjectRegistry?) -> String {
    guard let registry else { return source }
    return renderPlainText(TextTemplate(source: source).evaluate(registry: registry))
}

/// `${combine var1 var2}` — render `var1` and `var2` as sub-templates, then lay
/// `var2`'s lines to the right of `var1`'s, each left block padded to the widest
/// `var1` line and joined by the literal characters that sat between the two vars
/// in the argument. Faithful port of `parse_combine_arg` + `print_combine`
/// (`../conky/src/content/combine.cc`).
final class CombineObject: LaheyObject {
    static let name = "combine"
    weak var registry: ObjectRegistry?

    func evaluate(_ context: ObjectContext) -> ObjectValue {
        guard let arg = context.argument,
              let (left, sep, right) = Self.parseArg(arg) else { return .text("") }
        let leftRows = renderSubtemplate(left, registry: registry).components(separatedBy: "\n")
        let rightRows = renderSubtemplate(right, registry: registry).components(separatedBy: "\n")
        let longest = leftRows.map(\.count).max() ?? 0   // widest var1 line (combine.cc:133)

        var lines: [String] = []
        for row in 0..<max(leftRows.count, rightRows.count) {
            let l = row < leftRows.count ? leftRows[row] : ""
            var line = l + String(repeating: " ", count: max(0, longest - l.count))
            if row < rightRows.count { line += sep + rightRows[row] }
            lines.append(line)
        }
        return .text(lines.joined(separator: "\n"))
    }

    /// Split the argument into (var1, separation, var2) by locating two top-level
    /// `$`-variable spans, tracking `${}` nesting. Mirrors `parse_combine_arg`
    /// (combine.cc:42-69): a var ends when, at brace depth 0, the next character
    /// is below ASCII `0` (48) — i.e. a space or other non-name byte.
    static func parseArg(_ arg: String) -> (left: String, sep: String, right: String)? {
        let chars = Array(arg)
        var startvar = [-1, -1], endvar = [-1, -1]
        var depth = 0, j = 0, i = 0
        while i < chars.count && j < 2 {
            if startvar[j] == -1 {
                if chars[i] == "$" { startvar[j] = i }
            } else if endvar[j] == -1 {
                if chars[i] == "{" { depth += 1 }
                else if chars[i] == "}" { depth -= 1 }
                let next = (i + 1 < chars.count ? chars[i + 1].asciiValue : 0) ?? 0
                if depth == 0 && next < 48 { endvar[j] = i + 1; j += 1 }
            }
            i += 1
        }
        guard startvar[0] >= 0, endvar[0] >= 0, startvar[1] >= 0, endvar[1] >= 0 else { return nil }
        return (String(chars[startvar[0]..<endvar[0]]),
                String(chars[endvar[0]..<startvar[1]]),
                String(chars[startvar[1]..<endvar[1]]))
    }
}

// MARK: - ASCII transforms (match Conky's C `tolower`/`toupper`/`isspace`)

/// `tolower` over a string, ASCII-only (only `A`–`Z` change) — misc.cc:103-109.
func asciiLowercased(_ s: String) -> String {
    String(String.UnicodeScalarView(s.unicodeScalars.map { scalar in
        (scalar.value >= 65 && scalar.value <= 90)
            ? Unicode.Scalar(scalar.value + 32)! : scalar
    }))
}

/// `toupper` over a string, ASCII-only (only `a`–`z` change) — misc.cc:111-117.
func asciiUppercased(_ s: String) -> String {
    String(String.UnicodeScalarView(s.unicodeScalars.map { scalar in
        (scalar.value >= 97 && scalar.value <= 122)
            ? Unicode.Scalar(scalar.value - 32)! : scalar
    }))
}

/// `print_startcase` (misc.cc:89-101): the first non-space character of each
/// whitespace-delimited word is uppercased, the rest of the word lowercased.
/// Word boundary is C `isspace` (space, tab, newline, vtab, formfeed, return).
func asciiStartcase(_ s: String) -> String {
    var out = String.UnicodeScalarView()
    var atWordStart = true
    for scalar in s.unicodeScalars {
        if isAsciiSpace(scalar) {
            atWordStart = true
            out.append(scalar)
        } else {
            let v = scalar.value
            if atWordStart {
                out.append((v >= 97 && v <= 122) ? Unicode.Scalar(v - 32)! : scalar)
            } else {
                out.append((v >= 65 && v <= 90) ? Unicode.Scalar(v + 32)! : scalar)
            }
            atWordStart = false
        }
    }
    return String(out)
}

/// `strip_trailing_whitespace` (misc.cc:119-128): drop trailing C-`isspace` bytes.
func asciiRstrip(_ s: String) -> String {
    var scalars = Array(s.unicodeScalars)
    while let last = scalars.last, isAsciiSpace(last) { scalars.removeLast() }
    return String(String.UnicodeScalarView(scalars))
}

/// C `isspace` for the ASCII range: space and `\t \n \v \f \r`.
private func isAsciiSpace(_ scalar: Unicode.Scalar) -> Bool {
    scalar.value == 0x20 || (scalar.value >= 0x09 && scalar.value <= 0x0D)
}
