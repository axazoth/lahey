// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import Foundation

/// A parsed `${font}` spec — an Xft/Fontconfig-style string like
/// `"DejaVu Sans Mono:size=10:bold"`. UI-agnostic; the renderer resolves it to an
/// `NSFont`. (Conky parses these with `scan_font`/Fontconfig; SLICE covers
/// family + size + bold/italic, the common subset.)
struct FontSpec: Equatable {
    var family: String?
    var size: Double?
    var bold: Bool = false
    var italic: Bool = false

    /// Parse `family:key=value:style...`. Unknown segments are ignored.
    static func parse(_ string: String) -> FontSpec {
        var spec = FontSpec()
        for (index, raw) in string.split(separator: ":", omittingEmptySubsequences: false).enumerated() {
            let part = raw.trimmingCharacters(in: .whitespaces)
            let lower = part.lowercased()
            if lower.hasPrefix("size=") {
                spec.size = Double(part.dropFirst(5))
            } else if lower.hasPrefix("pixelsize=") {
                spec.size = Double(part.dropFirst(10))
            } else if lower == "bold" || lower == "weight=bold" {
                spec.bold = true
            } else if lower == "italic" || lower == "slant=italic" {
                spec.italic = true
            } else if index == 0, !part.isEmpty {
                spec.family = part
            }
        }
        return spec
    }
}

/// `${font (spec)}` — change the font for subsequent text; no argument resets to
/// the default. The renderer applies it as a style change (no visible text).
struct FontObject: LaheyObject {
    static let name = "font"
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        guard let arg = context.argument, !arg.isEmpty else { return .font(nil) }
        return .font(FontSpec.parse(arg))
    }
}

/// `${font0}`…`${font9}` — apply the preconfigured `font_templateN` spec
/// (`../conky/src/core.cc:810-837`, `OBJ(fontN) scan_font(font_template[N])`). The
/// font palette analog of `${color0}`…`${color9}`; an empty/unset template resets
/// to the default font (an empty `scan_font` arg).
struct FontPaletteObject: LaheyObject {
    static let name = "font0"
    let index: Int
    let palette: [String]
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        guard index >= 0, index < palette.count else { return .font(nil) }
        let spec = palette[index]
        return spec.isEmpty ? .font(nil) : .font(FontSpec.parse(spec))
    }
}
