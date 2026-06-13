// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import Foundation
import CLua

/// A thin Swift wrapper over an embedded Lua interpreter (system Lua, linked via
/// pkg-config). Backs `${lua}` / `${lua_parse}` / `${lua_bar}` / `${lua_gauge}` /
/// `${lua_graph}` and the `lua_load` config setting — Conky's Lua scripting hooks.
///
/// Conky convention: a config's `lua_load`ed script defines `conky_<name>`
/// functions, and `${lua name args}` calls `conky_name(args)` and substitutes the
/// return. We mirror that. Most of Lua's C API is function-like macros that Swift
/// can't import (`lua_pcall`, `lua_tostring`, `luaL_loadfile`, `lua_pop`, …), so we
/// call the underlying functions (`lua_pcallk`, `lua_tolstring`, …) directly.
final class LuaState {
    private let L: OpaquePointer

    init?() {
        guard let state = luaL_newstate() else { return nil }
        L = state
        lahey_lua_openlibs(L)       // C shim — luaL_openlibs is a macro in Lua 5.5
    }

    deinit { lua_close(L) }

    /// Load + run a Lua file (a `lua_load` target). Returns false on error.
    @discardableResult
    func loadFile(_ path: String) -> Bool {
        let expanded = (path as NSString).expandingTildeInPath
        guard luaL_loadfilex(L, expanded, nil) == LUA_OK,
              lua_pcallk(L, 0, LUA_MULTRET, 0, 0, nil) == LUA_OK else {
            lua_settop(L, 0)          // discard the error message
            return false
        }
        return true
    }

    /// Load + run a chunk of Lua source (mainly for tests). Returns false on error.
    @discardableResult
    func loadString(_ code: String) -> Bool {
        guard luaL_loadstring(L, code) == LUA_OK,
              lua_pcallk(L, 0, LUA_MULTRET, 0, 0, nil) == LUA_OK else {
            lua_settop(L, 0)
            return false
        }
        return true
    }

    /// Call global `conky_<name>(args)` and return its result as a string, or nil
    /// if the function is missing / errored / returned a non-string-coercible value.
    func callString(function name: String, argument: String?) -> String? {
        guard pushCall(name, argument) else { return nil }
        defer { lua_settop(L, 0) }
        // Result type LUA_TSTRING or LUA_TNUMBER coerces via lua_tolstring.
        guard let cstr = lua_tolstring(L, -1, nil) else { return nil }
        return String(cString: cstr)
    }

    /// Call `conky_<name>(args)` expecting a number (for bars/gauges/graphs).
    func callNumber(function name: String, argument: String?) -> Double? {
        guard pushCall(name, argument) else { return nil }
        defer { lua_settop(L, 0) }
        var isNum: Int32 = 0
        let n = lua_tonumberx(L, -1, &isNum)
        return isNum != 0 ? n : nil
    }

    /// Push `conky_<name>` and call it with the single argument string Conky passes
    /// (the text after the function name). Leaves the single result on the stack on
    /// success; returns false (stack cleared) on any failure.
    private func pushCall(_ name: String, _ argument: String?) -> Bool {
        lua_getglobal(L, "conky_" + name)
        guard lua_type(L, -1) == LUA_TFUNCTION else { lua_settop(L, 0); return false }
        if let argument {
            lua_pushstring(L, argument)
        } else {
            lua_pushstring(L, "")
        }
        guard lua_pcallk(L, 1, 1, 0, 0, nil) == LUA_OK else { lua_settop(L, 0); return false }
        return true
    }
}
