// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import XCTest
@testable import Lahey

/// `${font}` spec parsing + directive behavior.
final class FontTests: XCTestCase {
    func testParseFamilyAndSize() {
        let spec = FontSpec.parse("Menlo:size=14")
        XCTAssertEqual(spec.family, "Menlo")
        XCTAssertEqual(spec.size, 14)
        XCTAssertFalse(spec.bold)
        XCTAssertFalse(spec.italic)
    }

    func testParseStyles() {
        let spec = FontSpec.parse("Helvetica Neue:size=12:bold:italic")
        XCTAssertEqual(spec.family, "Helvetica Neue")
        XCTAssertEqual(spec.size, 12)
        XCTAssertTrue(spec.bold)
        XCTAssertTrue(spec.italic)
    }

    func testFontObjectResetVsSet() {
        XCTAssertEqual(FontObject().evaluate(ObjectContext(argument: nil)), .font(nil))
        guard case let .font(spec?) = FontObject().evaluate(ObjectContext(argument: "Menlo:size=10")) else {
            return XCTFail("expected a font value")
        }
        XCTAssertEqual(spec.family, "Menlo")
        XCTAssertEqual(spec.size, 10)
    }

    func testFontProducesNoConsoleText() {
        // ${font} is a style directive; console output ignores it.
        let fragments = TextTemplate(source: "${font Menlo:size=10}hi${font}").evaluate(registry: .standard())
        XCTAssertEqual(renderPlainText(fragments), "hi")
    }
}
