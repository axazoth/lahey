// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import Foundation

/// Parses an existing Conky `conkyrc` into the typed `Config`.
///
/// ADR-0002 v1: a no-Lua-VM subset parser for the common *static* form —
/// `conky.config = { key = value, ... }` (settings) + `conky.text = [[ ... ]]`
/// (the template). It does NOT execute Lua: `${lua ...}`, `lua_*` hooks, and
/// computed config values are out of scope (embedding Lua is the v2 plan). The
/// `conky.text` body is handed verbatim to `TextTemplate`.
enum ConfigParser {

    /// Parse a config document. Lahey prefers the `lahey.*` table names but also
    /// accepts the `conky.*` names so existing `.conkyrc` files work unchanged.
    /// Missing pieces fall back to `Config` defaults.
    static func parse(_ source: String) -> Config {
        var config = Config()

        // The text key Lahey finds in this document (preferred `lahey.text`, else
        // `conky.text`); used both to extract the body and to strip it before the
        // config table is parsed. The body may contain `--`, braces, etc.
        let textKey = longString(in: source, key: "lahey.text") != nil ? "lahey.text" : "conky.text"
        if let text = longString(in: source, key: textKey) {
            config.text = text
        }

        let configSource = stripLineComments(removingLongString(source, key: textKey))
        let configKey = bracedBody(in: configSource, key: "lahey.config") != nil ? "lahey.config" : "conky.config"
        if let body = bracedBody(in: configSource, key: configKey) {
            apply(parseTable(body), to: &config)
        }
        return config
    }

    // MARK: - Value model

    private enum Value {
        case number(Double)
        case string(String)
        case bool(Bool)
    }

    // MARK: - Extraction

    /// The body of `key = [[ ... ]]`, with a single leading newline trimmed.
    private static func longString(in source: String, key: String) -> String? {
        guard let openerEnd = assignmentOpenerEnd(key: key, opener: "[[", in: source),
              let close = source.range(of: "]]", range: openerEnd..<source.endIndex) else {
            return nil
        }
        var body = String(source[openerEnd..<close.lowerBound])
        if body.hasPrefix("\r\n") { body.removeFirst(2) } else if body.hasPrefix("\n") { body.removeFirst() }
        return body
    }

    private static func removingLongString(_ source: String, key: String) -> String {
        guard let openerStart = assignmentOpenerStart(key: key, opener: "[[", in: source),
              let openerEnd = assignmentOpenerEnd(key: key, opener: "[[", in: source),
              let close = source.range(of: "]]", range: openerEnd..<source.endIndex) else {
            return source
        }
        var result = source
        result.removeSubrange(openerStart..<close.upperBound)
        return result
    }

    /// The brace-matched body inside `key = { ... }`.
    private static func bracedBody(in source: String, key: String) -> String? {
        guard let start = assignmentOpenerEnd(key: key, opener: "{", in: source) else { return nil }
        var depth = 1
        var i = start
        while i < source.endIndex {
            switch source[i] {
            case "{": depth += 1
            case "}": depth -= 1; if depth == 0 { return String(source[start..<i]) }
            default: break
            }
            i = source.index(after: i)
        }
        return nil
    }

    /// Index just past the `opener` in `key = opener`, or nil if not matched.
    private static func assignmentOpenerEnd(key: String, opener: String, in source: String) -> String.Index? {
        guard let start = assignmentOpenerStart(key: key, opener: opener, in: source) else { return nil }
        // start is at `key`; advance past key, ws, '=', ws, opener.
        var i = source.index(start, offsetBy: key.count)
        skipWhitespace(&i, in: source)
        guard i < source.endIndex, source[i] == "=" else { return nil }
        i = source.index(after: i)
        skipWhitespace(&i, in: source)
        guard source[i...].hasPrefix(opener) else { return nil }
        return source.index(i, offsetBy: opener.count)
    }

    /// Index of the `key` that is assigned the given opener.
    private static func assignmentOpenerStart(key: String, opener: String, in source: String) -> String.Index? {
        var search = source.startIndex
        while let r = source.range(of: key, range: search..<source.endIndex) {
            var i = r.upperBound
            skipWhitespace(&i, in: source)
            if i < source.endIndex, source[i] == "=" {
                var j = source.index(after: i)
                skipWhitespace(&j, in: source)
                if source[j...].hasPrefix(opener) { return r.lowerBound }
            }
            search = r.upperBound
        }
        return nil
    }

    private static func skipWhitespace(_ i: inout String.Index, in source: String) {
        while i < source.endIndex, source[i] == " " || source[i] == "\t" || source[i] == "\n" || source[i] == "\r" {
            i = source.index(after: i)
        }
    }

    /// Strip `--` line comments. The `conky.text` block is removed before this is
    /// called, so template content is never affected. (Naive: also strips `--`
    /// inside config strings, which real configs don't use.)
    private static func stripLineComments(_ s: String) -> String {
        s.split(separator: "\n", omittingEmptySubsequences: false).map { line -> Substring in
            if let r = line.range(of: "--") { return line[..<r.lowerBound] }
            return line
        }.joined(separator: "\n")
    }

    // MARK: - Table parsing

    private static func parseTable(_ body: String) -> [String: Value] {
        var result: [String: Value] = [:]
        for entry in splitTopLevel(body, separator: ",") {
            let trimmed = entry.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, let eq = trimmed.firstIndex(of: "=") else { continue }
            let key = String(trimmed[..<eq]).trimmingCharacters(in: .whitespaces)
            let raw = String(trimmed[trimmed.index(after: eq)...]).trimmingCharacters(in: .whitespaces)
            if !key.isEmpty { result[key] = parseValue(raw) }
        }
        return result
    }

    /// Split on `separator` at top level (ignoring separators inside `{}` or strings).
    private static func splitTopLevel(_ s: String, separator: Character) -> [String] {
        var parts: [String] = []
        var current = ""
        var depth = 0
        var quote: Character?
        for c in s {
            if let q = quote {
                current.append(c)
                if c == q { quote = nil }
            } else if c == "'" || c == "\"" {
                quote = c; current.append(c)
            } else if c == "{" || c == "[" {
                depth += 1; current.append(c)
            } else if c == "}" || c == "]" {
                depth -= 1; current.append(c)
            } else if c == separator, depth == 0 {
                parts.append(current); current = ""
            } else {
                current.append(c)
            }
        }
        parts.append(current)
        return parts
    }

    private static func parseValue(_ raw: String) -> Value {
        if raw == "true" { return .bool(true) }
        if raw == "false" { return .bool(false) }
        if raw.count >= 2,
           (raw.hasPrefix("'") && raw.hasSuffix("'")) || (raw.hasPrefix("\"") && raw.hasSuffix("\"")) {
            return .string(String(raw.dropFirst().dropLast()))
        }
        if let number = Double(raw) { return .number(number) }
        return .string(raw)
    }

    // MARK: - Apply to Config

    private static func apply(_ table: [String: Value], to config: inout Config) {
        var alignment: Config.Alignment = .topRight
        var gapX = 20.0
        var gapY = 20.0
        var transparent = false
        var argbAlpha: Double?          // own_window_argb_value 0…255 → 0…1
        var windowColour: Color?
        var draggable = false           // own_window_type normal/utility, or window_draggable
        var macStyle: Config.Decoration?    // mac_window_style (highest precedence)
        var decorationsBool: Bool?          // own_window_decorations
        var hints = ""                  // own_window_hints (may contain 'undecorated')

        for (key, value) in table {
            switch key {
            case "update_interval":
                if case let .number(n) = value { config.updateInterval = n }
            case "alignment":
                if case let .string(s) = value, let a = parseAlignment(s) { alignment = a }
            case "gap_x":
                if case let .number(n) = value { gapX = n }
            case "gap_y":
                if case let .number(n) = value { gapY = n }
            case "default_color":
                if case let .string(s) = value, let c = Color.parse(s) { config.defaultColor = c }
            case "own_window_transparent":
                if case let .bool(b) = value { transparent = b }
            case "own_window_argb_value":
                if case let .number(n) = value { argbAlpha = max(0, min(1, n / 255)) }
            case "own_window_colour", "own_window_color":
                if case let .string(s) = value { windowColour = Color.parse(s) }
            // Placement: Conky's own_window_type (desktop = pinned widget; normal/
            // utility = a window the user moves), plus a direct Lahey override.
            case "own_window_type":
                if case let .string(s) = value { draggable = ["normal", "utility"].contains(s.lowercased()) }
            case "window_draggable":
                if case let .bool(b) = value { draggable = b }
            case "own_window_hints":
                if case let .string(s) = value { hints = s.lowercased() }
            // Decoration: Lahey-native mac chrome selector, plus a decorations bool.
            case "mac_window_style":
                if case let .string(s) = value, let d = parseDecoration(s) { macStyle = d }
            case "own_window_decorations":
                if case let .bool(b) = value { decorationsBool = b }
            case "mac_traffic_lights":
                if case let .string(s) = value, let t = parseTrafficLights(s) { config.trafficLights = t }
            case "mac_spaces":
                if case let .string(s) = value, let b = parseSpaces(s) { config.spaces = b }
            // App presence: Dock icon and/or menu-bar icon (default neither).
            case "mac_dock_icon":
                if case let .bool(b) = value { config.showDockIcon = b }
            case "mac_menubar_icon":
                if case let .bool(b) = value { config.showMenuBarIcon = b }
            case "lua_load":
                if case let .string(s) = value {
                    config.luaLoad = s.split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init)
                }
            case "mac_right_click_menu":
                if case let .bool(b) = value { config.rightClickMenu = b }
            case "mac_all_displays":
                if case let .bool(b) = value { config.allDisplays = b }
            default:
                // colorN palette
                if key.hasPrefix("color"), let idx = Int(key.dropFirst(5)), (0..<config.colors.count).contains(idx),
                   case let .string(s) = value, let c = Color.parse(s) {
                    config.colors[idx] = c
                }
                // templateN bodies
                if key.hasPrefix("template"), let idx = Int(key.dropFirst(8)), (0..<config.templates.count).contains(idx),
                   case let .string(s) = value {
                    config.templates[idx] = s
                }
                // font_templateN bodies
                if key.hasPrefix("font_template"), let idx = Int(key.dropFirst(13)), (0..<config.fontTemplates.count).contains(idx),
                   case let .string(s) = value {
                    config.fontTemplates[idx] = s
                }
            }
        }

        // Placement: draggable if requested, else Conky-native fixed at alignment+gap.
        // gap_x/gap_y seed the initial position in both modes.
        config.placement = draggable
            ? .draggable(gap: .init(x: gapX, y: gapY))
            : .fixed(alignment: alignment, gap: .init(x: gapX, y: gapY))

        // Decoration precedence: mac_window_style > own_window_decorations >
        // own_window_hints 'undecorated' > default (.none).
        if let macStyle {
            config.decoration = macStyle
        } else if let decorationsBool {
            config.decoration = decorationsBool ? .titled : .none
        } else if hints.contains("undecorated") {
            config.decoration = .none
        }

        // Window background: transparent wins; else the own_window_colour at the
        // ARGB alpha (default opaque); else nil (fully transparent default).
        if transparent {
            config.windowBackground = nil
        } else if var colour = windowColour {
            colour.alpha = argbAlpha ?? 1
            config.windowBackground = colour
        }
    }

    /// Map a `mac_window_style` value to a decoration. Accepts Conky-ish synonyms.
    private static func parseDecoration(_ s: String) -> Config.Decoration? {
        switch s.lowercased() {
        case "none", "borderless", "undecorated":   return Config.Decoration.none
        case "titled", "decorated", "normal":        return .titled
        case "transparent", "transparent_titlebar", "hud": return .transparentTitlebar
        default:                                     return nil
        }
    }

    /// Map a `mac_spaces` value to the desktop-presence behavior.
    private static func parseSpaces(_ s: String) -> Config.SpacesBehavior? {
        switch s.lowercased() {
        case "all", "sticky", "every", "both":      return .all
        case "follow", "active", "follow_active":   return .followActive
        case "pinned", "pin", "current", "this":    return .pinned
        default:                                     return nil
        }
    }

    /// Map a `mac_traffic_lights` value to the button behavior.
    private static func parseTrafficLights(_ s: String) -> Config.TrafficLights? {
        switch s.lowercased() {
        case "persistent", "show", "visible", "always": return .persistent
        case "hover", "transparent", "auto", "auto_hide": return .hover
        case "none", "hidden", "hide", "off":            return .hidden
        default:                                         return nil
        }
    }

    /// Map Conky alignment strings to the typed alignment (corners + center).
    private static func parseAlignment(_ s: String) -> Config.Alignment? {
        switch s.lowercased() {
        case "top_left", "tl": return .topLeft
        case "top_right", "tr": return .topRight
        case "bottom_left", "bl": return .bottomLeft
        case "bottom_right", "br": return .bottomRight
        case "middle_middle", "mm": return .center
        default: return nil
        }
    }
}
