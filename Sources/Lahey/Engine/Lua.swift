// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import Foundation

/// `${lua}` / `${lua_parse}` / `${lua_bar}` / `${lua_gauge}` / `${lua_graph}` —
/// call a `conky_<name>` Lua function (defined in a `lua_load`ed script) and use
/// its result. Mirrors Conky's Lua scripting objects (`src/lua/llua.cc`):
///   - `${lua name args}`        → substitute the string the function returns
///   - `${lua_parse name args}`  → render that string as conky.text (sub-template)
///   - `${lua_bar [h,w] name args}` / `_gauge` / `_graph` → numeric 0–100 → widget
final class LuaObject: LaheyObject {
    enum Mode { case text, parse, bar, gauge, graph }
    static let name = "lua"

    let lua: LuaState
    let mode: Mode
    weak var registry: ObjectRegistry?      // for `.parse` sub-template rendering
    private let capacity = 60
    private var histories: [String: [Double]] = [:]   // for `.graph`, keyed by function

    init(lua: LuaState, mode: Mode) { self.lua = lua; self.mode = mode }

    func evaluate(_ context: ObjectContext) -> ObjectValue {
        switch mode {
        case .text, .parse:
            let (fn, args) = Self.splitFunction(context.argument)
            guard !fn.isEmpty else { return .text("") }
            let result = lua.callString(function: fn, argument: args) ?? ""
            return .text(mode == .parse ? renderSubtemplate(result, registry: registry) : result)

        case .bar, .gauge, .graph:
            let (fn, args) = Self.splitFunction(Self.dropSize(context.argument))
            guard !fn.isEmpty else { return zeroValue() }
            let fraction = min(1, max(0, (lua.callNumber(function: fn, argument: args) ?? 0) / 100))
            switch mode {
            case .bar:   return .bar(fraction: fraction)
            case .gauge: return .gauge(fraction: fraction)
            case .graph:
                var history = histories[fn] ?? []
                history.append(fraction)
                if history.count > capacity { history.removeFirst(history.count - capacity) }
                histories[fn] = history
                return .graph(history: history)
            default:     return .none
            }
        }
    }

    private func zeroValue() -> ObjectValue {
        switch mode {
        case .bar:   return .bar(fraction: 0)
        case .gauge: return .gauge(fraction: 0)
        case .graph: return .graph(history: [])
        default:     return .text("")
        }
    }

    /// Split `"function rest of args"` → (function, args). The whole remainder is
    /// passed to the Lua function as one string argument, as Conky does.
    static func splitFunction(_ argument: String?) -> (String, String?) {
        guard let arg = argument?.trimmingCharacters(in: .whitespaces), !arg.isEmpty else { return ("", nil) }
        guard let space = arg.firstIndex(where: { $0 == " " || $0 == "\t" }) else { return (arg, nil) }
        let rest = String(arg[arg.index(after: space)...]).trimmingCharacters(in: .whitespaces)
        return (String(arg[..<space]), rest.isEmpty ? nil : rest)
    }

    /// For `lua_bar`/`_gauge`/`_graph`, an optional leading `height,width` token sets
    /// the widget size in Conky. Lahey's renderer uses fixed widget sizes, so we
    /// accept and drop that token, leaving `function args`.
    static func dropSize(_ argument: String?) -> String? {
        guard let arg = argument?.trimmingCharacters(in: .whitespaces), !arg.isEmpty else { return argument }
        let parts = arg.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
        if let first = parts.first, first.contains(","),
           first.split(separator: ",").allSatisfy({ Int($0) != nil }) {
            return parts.count > 1 ? String(parts[1]) : ""
        }
        return arg
    }
}
