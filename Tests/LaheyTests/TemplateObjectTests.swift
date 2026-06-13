// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import XCTest
@testable import Lahey

/// `${templateN}` — conkyrc-defined reusable templates with `\N` argument
/// substitution (`../conky/src/content/template.cc`).
final class TemplateObjectTests: XCTestCase {

    // MARK: backslash_escape (template.cc:49-103)

    func testBackslashSubstitutesNumberedArgs() {
        XCTAssertEqual(TemplateObject.backslashExpand("\\1=\\2", args: ["a", "b"]), "a=b")
        // \\ → \, \  → space, \n → newline.
        XCTAssertEqual(TemplateObject.backslashExpand("x\\\\y", args: []), "x\\y")
        XCTAssertEqual(TemplateObject.backslashExpand("a\\ b", args: []), "a b")
        XCTAssertEqual(TemplateObject.backslashExpand("a\\nb", args: []), "a\nb")
    }

    func testBackslashOutOfRangeDropsBackslash() {
        // \5 with only two args: drop the backslash, keep the digit (upstream break).
        XCTAssertEqual(TemplateObject.backslashExpand("\\5", args: ["a", "b"]), "5")
    }

    // MARK: argument splitting (template.cc:128-152)

    func testSplitArgsOnSpaces() {
        XCTAssertEqual(TemplateObject.splitArgs("root /"), ["root", "/"])
        XCTAssertEqual(TemplateObject.splitArgs("  a   b c "), ["a", "b", "c"])
        XCTAssertEqual(TemplateObject.splitArgs(nil), [])
    }

    func testSplitArgsKeepsEscapedSpaces() {
        // `a\ b` is one argument containing a literal space.
        XCTAssertEqual(TemplateObject.splitArgs("a\\ b c"), ["a b", "c"])
    }

    // MARK: end-to-end through the Engine

    private func render(_ text: String, templates: [Int: String]) -> String {
        var config = Config()
        config.text = text
        for (slot, body) in templates { config.templates[slot] = body }
        return renderPlainText(Engine(config: config).tick())
    }

    func testTemplatePlainSubstitution() {
        XCTAssertEqual(render("${template0 x y}", templates: [0: "\\1=\\2"]), "x=y")
    }

    /// template.cc:108 example: `template1 = "$\1\2"`; `${template1 node name}`
    /// builds the text `$nodename`, which is then evaluated as the object.
    func testTemplateExpandsThenEvaluates() {
        let host = render("${nodename}", templates: [:])
        XCTAssertFalse(host.isEmpty)
        XCTAssertEqual(render("${template1 node name}", templates: [1: "$\\1\\2"]), host)
    }

    func testUnsetTemplateIsEmpty() {
        XCTAssertEqual(render("${template5 a b}", templates: [:]), "")
    }

    // MARK: conkyrc parsing

    func testParserReadsTemplateBodies() {
        let config = ConfigParser.parse(
            "conky.config = { template0 = '\\1 and \\2', template3 = 'x' }")
        XCTAssertEqual(config.templates[0], "\\1 and \\2")
        XCTAssertEqual(config.templates[3], "x")
        XCTAssertEqual(config.templates[1], "")   // unset stays empty
    }
}
