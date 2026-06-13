/* SPDX-License-Identifier: GPL-3.0-only */
/* Copyright (C) 2026 Steven Berstler <axazoth@gmail.com> */
/* Bridges the system Lua C API into Swift. Lua (MIT-licensed) is a build
 * dependency, linked via pkg-config (`brew install lua`) — matching Conky, which
 * also requires system Lua (find_package(Lua REQUIRED)). */
#include <lua.h>
#include <lualib.h>
#include <lauxlib.h>

/* `luaL_openlibs` is a function-like macro in Lua 5.5 (→ luaL_openselectedlibs)
 * and a plain function in 5.3/5.4. Swift can't import function-like macros, so
 * wrap it in C, where the macro expands correctly for whichever Lua is linked. */
static inline void lahey_lua_openlibs(lua_State *L) { luaL_openlibs(L); }
