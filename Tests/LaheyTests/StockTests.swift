// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import XCTest
@testable import Lahey

/// `${stock}` — modern (keyless Yahoo v8 chart JSON) port. Field mapping and URL
/// building are tested against synthetic data; no real network is used.
final class StockTests: XCTestCase {

    private let meta: [String: Any] = [
        "regularMarketPrice": 150.5,
        "chartPreviousClose": 148.0,
        "regularMarketDayHigh": 151.25,
        "regularMarketDayLow": 149.0,
        "regularMarketOpen": 149.5,
        "regularMarketVolume": 1_234_567,
        "fiftyTwoWeekHigh": 200.0,
        "fiftyTwoWeekLow": 100.0,
        "currency": "USD",
        "symbol": "AAPL",
        "exchangeName": "NMS",
    ]

    func testCoreFieldsMap() {
        XCTAssertEqual(StockObject.field("price", from: meta), "150.50")
        XCTAssertEqual(StockObject.field("high", from: meta), "151.25")
        XCTAssertEqual(StockObject.field("low", from: meta), "149")
        XCTAssertEqual(StockObject.field("open", from: meta), "149.50")
        XCTAssertEqual(StockObject.field("volume", from: meta), "1234567")
        XCTAssertEqual(StockObject.field("52weekhigh", from: meta), "200")
        XCTAssertEqual(StockObject.field("currency", from: meta), "USD")
        XCTAssertEqual(StockObject.field("symbol", from: meta), "AAPL")
    }

    func testDerivedChangeFields() {
        XCTAssertEqual(StockObject.field("change", from: meta), "2.50")     // 150.5 - 148
        XCTAssertEqual(StockObject.field("changep", from: meta), "1.69")    // 2.5/148*100
    }

    func testUnsupportedAndEmptyMeta() {
        XCTAssertEqual(StockObject.field("bid", from: meta), "")            // not in v8 meta
        XCTAssertEqual(StockObject.field("200ma", from: meta), "")
        XCTAssertEqual(StockObject.field("price", from: [:]), "")           // no data yet
    }

    func testQuoteURL() {
        XCTAssertEqual(StockObject.quoteURL(symbol: "AAPL")?.absoluteString,
                       "https://query1.finance.yahoo.com/v8/finance/chart/AAPL")
        XCTAssertNil(StockObject.quoteURL(symbol: ""))
    }

    func testParseMetaFromJSON() {
        let json = """
        {"chart":{"result":[{"meta":{"regularMarketPrice":42.0,"symbol":"X"}}],"error":null}}
        """.data(using: .utf8)!
        let parsed = StockObject.parseMeta(json)
        XCTAssertEqual((parsed?["regularMarketPrice"] as? NSNumber)?.doubleValue, 42.0)
        XCTAssertEqual(parsed?["symbol"] as? String, "X")
    }

    /// First evaluation must be non-blocking (empty until the async fetch lands)
    /// and a missing data field yields empty.
    func testEvaluateNonBlockingAndArgValidation() {
        let obj = StockObject()
        XCTAssertEqual(obj.evaluate(ObjectContext(argument: "AAPL price")), .text(""))
        XCTAssertEqual(obj.evaluate(ObjectContext(argument: "AAPL")), .text(""))   // needs a data field
        XCTAssertEqual(obj.evaluate(ObjectContext(argument: nil)), .text(""))
    }

    func testRegisteredInStandard() {
        XCTAssertNotNil(ObjectRegistry.standard().object(named: "stock"))
    }
}
