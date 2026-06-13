// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import Foundation

/// A UI-agnostic RGBA color (components 0…1), parsed from Conky's color syntax:
/// `#rgb` / `#rrggbb` hex, or a named color. The renderer maps it to `NSColor`.
///
/// Conky parses colors with X11 `XParseColor` (the full `rgb.txt` table). SLICE 4
/// supports hex plus a common-name subset; the table can be widened as needed.
struct Color: Equatable {
    var red: Double
    var green: Double
    var blue: Double
    var alpha: Double

    init(_ red: Double, _ green: Double, _ blue: Double, _ alpha: Double = 1) {
        self.red = red
        self.green = green
        self.blue = blue
        self.alpha = alpha
    }

    /// Parse a Conky color string. Returns nil if unrecognized.
    static func parse(_ string: String) -> Color? {
        let s = string.trimmingCharacters(in: .whitespaces).lowercased()
        guard !s.isEmpty else { return nil }
        if s.hasPrefix("#") { return parseHex(String(s.dropFirst())) }
        return named[s]
    }

    private static func parseHex(_ hex: String) -> Color? {
        // Expand #rgb to #rrggbb.
        let expanded = hex.count == 3 ? hex.map { "\($0)\($0)" }.joined() : hex
        guard expanded.count == 6, let value = UInt32(expanded, radix: 16) else { return nil }
        return Color(Double((value >> 16) & 0xff) / 255,
                     Double((value >> 8) & 0xff) / 255,
                     Double(value & 0xff) / 255)
    }

    /// Common-name subset (X11 values where they differ from CSS, e.g. green).
    static let named: [String: Color] = [
        "white": Color(1, 1, 1), "black": Color(0, 0, 0),
        "red": Color(1, 0, 0), "green": Color(0, 1, 0), "blue": Color(0, 0, 1),
        "yellow": Color(1, 1, 0), "cyan": Color(0, 1, 1), "magenta": Color(1, 0, 1),
        "orange": Color(1, 0.647, 0), "purple": Color(0.627, 0.125, 0.941),
        "gray": Color(0.745, 0.745, 0.745), "grey": Color(0.745, 0.745, 0.745),
        "lightgray": Color(0.827, 0.827, 0.827), "lightgrey": Color(0.827, 0.827, 0.827),
        "darkgray": Color(0.663, 0.663, 0.663), "darkgrey": Color(0.663, 0.663, 0.663),
    ]
}

/// `${outlinecolor (color)}` — set the outline color drawn around subsequent text
/// (`../conky/src/core.cc:1458`, `new_outline`). No/invalid argument clears it.
struct OutlineColorObject: LaheyObject {
    static let name = "outlinecolor"
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        guard let arg = context.argument, !arg.isEmpty else { return .outlineColor(nil) }
        return .outlineColor(Color.parse(arg))
    }
}

/// `${shadecolor (color)}` — set the shadow (shade) color drawn behind subsequent
/// text (`../conky/src/core.cc:1451`, `new_shadecolor`). No/invalid arg clears it.
struct ShadeColorObject: LaheyObject {
    static let name = "shadecolor"
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        guard let arg = context.argument, !arg.isEmpty else { return .shadeColor(nil) }
        return .shadeColor(Color.parse(arg))
    }
}
