// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import XCTest
@testable import Lahey

/// `${exec}` / `${execi}` command substitution.
final class ExecTests: XCTestCase {
    func testRunShellTrimsOutput() {
        XCTAssertEqual(runShell("echo hello"), "hello")
        XCTAssertEqual(runShell("printf 'a\\nb\\n'"), "a\nb")   // trailing newline trimmed
    }

    func testExecObject() {
        guard case let .text(out) = ExecObject().evaluate(ObjectContext(argument: "echo hi")) else {
            return XCTFail("expected text")
        }
        XCTAssertEqual(out, "hi")
    }

    func testExecEmptyArg() {
        XCTAssertEqual(ExecObject().evaluate(ObjectContext(argument: nil)), .text(""))
    }

    func testExeciParsesIntervalAndCaches() {
        let execi = ExeciObject()
        // Long interval → second call returns the cached first result even though
        // the command output would change.
        let first = execi.evaluate(ObjectContext(argument: "1000 date +%s%N 2>/dev/null || date +%s"))
        let second = execi.evaluate(ObjectContext(argument: "1000 date +%s%N 2>/dev/null || date +%s"))
        XCTAssertEqual(first, second)
    }

    func testExecViaTemplate() {
        let out = renderPlainText(TextTemplate(source: "out: ${exec echo hi}").evaluate(registry: .standard()))
        XCTAssertEqual(out, "out: hi")
    }
}
