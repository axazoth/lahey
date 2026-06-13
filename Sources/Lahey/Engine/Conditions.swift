// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import Foundation

// Conditional predicates for `${if_*} … ${else} … ${endif}`. See
// `../conky/doc/variables.yaml` (if_existing, if_empty, …). `TextTemplate`
// includes/excludes the enclosed fragments per the predicate result.

/// `${if_existing path}` — true if `path` exists on disk. Conky also supports an
/// optional second argument (a string the file must contain); SLICE: path-only.
struct IfExistingCondition: LaheyCondition {
    func test(argument: String?, registry: ObjectRegistry) -> Bool {
        guard let path = argument?.trimmingCharacters(in: .whitespaces), !path.isEmpty else {
            return false
        }
        return FileManager.default.fileExists(atPath: path)
    }
}

/// `${if_empty expr}` — true if `expr` (which may itself contain `${...}`) renders
/// to empty / whitespace-only. The argument is evaluated as a sub-template.
struct IfEmptyCondition: LaheyCondition {
    func test(argument: String?, registry: ObjectRegistry) -> Bool {
        let rendered = renderPlainText(TextTemplate(source: argument ?? "").evaluate(registry: registry))
        return rendered.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

/// `${if_running process}` — true if a process with the given name is running.
/// Checks all p_comm names from the KERN_PROC_ALL list, mirroring conky's
/// `is_process_running` → `get_process_by_name` (top.cc:131–146).
/// darwin.mm macOS branch uses `if_running_iftest` (core.cc:1147).
struct IfRunningCondition: LaheyCondition {
    let source: ProcessSource
    func test(argument: String?, registry: ObjectRegistry) -> Bool {
        guard let name = argument?.trimmingCharacters(in: .whitespaces), !name.isEmpty else { return false }
        return source.processNames.contains(name)
    }
}

/// `${if_up interface}` — true if the named interface has IFF_UP and IFF_RUNNING set.
/// Conky's `interface_up()` default strictness checks both flags (net_stat.cc:540–562).
struct IfUpCondition: LaheyCondition {
    let source: NetworkSource
    func test(argument: String?, registry: ObjectRegistry) -> Bool {
        guard let iface = argument?.trimmingCharacters(in: .whitespaces), !iface.isEmpty else { return false }
        return source.upInterfaces.contains(iface)
    }
}

/// `${if_mounted mountpoint}` — true if the given path is an active mount point.
/// darwin.mm:395 `check_mount` uses `getmntinfo`; Lahey reuses `DiskSource.mounts`
/// (keyed by f_mntonname). Note: path must not have a trailing slash (darwin.mm:389).
struct IfMountedCondition: LaheyCondition {
    let source: DiskSource
    func test(argument: String?, registry: ObjectRegistry) -> Bool {
        guard let path = argument?.trimmingCharacters(in: .whitespaces), !path.isEmpty else { return false }
        return source.mounts[path] != nil
    }
}

/// `${if_gw}` — true if a default gateway is present.
/// core.cc:1564: END OBJ_IF(if_gw, &update_gateway_info) → gateway_exists.
/// linux.cc:447–450: gateway_exists returns !!gw_info.count (non-empty iface).
/// On macOS, gateway present iff GatewaySource found a non-empty PrimaryInterface.
struct IfGwCondition: LaheyCondition {
    let source: GatewaySource
    func test(argument: String?, registry: ObjectRegistry) -> Bool {
        !source.gatewayInterface.isEmpty
    }
}

/// `${if_mixer_mute}` — true if the audio mixer is muted.
/// core.cc:1271: END OBJ_IF(if_mixer_mute, 0) → check_mixer_muted → mixer_is_mute
/// (mixer.cc:103,124). Conky's OSS path treats volume==0 as muted; macOS exposes
/// a real mute flag (kAudioDevicePropertyMute), so MixerSource reads that and
/// falls back to volume==0. The mixer-name argument (parse_mixer_arg) is ignored:
/// V1 checks only the default output device (parity-matrix §conditionals).
struct IfMixerMuteCondition: LaheyCondition {
    let source: MixerSource
    func test(argument: String?, registry: ObjectRegistry) -> Bool {
        source.isMuted
    }
}

/// `${if_match expr}` — evaluate `expr` as a sub-template then parse and compare.
/// Supports `<`, `>`, `<=`, `>=`, `==`, `!=` on integers, doubles, and quoted strings.
/// Mirrors conky's `check_if_match` → `compare()` (algebra.cc:243–288).
struct IfMatchCondition: LaheyCondition {
    func test(argument: String?, registry: ObjectRegistry) -> Bool {
        let expr = renderPlainText(TextTemplate(source: argument ?? "").evaluate(registry: registry))
        return evaluateIfMatch(expr) == true
    }
}

private enum MatchOp { case lt, gt, le, ge, eq, ne }

/// Parse and evaluate a comparison expression `"LHS op RHS"`.
/// Tries numeric comparison first (integer promoted to double), then quoted-string
/// comparison (`"..."` on both sides), matching algebra.cc:200–288 semantics.
/// Returns nil if the expression cannot be parsed (conky returns -2 / logs error).
func evaluateIfMatch(_ expr: String) -> Bool? {
    // Longest operators first to avoid prefix ambiguity (e.g. '<=' before '<')
    let ops: [(String, MatchOp)] = [("<=", .le), (">=", .ge), ("!=", .ne), ("==", .eq), ("<", .lt), (">", .gt)]
    for (opStr, op) in ops {
        guard let range = expr.range(of: opStr) else { continue }
        let lhs = String(expr[..<range.lowerBound]).trimmingCharacters(in: .whitespaces)
        let rhs = String(expr[range.upperBound...]).trimmingCharacters(in: .whitespaces)
        // Numeric: integer or floating-point (algebra.cc ARG_LONG / ARG_DOUBLE)
        if let a = Double(lhs), let b = Double(rhs) { return numericCmp(a, op, b) }
        // Quoted string: both sides must be "..." (algebra.cc arg_to_string)
        if lhs.count >= 2 && lhs.hasPrefix("\"") && lhs.hasSuffix("\""),
           rhs.count >= 2 && rhs.hasPrefix("\"") && rhs.hasSuffix("\"") {
            let sa = String(lhs.dropFirst().dropLast())
            let sb = String(rhs.dropFirst().dropLast())
            return stringCmp(sa, op, sb)
        }
        return nil  // unparseable types — algebra.cc returns -2
    }
    return nil  // no operator found
}

private func numericCmp(_ a: Double, _ op: MatchOp, _ b: Double) -> Bool {
    switch op {
    case .lt: return a < b
    case .gt: return a > b
    case .le: return a <= b
    case .ge: return a >= b
    case .eq: return a == b
    case .ne: return a != b
    }
}

private func stringCmp(_ a: String, _ op: MatchOp, _ b: String) -> Bool {
    switch op {
    case .lt: return a < b
    case .gt: return a > b
    case .le: return a <= b
    case .ge: return a >= b
    case .eq: return a == b
    case .ne: return a != b
    }
}
