// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import Foundation

// Positioning / rule directives — see `../conky/doc/variables.yaml`
// (offset, goto, voffset, hr). The renderer applies these during layout; they
// produce no text (and a console-mode `hr` is a dashed line).

/// `${offset px}` — move the cursor right by `px` before the next text.
struct OffsetObject: LaheyObject {
    static let name = "offset"
    func evaluate(_ context: ObjectContext) -> ObjectValue { .offset(pixels(context.argument)) }
}

/// `${goto px}` — move the cursor to absolute x = `px` on the current line.
struct GotoObject: LaheyObject {
    static let name = "goto"
    func evaluate(_ context: ObjectContext) -> ObjectValue { .goto(pixels(context.argument)) }
}

/// `${voffset px}` — move the cursor down by `px` (adds vertical space).
struct VoffsetObject: LaheyObject {
    static let name = "voffset"
    func evaluate(_ context: ObjectContext) -> ObjectValue { .voffset(pixels(context.argument)) }
}

/// `${hr (height)}` — a horizontal rule of the given thickness (default 1).
struct HrObject: LaheyObject {
    static let name = "hr"
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        .hr(context.argument.flatMap { Double($0.trimmingCharacters(in: .whitespaces)) } ?? 1)
    }
}

/// `${tab (width, (start))}` — advance the cursor to the next tab stop: the next
/// multiple of `width` pixels past column `start`. Mirrors `scan_tab`
/// (`../conky/src/content/specials.cc:870-886`): default width 10, start 0; a
/// non-positive width is clamped to 1. The stop is computed by the renderer,
/// which knows the cursor position (specials.cc TAB case: `w = width - (cur_x -
/// start) % width`).
struct TabObject: LaheyObject {
    static let name = "tab"
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        var width = 10.0, start = 0.0
        if let arg = context.argument?.trimmingCharacters(in: .whitespaces), !arg.isEmpty {
            let parts = arg.split(whereSeparator: { $0 == " " || $0 == "," }).compactMap { Double($0) }
            // scan_tab: "%d %d" → (width, start); a lone value is the start (specials.cc:879-882).
            switch parts.count {
            case 0:  break
            case 1:  start = parts[0]
            default: width = parts[0]; start = parts[1]
            }
        }
        return .tab(width: width <= 0 ? 1 : width, start: start)
    }
}

/// `${stippled_hr (space) (height) (width)}` — a dashed horizontal rule. Mirrors
/// `scan_stippled_hr` (`../conky/src/content/specials.cc:701-721`): `space` is the
/// dash period, `height` the line thickness (both clamped to ≥1), `width` the
/// length (0 ⇒ span to the right edge, like `${hr}`).
struct StippledHrObject: LaheyObject {
    static let name = "stippled_hr"
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        var space = 2.0, height = 1.0, width = 0.0
        if let arg = context.argument?.trimmingCharacters(in: .whitespaces), !arg.isEmpty {
            let parts = arg.split(whereSeparator: { $0 == " " || $0 == "," }).compactMap { Double($0) }
            // "%d %d %d" → (space, height, width); fewer values fill from the left.
            if parts.count >= 1 { space = parts[0] }
            if parts.count >= 2 { height = parts[1] }
            if parts.count >= 3 { width = parts[2] }
        }
        return .stippledHr(thickness: max(1, height), space: max(1, space), width: max(0, width))
    }
}

private func pixels(_ argument: String?) -> Double {
    argument.flatMap { Double($0.trimmingCharacters(in: .whitespaces)) } ?? 0
}
