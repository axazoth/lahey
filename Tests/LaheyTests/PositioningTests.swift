// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import XCTest
@testable import Lahey

/// `${offset}` / `${goto}` / `${voffset}` / `${hr}` directive objects.
final class PositioningTests: XCTestCase {
    private func render(_ source: String) -> String {
        renderPlainText(TextTemplate(source: source).evaluate(registry: .standard()))
    }

    func testEmittedValues() {
        XCTAssertEqual(OffsetObject().evaluate(ObjectContext(argument: "20")), .offset(20))
        XCTAssertEqual(GotoObject().evaluate(ObjectContext(argument: "100")), .goto(100))
        XCTAssertEqual(VoffsetObject().evaluate(ObjectContext(argument: "-5")), .voffset(-5))
        XCTAssertEqual(HrObject().evaluate(ObjectContext(argument: "2")), .hr(2))
        XCTAssertEqual(HrObject().evaluate(ObjectContext(argument: nil)), .hr(1))   // default thickness
    }

    func testRegisteredInStandard() {
        let registry = ObjectRegistry.standard()
        for name in ["offset", "goto", "voffset", "hr", "tab", "stippled_hr"] {
            XCTAssertNotNil(registry.object(named: name), name)
        }
    }

    func testConsoleRendering() {
        XCTAssertEqual(render("a${offset 20}b"), "ab")        // positioning: no console text
        XCTAssertTrue(render("$hr").contains("─"))            // hr: a dashed line
        XCTAssertTrue(render("top\n$hr\nbottom").contains("─"))
    }

    // MARK: tab (scan_tab — specials.cc:870-886)

    func testTabEmittedValues() {
        XCTAssertEqual(TabObject().evaluate(ObjectContext(argument: nil)), .tab(width: 10, start: 0))
        XCTAssertEqual(TabObject().evaluate(ObjectContext(argument: "30 5")), .tab(width: 30, start: 5))
        // A lone value is the start, not the width (scan_tab falls back to "%d").
        XCTAssertEqual(TabObject().evaluate(ObjectContext(argument: "7")), .tab(width: 10, start: 7))
        // Non-positive width clamps to 1.
        XCTAssertEqual(TabObject().evaluate(ObjectContext(argument: "0 4")), .tab(width: 1, start: 4))
        XCTAssertEqual(render("a${tab 40}b"), "ab")           // positioning: no console text
    }

    // MARK: stippled_hr (scan_stippled_hr — specials.cc:701-721)

    func testStippledHrEmittedValues() {
        // Default: space from stippled_borders (2), height 1, width 0 (full).
        XCTAssertEqual(StippledHrObject().evaluate(ObjectContext(argument: nil)),
                       .stippledHr(thickness: 1, space: 2, width: 0))
        // "space height width"
        XCTAssertEqual(StippledHrObject().evaluate(ObjectContext(argument: "3 2 80")),
                       .stippledHr(thickness: 2, space: 3, width: 80))
        // space and height clamp to ≥1.
        XCTAssertEqual(StippledHrObject().evaluate(ObjectContext(argument: "0 0")),
                       .stippledHr(thickness: 1, space: 1, width: 0))
        XCTAssertTrue(render("$stippled_hr").contains("╌"))   // dashed console line
    }
}
