// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import XCTest
@testable import Lahey

/// `${alignr}` / `${alignc}` object behavior. (The two-pass pixel positioning
/// lives in the GUI renderer and is verified visually.)
final class AlignTests: XCTestCase {
    func testAlignrDefaultAndOffset() {
        XCTAssertEqual(AlignObject(kind: .right).evaluate(ObjectContext(argument: nil)), .align(.right, 0))
        XCTAssertEqual(AlignObject(kind: .right).evaluate(ObjectContext(argument: "20")), .align(.right, 20))
    }

    func testAligncOffset() {
        XCTAssertEqual(AlignObject(kind: .center).evaluate(ObjectContext(argument: "5")), .align(.center, 5))
    }

    func testRegisteredInStandard() {
        XCTAssertNotNil(ObjectRegistry.standard().object(named: "alignr"))
        XCTAssertNotNil(ObjectRegistry.standard().object(named: "alignc"))
    }

    func testAlignProducesNoConsoleText() {
        // Alignment is a GUI directive; console rendering just concatenates.
        let fragments = TextTemplate(source: "a${alignr}b").evaluate(registry: .standard())
        XCTAssertEqual(renderPlainText(fragments), "ab")
    }
}
