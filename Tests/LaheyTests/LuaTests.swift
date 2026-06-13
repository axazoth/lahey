// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import XCTest
@testable import Lahey

/// Embedded Lua: `LuaState` + `${lua}` / `${lua_parse}` / `${lua_bar}` family.
final class LuaTests: XCTestCase {

    // MARK: LuaState

    func testCallStringAndNumber() throws {
        let lua = try XCTUnwrap(LuaState())
        XCTAssertTrue(lua.loadString("""
        function conky_greet(n) return "hi " .. n end
        function conky_answer() return 42 end
        """))
        XCTAssertEqual(lua.callString(function: "greet", argument: "there"), "hi there")
        XCTAssertEqual(lua.callNumber(function: "answer", argument: nil), 42)
    }

    func testMissingFunctionAndError() throws {
        let lua = try XCTUnwrap(LuaState())
        XCTAssertNil(lua.callString(function: "nope", argument: nil))
        // A function that errors must not crash — returns nil.
        XCTAssertTrue(lua.loadString("function conky_boom() error('x') end"))
        XCTAssertNil(lua.callString(function: "boom", argument: nil))
    }

    func testLoadStringSyntaxError() throws {
        let lua = try XCTUnwrap(LuaState())
        XCTAssertFalse(lua.loadString("function conky_x( malformed"))
    }

    // MARK: argument parsing

    func testSplitFunction() {
        XCTAssertEqual(LuaObject.splitFunction("fn a b c").0, "fn")
        XCTAssertEqual(LuaObject.splitFunction("fn a b c").1, "a b c")
        XCTAssertEqual(LuaObject.splitFunction("solo").1, nil)
        XCTAssertEqual(LuaObject.splitFunction(nil).0, "")
    }

    func testDropSizePrefix() {
        // A leading "h,w" token is dropped for bar/gauge/graph.
        XCTAssertEqual(LuaObject.dropSize("4,100 myfunc args"), "myfunc args")
        XCTAssertEqual(LuaObject.dropSize("myfunc args"), "myfunc args")   // no size token
    }

    // MARK: end-to-end through the Engine (lua_load)

    private func withLuaConfig(_ text: String, _ body: (String) -> Void) {
        let path = NSTemporaryDirectory() + "lahey-test-\(UUID().uuidString).lua"
        try? """
        function conky_hello(n) return "Hello, " .. (n or "?") end
        function conky_pct() return 75 end
        """.write(toFile: path, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(atPath: path) }
        var config = Config()
        config.luaLoad = [path]
        config.text = text
        body(renderPlainText(Engine(config: config).tick()))
    }

    func testLuaObjectsThroughEngine() {
        withLuaConfig("${lua hello Lahey}|${lua_bar pct}") { out in
            XCTAssertTrue(out.hasPrefix("Hello, Lahey"), "got: \(out)")
            // lua_bar pct → 75% → ascii bar with fill.
            XCTAssertTrue(out.contains("#"), "expected a filled bar; got: \(out)")
        }
    }

    func testLuaParseRendersResult() {
        // conky_hello returns text containing no objects; lua_parse still renders it.
        withLuaConfig("${lua_parse hello x}") { out in
            XCTAssertEqual(out, "Hello, x")
        }
    }

    func testConfigParsesLuaLoad() {
        let config = ConfigParser.parse("conky.config = { lua_load = '/a/one.lua /b/two.lua' }")
        XCTAssertEqual(config.luaLoad, ["/a/one.lua", "/b/two.lua"])
    }
}
