// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import XCTest
@testable import Lahey

/// `${lowercase}` / `${uppercase}` / `${startcase}` / `${rstrip}` / `${eval}` /
/// `${catp}` — text objects whose argument is itself conky.text.
final class TextTransformTests: XCTestCase {

    // MARK: ASCII transforms (match Conky's C tolower/toupper/isspace, misc.cc)

    func testAsciiLowercaseUppercaseAreAsciiOnly() {
        XCTAssertEqual(asciiLowercased("Hello WORLD 123"), "hello world 123")
        XCTAssertEqual(asciiUppercased("Hello world 123"), "HELLO WORLD 123")
        // Non-ASCII letters are left untouched (Conky's tolower/toupper are byte-wise).
        XCTAssertEqual(asciiUppercased("café"), "CAFé")
        XCTAssertEqual(asciiLowercased("CAFÉ"), "cafÉ")
    }

    func testStartcaseCapitalisesEachWord() {
        XCTAssertEqual(asciiStartcase("hello world"), "Hello World")
        XCTAssertEqual(asciiStartcase("THE quick bROWN"), "The Quick Brown")
        // Tabs and newlines are word boundaries too (C isspace).
        XCTAssertEqual(asciiStartcase("two\twords\nhere"), "Two\tWords\nHere")
    }

    func testRstripDropsTrailingWhitespaceOnly() {
        XCTAssertEqual(asciiRstrip("trailing   \t\n"), "trailing")
        XCTAssertEqual(asciiRstrip("  leading kept"), "  leading kept")
        XCTAssertEqual(asciiRstrip("none"), "none")
    }

    // MARK: through the Engine (exercises the registry back-ref injection)

    private func render(_ text: String) -> String {
        var config = Config()
        config.text = text
        return renderPlainText(Engine(config: config).tick())
    }

    func testUppercaseLiteralArgument() {
        XCTAssertEqual(render("${uppercase hello world}"), "HELLO WORLD")
        XCTAssertEqual(render("${lowercase Hello WORLD}"), "hello world")
        XCTAssertEqual(render("${startcase hello world}"), "Hello World")
    }

    /// The argument must be evaluated as a sub-template, not emitted literally:
    /// `${uppercase ${nodename}}` uppercases the resolved host name.
    func testTransformEvaluatesSubtemplate() {
        let node = render("${nodename}")
        XCTAssertFalse(node.isEmpty, "precondition: nodename should resolve")
        XCTAssertEqual(render("${uppercase ${nodename}}"), asciiUppercased(node))
        XCTAssertEqual(render("${lowercase ${nodename}}"), asciiLowercased(node))
    }

    /// `${eval}` evaluates twice: `$$` collapses to `$` on the first pass, so the
    /// second pass sees `${nodename}` and resolves it (print_evaluate, common.cc).
    func testEvalDoublePass() {
        let node = render("${nodename}")
        XCTAssertEqual(render("${eval $${nodename}}"), node)
    }

    func testEmptyArgumentsAreEmpty() {
        XCTAssertEqual(render("${uppercase}"), "")
        XCTAssertEqual(render("${eval}"), "")
        XCTAssertEqual(render("${catp}"), "")
    }

    /// `${catp file}` reads a file and evaluates its contents (unlike `${cat}`).
    func testCatpEvaluatesFileContents() throws {
        let path = NSTemporaryDirectory() + "lahey-catp-test.txt"
        try "host=${nodename}".write(toFile: path, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(atPath: path) }
        let node = render("${nodename}")
        XCTAssertEqual(render("${catp \(path)}"), "host=\(node)")
    }

    // MARK: execp / execpi (run a command, parse output as a template)

    func testExecpParsesCommandOutputAsTemplate() {
        // The command prints `${uppercase hi}` (single-quoted, so the shell does
        // not touch it); execp must then evaluate it as a template → "HI".
        XCTAssertEqual(render("${execp echo '${uppercase hi}'}"), "HI")
    }

    func testExecpPlainOutput() {
        XCTAssertEqual(render("${execp echo plain}"), "plain")
    }

    func testExecpiRendersAndCaches() {
        let obj = ExecpiObject()
        // No registry wired → output passes through verbatim (fallback path).
        guard case let .text(r) = obj.evaluate(ObjectContext(argument: "9999 echo cached")) else {
            return XCTFail("expected text")
        }
        XCTAssertEqual(r, "cached")
        // Second call within the interval returns the cached output.
        guard case let .text(r2) = obj.evaluate(ObjectContext(argument: "9999 echo cached")) else {
            return XCTFail("expected text")
        }
        XCTAssertEqual(r2, "cached")
    }

    // MARK: combine

    func testCombineArgSplit() {
        guard let (l, sep, r) = CombineObject.parseArg("${nodename} - ${kernel}") else {
            return XCTFail("expected a split")
        }
        XCTAssertEqual(l, "${nodename}")
        XCTAssertEqual(sep, " - ")
        XCTAssertEqual(r, "${kernel}")
    }

    func testCombineColumnsSideBySide() {
        // var1 has two lines, var2 has one; var2 sits to the right of var1's first
        // line, padded to var1's widest line; the second row keeps var1 alone.
        let out = render("${combine ${execp printf 'aa\\nb'} | ${execp printf 'X'}}")
        XCTAssertEqual(out, "aa | X\nb ")
    }

    func testCombineEmptyOnBadArg() {
        XCTAssertEqual(render("${combine just one}"), "")
    }
}
