// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import XCTest
@testable import Lahey

/// conkyrc subset parsing (ADR-0002 v1): static `conky.config{}` + `conky.text[[]]`.
final class ConfigParserTests: XCTestCase {
    func testParsesConfigAndText() {
        let source = """
        -- a leading comment
        conky.config = {
            update_interval = 2.0,
            alignment = 'bottom_left',
            gap_x = 15,
            gap_y = 40,
            default_color = '#ff0000',
            color0 = 'blue',        -- inline comment
            own_window = true,      -- unknown key, ignored
        }

        conky.text = [[
        CPU ${cpu}%
        ${time %H:%M}
        ]]
        """
        let config = ConfigParser.parse(source)
        XCTAssertEqual(config.updateInterval, 2.0)
        XCTAssertEqual(config.defaultColor, Color(1, 0, 0))
        XCTAssertEqual(config.colors[0], Color(0, 0, 1))
        XCTAssertTrue(config.text.contains("CPU ${cpu}%"))
        XCTAssertTrue(config.text.contains("${time %H:%M}"))
        guard case let .fixed(alignment, gap) = config.placement else {
            return XCTFail("expected fixed placement")
        }
        XCTAssertEqual(gap.x, 15)
        XCTAssertEqual(gap.y, 40)
        switch alignment { case .bottomLeft: break; default: XCTFail("expected bottom_left") }
    }

    func testTextWithDashesAndBracesSurvives() {
        // `--` and braces inside conky.text must NOT be treated as comments/table —
        // the text block is extracted before comment stripping.
        let source = """
        conky.config = { update_interval = 1 }
        conky.text = [[
        ${if_existing /}-- not a comment -- {literal}${endif}
        ]]
        """
        let config = ConfigParser.parse(source)
        XCTAssertTrue(config.text.contains("-- not a comment --"))
        XCTAssertTrue(config.text.contains("{literal}"))
    }

    func testMissingPiecesUseDefaults() {
        let config = ConfigParser.parse("conky.text = [[ hi ]]")
        XCTAssertTrue(config.text.contains("hi"))
        XCTAssertEqual(config.updateInterval, 1.0)   // Config default
    }

    func testDoubleQuotedStringsAndShortAlignment() {
        let config = ConfigParser.parse(#"conky.config = { alignment = "tr", default_color = "white" }"#)
        XCTAssertEqual(config.defaultColor, Color(1, 1, 1))
        guard case let .fixed(alignment, _) = config.placement else { return XCTFail() }
        switch alignment { case .topRight: break; default: XCTFail("expected top_right") }
    }

    // MARK: lahey.* preferred table names (conky.* still accepted)

    func testLaheyTableNames() {
        let config = ConfigParser.parse("""
        lahey.config = { update_interval = 3, default_color = 'red' }
        lahey.text = [[
        ${nodename}
        ]]
        """)
        XCTAssertEqual(config.updateInterval, 3)
        XCTAssertEqual(config.defaultColor, Color(1, 0, 0))
        XCTAssertTrue(config.text.contains("${nodename}"))
    }

    func testConkyTableNamesStillWork() {
        let config = ConfigParser.parse("conky.config = { update_interval = 5 }\nconky.text = [[hi]]")
        XCTAssertEqual(config.updateInterval, 5)
        XCTAssertEqual(config.text, "hi")
    }
}
