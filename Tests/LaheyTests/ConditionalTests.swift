// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import XCTest
@testable import Lahey

/// `${if_*}/${else}/${endif}` conditionals + nested-brace parsing.
final class ConditionalTests: XCTestCase {
    private func render(_ source: String) -> String {
        renderPlainText(TextTemplate(source: source).evaluate(registry: .standard()))
    }

    func testIfExistingTrue() {
        XCTAssertEqual(render("${if_existing /}yes${else}no${endif}"), "yes")
    }

    func testIfExistingFalseTakesElse() {
        XCTAssertEqual(render("${if_existing /no/such/path}yes${else}no${endif}"), "no")
    }

    func testIfExistingFalseNoElse() {
        XCTAssertEqual(render("a${if_existing /no/such}X${endif}b"), "ab")
    }

    func testIfEmptyTrue() {
        XCTAssertEqual(render("${if_empty }EMPTY${endif}"), "EMPTY")
    }

    func testIfEmptyFalse() {
        XCTAssertEqual(render("${if_empty x}EMPTY${endif}"), "")
    }

    func testNestedConditionals() {
        // outer true; inner false → inner else; then the outer body continues
        let s = "${if_existing /}A${if_existing /nope}B${else}C${endif}D${endif}"
        XCTAssertEqual(render(s), "ACD")
    }

    func testNestedBracesInArgument() {
        // brace-matching: the nested ${time} must not terminate the outer ${if_empty}.
        // time renders non-empty, so the body is suppressed.
        XCTAssertEqual(render("${if_empty ${time %Y}}shown${endif}"), "")
    }

    func testPlainTemplatesUnaffected() {
        let r = render("hello ${time %Y}")
        XCTAssertTrue(r.hasPrefix("hello "))
        XCTAssertNotNil(Int(r.dropFirst("hello ".count)))   // the 4-digit year
    }

    // MARK: if_running

    func testIfRunningKnownProcessIsTrue() {
        // launchd (pid 1) is always running; its p_comm is "launchd"
        let src = ProcessSource()
        src.refresh()
        let cond = IfRunningCondition(source: src)
        XCTAssertTrue(cond.test(argument: "launchd", registry: .standard()),
                      "launchd should always be in the process list")
    }

    func testIfRunningBogusProcessIsFalse() {
        let src = ProcessSource()
        src.refresh()
        let cond = IfRunningCondition(source: src)
        XCTAssertFalse(cond.test(argument: "zzz-no-such-process-xyz", registry: .standard()))
    }

    func testIfRunningEmptyArgIsFalse() {
        let src = ProcessSource()
        src.refresh()
        XCTAssertFalse(IfRunningCondition(source: src).test(argument: nil, registry: .standard()))
        XCTAssertFalse(IfRunningCondition(source: src).test(argument: "  ", registry: .standard()))
    }

    // MARK: if_up

    func testIfUpLoopbackIsUp() {
        // lo0 (loopback) always has IFF_UP | IFF_RUNNING on macOS
        let src = NetworkSource()
        src.refresh()
        XCTAssertTrue(IfUpCondition(source: src).test(argument: "lo0", registry: .standard()),
                      "lo0 should always be IFF_UP|IFF_RUNNING; upInterfaces=\(src.upInterfaces)")
    }

    func testIfUpBogusInterfaceIsFalse() {
        let src = NetworkSource()
        src.refresh()
        XCTAssertFalse(IfUpCondition(source: src).test(argument: "zzz99", registry: .standard()))
    }

    func testIfUpEmptyArgIsFalse() {
        let src = NetworkSource()
        XCTAssertFalse(IfUpCondition(source: src).test(argument: nil, registry: .standard()))
        XCTAssertFalse(IfUpCondition(source: src).test(argument: "", registry: .standard()))
    }

    // MARK: if_mounted

    func testIfMountedRootIsTrue() {
        let src = DiskSource()
        src.refresh()
        XCTAssertTrue(IfMountedCondition(source: src).test(argument: "/", registry: .standard()),
                      "root filesystem should always be mounted")
    }

    func testIfMountedBogusPathIsFalse() {
        let src = DiskSource()
        src.refresh()
        XCTAssertFalse(IfMountedCondition(source: src).test(argument: "/zzz/no/such/mount", registry: .standard()))
    }

    func testIfMountedEmptyArgIsFalse() {
        let src = DiskSource()
        XCTAssertFalse(IfMountedCondition(source: src).test(argument: nil, registry: .standard()))
    }

    // MARK: if_match / evaluateIfMatch

    func testIfMatchNumericComparisons() {
        XCTAssertEqual(evaluateIfMatch("10 > 5"),   true)
        XCTAssertEqual(evaluateIfMatch("5 > 10"),   false)
        XCTAssertEqual(evaluateIfMatch("5 < 10"),   true)
        XCTAssertEqual(evaluateIfMatch("10 == 10"), true)
        XCTAssertEqual(evaluateIfMatch("10 != 9"),  true)
        XCTAssertEqual(evaluateIfMatch("5 <= 5"),   true)
        XCTAssertEqual(evaluateIfMatch("5 >= 6"),   false)
    }

    func testIfMatchFloatComparisons() {
        XCTAssertEqual(evaluateIfMatch("3.14 > 2.0"), true)
        XCTAssertEqual(evaluateIfMatch("1.0 == 1.0"), true)
        XCTAssertEqual(evaluateIfMatch("2.5 != 2.5"), false)
    }

    func testIfMatchQuotedStringComparisons() {
        XCTAssertEqual(evaluateIfMatch("\"hello\" == \"hello\""), true)
        XCTAssertEqual(evaluateIfMatch("\"a\" != \"b\""),         true)
        XCTAssertEqual(evaluateIfMatch("\"abc\" < \"abd\""),      true)
    }

    func testIfMatchUnparseable() {
        XCTAssertNil(evaluateIfMatch("no operator here"))
        XCTAssertNil(evaluateIfMatch("notQuoted == notQuoted"))
    }

    func testIfMatchRegisteredInEngine() {
        // A literal if_match expression that evaluates to true/false via Engine
        var cfg = Config()
        cfg.text = "${if_match 10 > 5}yes${else}no${endif}"
        let engine = Engine(config: cfg)
        let result = renderPlainText(engine.tick())
        XCTAssertEqual(result, "yes", "if_match 10 > 5 should be true, got: \(result)")
    }
}
