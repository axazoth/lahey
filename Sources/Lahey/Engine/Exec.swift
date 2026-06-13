// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import Foundation

// `${exec}` / `${execi}` — run a shell command and substitute its output.
// Matches Conky's exec family (`../conky/src/exec.cc`, `variables.yaml`). Runs
// the user's own config command via /bin/sh, like Conky — synchronous, so a slow
// command stalls the tick (a known Conky footgun; `execi` mitigates by caching).

/// `${exec command}` — run `command` every tick; output is trimmed.
struct ExecObject: LaheyObject {
    static let name = "exec"
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        guard let command = context.argument, !command.isEmpty else { return .text("") }
        return .text(runShell(command))
    }
}

/// `${execi interval command}` — run at most once per `interval` seconds, caching
/// the result (keyed by command, so multiple `${execi}` don't clobber each other).
final class ExeciObject: LaheyObject {
    static let name = "execi"
    private var cache: [String: (ranAt: Date, output: String)] = [:]

    func evaluate(_ context: ObjectContext) -> ObjectValue {
        guard let argument = context.argument else { return .text("") }
        let parts = argument.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
        guard parts.count == 2, let interval = Double(parts[0]) else { return .text("") }
        let command = String(parts[1])

        let now = Date()
        if let entry = cache[command], now.timeIntervalSince(entry.ranAt) < interval {
            return .text(entry.output)
        }
        let output = runShell(command)
        cache[command] = (now, output)
        return .text(output)
    }
}

// MARK: - Exec with template parsing (execp)

/// `${execp command}` — run `command` every tick and parse its output as
/// conky.text, so the output may itself contain objects like `${color}` or
/// `${font}`. Mirrors `fill_p` with `obj->parse` set (`../conky/src/data/exec.cc:230-257`):
/// the command output is fed through `extract_variable_text_internal` +
/// `generate_text_internal`. Needs the registry back-ref (injected by Engine).
final class ExecpObject: LaheyObject {
    static let name = "execp"
    weak var registry: ObjectRegistry?

    func evaluate(_ context: ObjectContext) -> ObjectValue {
        guard let command = context.argument?.trimmingCharacters(in: .whitespaces), !command.isEmpty else {
            return .text("")
        }
        return .text(renderSubtemplate(runShell(command), registry: registry))
    }
}

/// `${execpi interval command}` — like `${execp}` but the command is re-run at
/// most once per `interval` seconds. The cached *raw* output is re-parsed every
/// tick (so time-varying objects inside it, e.g. `${time}`, stay live), matching
/// Conky's design where the sub-template is regenerated each tick (exec.cc:230-257).
final class ExecpiObject: LaheyObject {
    static let name = "execpi"
    weak var registry: ObjectRegistry?
    private var cache: [String: (ranAt: Date, output: String)] = [:]

    func evaluate(_ context: ObjectContext) -> ObjectValue {
        guard let (interval, command) = parseExeciArg(context.argument), !command.isEmpty else {
            return .text("")
        }
        let now = Date()
        let output: String
        if let entry = cache[command], now.timeIntervalSince(entry.ranAt) < interval {
            output = entry.output
        } else {
            output = runShell(command)
            cache[command] = (now, output)
        }
        return .text(renderSubtemplate(output, registry: registry))
    }
}

// MARK: - Threaded exec (texeci / texecpi)

/// `${texeci interval command}` / `${texecpi interval command}` — like `${execi}`
/// but the command runs in a background thread, so a slow command never stalls
/// the render tick (`../conky/src/core.cc:988-1001`: `obj->thread = true`).
/// `texecpi` additionally parses the output as conky.text (`obj->parse = true`),
/// like `${execpi}`. Each tick returns the most recent cached output immediately
/// and, if the interval has elapsed, dispatches the next run asynchronously.
final class TexeciObject: LaheyObject {
    static let name = "texeci"

    /// `texecpi` parses the output as a sub-template; `texeci` returns it raw.
    let parseOutput: Bool
    weak var registry: ObjectRegistry?

    private struct Entry { var output: String; var lastRun: Date; var running: Bool }
    private var cache: [String: Entry] = [:]
    private let lock = NSLock()
    private let queue = DispatchQueue(label: "org.lahey.texeci", attributes: .concurrent)

    init(parseOutput: Bool) { self.parseOutput = parseOutput }

    func evaluate(_ context: ObjectContext) -> ObjectValue {
        guard let (interval, command) = parseExeciArg(context.argument), !command.isEmpty else {
            return .text("")
        }
        let now = Date()
        lock.lock()
        let entry = cache[command]
        let current = entry?.output ?? ""
        // Run when there's no entry yet, or the interval has elapsed and a run
        // isn't already in flight (the `running` flag debounces re-dispatch).
        let shouldRun = entry == nil || (!entry!.running && now.timeIntervalSince(entry!.lastRun) >= interval)
        if shouldRun { cache[command] = Entry(output: current, lastRun: now, running: true) }
        lock.unlock()

        if shouldRun {
            queue.async { [weak self] in
                let output = runShell(command)
                guard let self else { return }
                self.lock.lock()
                self.cache[command] = Entry(output: output, lastRun: Date(), running: false)
                self.lock.unlock()
            }
        }
        return .text(parseOutput ? renderSubtemplate(current, registry: registry) : current)
    }
}

// MARK: - Exec graphics

/// Parse the leading double from shell output, mirroring `get_barnum` (exec.cc:202–218).
/// `sscanf(buf, "%lf", &barnum)` — failure or value outside [0, 100] → 0.0.
private func getBarNum(_ output: String) -> Double {
    let token = output.components(separatedBy: .whitespaces).first ?? output
    guard let value = Double(token), value >= 0.0, value <= 100.0 else { return 0.0 }
    return value
}

/// `${execbar command}` — run command every tick, parse numeric stdout 0..100 → bar.
/// exec.cc:947–951: obj->callbacks.barval = &execbarval; execbarval calls get_barnum.
struct ExecBarObject: LaheyObject {
    static let name = "execbar"
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        guard let command = context.argument?.trimmingCharacters(in: .whitespaces), !command.isEmpty else {
            return .bar(fraction: 0)
        }
        return .bar(fraction: getBarNum(runShell(command)) / 100)
    }
}

/// `${execgauge command}` — run command every tick, parse numeric stdout 0..100 → gauge.
/// exec.cc:960–964: same execbarval callback; rendered as a semicircular dial.
struct ExecGaugeObject: LaheyObject {
    static let name = "execgauge"
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        guard let command = context.argument?.trimmingCharacters(in: .whitespaces), !command.isEmpty else {
            return .gauge(fraction: 0)
        }
        return .gauge(fraction: getBarNum(runShell(command)) / 100)
    }
}

/// `${execgraph command}` — run command every tick, parse numeric stdout 0..100 → graph.
/// exec.cc:973–978: same execbarval callback; graph samples barnum/100 per tick.
/// History is keyed by command so multiple `${execgraph}` instances stay independent.
final class ExecGraphObject: LaheyObject {
    static let name = "execgraph"
    private let capacity: Int
    private var histories: [String: [Double]] = [:]

    init(capacity: Int = 60) { self.capacity = capacity }

    func evaluate(_ context: ObjectContext) -> ObjectValue {
        let command = context.argument?.trimmingCharacters(in: .whitespaces) ?? ""
        let value = command.isEmpty ? 0.0 : getBarNum(runShell(command)) / 100
        var history = histories[command] ?? []
        history.append(value)
        if history.count > capacity { history.removeFirst(history.count - capacity) }
        histories[command] = history
        return .graph(history: history)
    }
}

// MARK: - Execi graphics

/// Parse `"<interval> <command>"` — shared prefix format for execibar/execigauge/execigraph
/// (exec.cc:279-289: `sscanf(arg, "%f %n", &ed->interval, &n)` then cmd = arg + n).
private func parseExeciArg(_ argument: String?) -> (interval: Double, command: String)? {
    guard let arg = argument else { return nil }
    let parts = arg.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
    guard parts.count == 2, let interval = Double(parts[0]) else { return nil }
    return (interval, String(parts[1]))
}

/// `${execibar interval command}` — run at most once per `interval` seconds; parse 0..100 → bar.
/// exec.cc:953-957: exec_flag::interval | exec_flag::bar; same execbarval callback.
final class ExeciBarObject: LaheyObject {
    static let name = "execibar"
    private var cache: [String: (ranAt: Date, value: Double)] = [:]

    func evaluate(_ context: ObjectContext) -> ObjectValue {
        guard let (interval, command) = parseExeciArg(context.argument), !command.isEmpty else {
            return .bar(fraction: 0)
        }
        let now = Date()
        if let entry = cache[command], now.timeIntervalSince(entry.ranAt) < interval {
            return .bar(fraction: entry.value)
        }
        let value = getBarNum(runShell(command)) / 100
        cache[command] = (now, value)
        return .bar(fraction: value)
    }
}

/// `${execigauge interval command}` — run at most once per `interval` seconds; parse 0..100 → gauge.
/// exec.cc:967-971: exec_flag::interval | exec_flag::gauge; same execbarval callback.
final class ExeciGaugeObject: LaheyObject {
    static let name = "execigauge"
    private var cache: [String: (ranAt: Date, value: Double)] = [:]

    func evaluate(_ context: ObjectContext) -> ObjectValue {
        guard let (interval, command) = parseExeciArg(context.argument), !command.isEmpty else {
            return .gauge(fraction: 0)
        }
        let now = Date()
        if let entry = cache[command], now.timeIntervalSince(entry.ranAt) < interval {
            return .gauge(fraction: entry.value)
        }
        let value = getBarNum(runShell(command)) / 100
        cache[command] = (now, value)
        return .gauge(fraction: value)
    }
}

/// `${execigraph interval command}` — run at most once per `interval` seconds; parse 0..100 → graph.
/// exec.cc:980-985: exec_flag::interval | exec_flag::graph; same execbarval callback.
/// History is keyed by command so multiple `${execigraph}` instances stay independent.
final class ExeciGraphObject: LaheyObject {
    static let name = "execigraph"
    private let capacity: Int
    private var cache: [String: (ranAt: Date, value: Double)] = [:]
    private var histories: [String: [Double]] = [:]

    init(capacity: Int = 60) { self.capacity = capacity }

    func evaluate(_ context: ObjectContext) -> ObjectValue {
        let (interval, command): (Double, String)
        if let parsed = parseExeciArg(context.argument) {
            (interval, command) = parsed
        } else {
            (interval, command) = (0, "")
        }
        let now = Date()
        let value: Double
        if !command.isEmpty, let entry = cache[command], now.timeIntervalSince(entry.ranAt) < interval {
            value = entry.value
        } else {
            value = command.isEmpty ? 0.0 : getBarNum(runShell(command)) / 100
            if !command.isEmpty { cache[command] = (now, value) }
        }
        var history = histories[command] ?? []
        history.append(value)
        if history.count > capacity { history.removeFirst(history.count - capacity) }
        histories[command] = history
        return .graph(history: history)
    }
}

/// Run a command via `/bin/sh -c`, returning trimmed stdout (stderr discarded).
func runShell(_ command: String) -> String {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/bin/sh")
    process.arguments = ["-c", command]
    let pipe = Pipe()
    process.standardOutput = pipe
    process.standardError = FileHandle.nullDevice
    do {
        try process.run()
    } catch {
        return ""
    }
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    return String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
}
