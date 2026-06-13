// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import XCTest
@testable import Lahey

/// `${curl}` argument parsing and non-blocking contract
/// (`../conky/src/data/network/ccurl_thread.cc`). No real network is used.
final class CurlTests: XCTestCase {

    func testDefaultIntervalIs15Minutes() {
        let parsed = CurlObject.parse("https://example.com/data")
        XCTAssertEqual(parsed?.url.absoluteString, "https://example.com/data")
        XCTAssertEqual(parsed?.interval, 15 * 60)
    }

    func testExplicitIntervalInMinutes() {
        XCTAssertEqual(CurlObject.parse("https://x.test 5")?.interval, 5 * 60)
        // Non-positive interval falls back to the smallest cadence (1 s).
        XCTAssertEqual(CurlObject.parse("https://x.test 0")?.interval, 1)
    }

    func testRejectsMissingOrSchemelessURL() {
        XCTAssertNil(CurlObject.parse(nil))
        XCTAssertNil(CurlObject.parse(""))
        XCTAssertNil(CurlObject.parse("not a url"))   // first token "not" has no scheme
    }

    func testInvalidArgumentEvaluatesEmpty() {
        XCTAssertEqual(CurlObject().evaluate(ObjectContext(argument: nil)), .text(""))
        XCTAssertEqual(CurlObject().evaluate(ObjectContext(argument: "garbage")), .text(""))
    }

    /// The first evaluation must return immediately (empty) without blocking the
    /// tick on the network request.
    func testFirstCallIsNonBlocking() {
        let obj = CurlObject()
        // A non-routable address: the call must still return instantly.
        let value = obj.evaluate(ObjectContext(argument: "http://127.0.0.1:9/none 99"))
        XCTAssertEqual(value, .text(""))
    }

    func testRegisteredInStandard() {
        XCTAssertNotNil(ObjectRegistry.standard().object(named: "curl"))
    }
}
