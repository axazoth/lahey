// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import XCTest
@testable import Lahey

/// Template syntax beyond conditionals: bare `$name`, `$$`, brace vs bare.
final class TemplateTests: XCTestCase {
    private func render(_ source: String) -> String {
        renderPlainText(TextTemplate(source: source).evaluate(registry: .standard()))
    }

    func testBareDollarObjectSubstitutes() {
        let r = render("now $time")
        XCTAssertTrue(r.hasPrefix("now "))
        XCTAssertFalse(r.contains("$time"))   // substituted, not literal
    }

    func testBareStopsAtNonIdentifier() {
        let r = render("$time/$time")
        XCTAssertFalse(r.contains("$time"))
        XCTAssertTrue(r.contains("/"))
    }

    func testDoubleDollarIsLiteral() {
        XCTAssertEqual(render("price $$5"), "price $5")
    }

    func testBracedAndBareBothResolve() {
        XCTAssertNotNil(Int(render("${time %Y}")))   // a 4-digit year via args form
        XCTAssertFalse(render("$time").isEmpty)        // bare form, default format
    }

    func testUnknownBareRendersLiterally() {
        XCTAssertEqual(render("$nosuchobj"), "$nosuchobj")
    }

    func testTrailingDollarIsLiteral() {
        XCTAssertEqual(render("cost: $"), "cost: $")
    }
}
