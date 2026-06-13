// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import XCTest
@testable import Lahey

/// Font palette `${fontN}` and the `${outlinecolor}` / `${shadecolor}` directives.
final class StylingTests: XCTestCase {

    // MARK: fontN palette (core.cc:810-837)

    func testFontPaletteAppliesTemplate() {
        let palette = ["DejaVu Sans Mono:size=10:bold", "", "Menlo:size=14"]
        let f0 = FontPaletteObject(index: 0, palette: palette).evaluate(ObjectContext(argument: nil))
        XCTAssertEqual(f0, .font(FontSpec(family: "DejaVu Sans Mono", size: 10, bold: true, italic: false)))
        let f2 = FontPaletteObject(index: 2, palette: palette).evaluate(ObjectContext(argument: nil))
        XCTAssertEqual(f2, .font(FontSpec(family: "Menlo", size: 14)))
    }

    func testEmptyOrOutOfRangeFontResets() {
        let palette = ["", "Menlo"]
        XCTAssertEqual(FontPaletteObject(index: 0, palette: palette).evaluate(ObjectContext(argument: nil)), .font(nil))
        XCTAssertEqual(FontPaletteObject(index: 9, palette: palette).evaluate(ObjectContext(argument: nil)), .font(nil))
    }

    func testFontPaletteRegisteredInEngine() {
        var config = Config()
        config.fontTemplates[1] = "Menlo:size=12"
        config.text = "${font1}x"
        let fragments = Engine(config: config).tick()
        XCTAssertTrue(fragments.contains(.object(.font(FontSpec(family: "Menlo", size: 12)))),
                      "expected font1 to emit its template spec; got \(fragments)")
    }

    func testConkyrcParsesFontTemplates() {
        let config = ConfigParser.parse(
            "conky.config = { font_template0 = 'Menlo:size=12', font_template4 = 'Courier' }")
        XCTAssertEqual(config.fontTemplates[0], "Menlo:size=12")
        XCTAssertEqual(config.fontTemplates[4], "Courier")
        XCTAssertEqual(config.fontTemplates[1], "")
    }

    // MARK: outlinecolor / shadecolor (core.cc:1451-1463)

    func testOutlineAndShadeColorEmit() {
        XCTAssertEqual(OutlineColorObject().evaluate(ObjectContext(argument: "red")),
                       .outlineColor(Color(1, 0, 0)))
        XCTAssertEqual(ShadeColorObject().evaluate(ObjectContext(argument: "#000000")),
                       .shadeColor(Color(0, 0, 0)))
        // No / invalid argument clears the effect.
        XCTAssertEqual(OutlineColorObject().evaluate(ObjectContext(argument: nil)), .outlineColor(nil))
        XCTAssertEqual(ShadeColorObject().evaluate(ObjectContext(argument: "")), .shadeColor(nil))
    }

    func testStyleDirectivesRegisteredAndNoConsoleText() {
        // outlinecolor/shadecolor are Engine-registered (like ${color}).
        var config = Config()
        config.text = "a${outlinecolor red}b${shadecolor black}c"
        let out = renderPlainText(Engine(config: config).tick())
        XCTAssertEqual(out, "abc")   // style directives produce no console text
    }
}
