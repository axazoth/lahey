// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import XCTest
@testable import Lahey

/// `${texeci}` / `${texecpi}` — threaded (non-blocking) interval exec.
final class TexeciTests: XCTestCase {

    /// The first call must return immediately (empty), never blocking the tick on
    /// the command; the output appears on a later evaluation once the background
    /// run completes.
    func testNonBlockingThenPopulates() {
        let obj = TexeciObject(parseOutput: false)
        let ctx = ObjectContext(argument: "9999 echo hello")

        XCTAssertEqual(obj.evaluate(ctx), .text(""), "first call should be non-blocking → empty")

        // Poll for the async result (bounded), re-evaluating each time.
        var got = ""
        let deadline = Date().addingTimeInterval(3)
        while Date() < deadline {
            if case let .text(t) = obj.evaluate(ctx), !t.isEmpty { got = t; break }
            usleep(20_000)
        }
        XCTAssertEqual(got, "hello")
    }

    /// `texecpi` parses the command output as a template. Without a registry the
    /// output passes through verbatim, but the threaded caching still applies.
    func testTexecpiParsesOutput() {
        let obj = TexeciObject(parseOutput: true)
        let ctx = ObjectContext(argument: "9999 printf done")
        _ = obj.evaluate(ctx)
        var got = ""
        let deadline = Date().addingTimeInterval(3)
        while Date() < deadline {
            if case let .text(t) = obj.evaluate(ctx), !t.isEmpty { got = t; break }
            usleep(20_000)
        }
        XCTAssertEqual(got, "done")
    }

    func testInvalidArgIsEmpty() {
        let obj = TexeciObject(parseOutput: false)
        XCTAssertEqual(obj.evaluate(ObjectContext(argument: nil)), .text(""))
        XCTAssertEqual(obj.evaluate(ObjectContext(argument: "nointerval")), .text(""))
    }

    func testRegisteredInEngine() {
        var config = Config()
        config.text = "${texeci 5 echo x}"
        // Engine wiring must not crash and returns a (possibly empty) first tick.
        _ = Engine(config: config).tick()
    }
}
