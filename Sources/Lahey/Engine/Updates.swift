// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import Foundation

/// Shared per-instance tick state, injected into the objects that depend on the
/// update count (`${updates}`, `${if_updatenr}`, `${blink}`). Conky keeps these
/// as file-static globals (`total_updates`, `updatereset` in `conky.cc`); Lahey
/// scopes them to the running `Engine` via a reference type so multiple engines
/// (e.g. in tests) don't share state.
final class UpdateCounter {
    /// Number of update ticks so far (Conky `total_updates`, incremented per tick).
    var value = 0
    /// Largest `${if_updatenr}` argument seen — the cycle length (Conky
    /// `updatereset`, the max of all if_updatenr arguments).
    var resetPeriod = 1
}

/// `${updates}` — number of updates so far, for debugging (`print_updates`,
/// `../conky/src/common.cc`: `get_total_updates()`).
struct UpdatesObject: LaheyObject {
    static let name = "updates"
    let counter: UpdateCounter
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        .text(String(counter.value))
    }
}

/// `${no_update text}` — render `text` (parsing its objects) exactly once and
/// freeze the result; later ticks reuse it. Conky evaluates the argument at parse
/// time in `scan_no_update` and just reprints the stored string thereafter
/// (`../conky/src/common.cc`). Lahey renders on first use (per distinct argument)
/// and caches — equivalent "frozen value" semantics. Uses the sub-template seam.
final class NoUpdateObject: LaheyObject {
    static let name = "no_update"
    weak var registry: ObjectRegistry?
    private var cache: [String: String] = [:]
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        guard let arg = context.argument, !arg.isEmpty else { return .text("") }
        if let cached = cache[arg] { return .text(cached) }
        let rendered = renderSubtemplate(arg, registry: registry)
        cache[arg] = rendered
        return .text(rendered)
    }
}

/// `${blink text}` — alternate between showing `text` and blanking it each tick
/// (`print_blink`, `../conky/src/common.cc`). Conky flips a static `visible` flag
/// per render; Lahey keys visibility off the update count so all `${blink}`s
/// blink together (visible on odd ticks), rendering the text's width in spaces
/// when hidden so the layout doesn't jump.
final class BlinkObject: LaheyObject {
    static let name = "blink"
    let counter: UpdateCounter
    weak var registry: ObjectRegistry?
    init(counter: UpdateCounter) { self.counter = counter }
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        guard let arg = context.argument, !arg.isEmpty else { return .text("") }
        let text = renderSubtemplate(arg, registry: registry)
        let visible = counter.value % 2 == 1
        return .text(visible ? text : String(repeating: " ", count: text.count))
    }
}

/// `${if_updatenr N} … ${endif}` — true when `total_updates % updatereset == N-1`,
/// where `updatereset` is the largest `N` used anywhere (Conky `updatenr_iftest`
/// + `set_updatereset`, `../conky/src/common.cc` / `core.cc:1520-1528`). This
/// cycles content across consecutive updates. `updatereset` is computed as the
/// running max of the arguments seen (stable after the first full render pass).
final class IfUpdatenrCondition: LaheyCondition {
    let counter: UpdateCounter
    init(counter: UpdateCounter) { self.counter = counter }
    func test(argument: String?, registry: ObjectRegistry) -> Bool {
        guard let arg = argument?.trimmingCharacters(in: .whitespaces),
              let n = Int(arg), n > 0 else { return false }
        // resetPeriod is precomputed from the whole template (Engine init) so the
        // cycle is correct from the first tick — Conky sets updatereset at parse
        // time. Guard against a stray arg larger than the scan found.
        let period = max(counter.resetPeriod, n)
        return counter.value % period == n - 1
    }

    /// Largest `${if_updatenr N}` argument in a template — Conky's `updatereset`
    /// (the max of all if_updatenr arguments). Returns 1 when none are present.
    static func resetPeriod(in template: String) -> Int {
        var maxN = 1
        let chars = Array(template)
        var searchFrom = 0
        let needle = Array("if_updatenr")
        while searchFrom <= chars.count - needle.count {
            if Array(chars[searchFrom..<searchFrom + needle.count]) == needle {
                var i = searchFrom + needle.count
                while i < chars.count, chars[i] == " " || chars[i] == "\t" { i += 1 }
                var digits = ""
                while i < chars.count, chars[i].isNumber { digits.append(chars[i]); i += 1 }
                if let n = Int(digits), n > maxN { maxN = n }
                searchFrom = i
            } else {
                searchFrom += 1
            }
        }
        return maxN
    }
}
