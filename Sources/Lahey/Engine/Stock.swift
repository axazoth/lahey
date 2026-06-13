// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import Foundation

/// `${stock symbol data}` — display a field of a stock quote.
///
/// Conky's original implementation scraped Yahoo's CSV quote API, which Yahoo
/// shut down in 2017. This native port targets the modern, keyless Yahoo v8
/// chart JSON endpoint (`query1.finance.yahoo.com/v8/finance/chart/<symbol>`),
/// reading the `chart.result[0].meta` object. The fetch is asynchronous
/// (`URLSession`), so the render tick never blocks; results are cached per symbol
/// and refreshed at most every 5 minutes.
///
/// Conky accepted ~60 legacy Yahoo field codes; the modern `meta` object exposes
/// a subset. The widely-used fields below are mapped faithfully; codes the modern
/// API doesn't provide (e.g. bid/ask, moving averages) yield empty text.
final class StockObject: LaheyObject {
    static let name = "stock"

    private struct Entry { var meta: [String: Any]; var lastRun: Date; var running: Bool }
    private var cache: [String: Entry] = [:]
    private let lock = NSLock()
    private let session: URLSession
    private let refreshInterval: TimeInterval = 300

    init(session: URLSession = .shared) { self.session = session }

    func evaluate(_ context: ObjectContext) -> ObjectValue {
        let parts = (context.argument ?? "").split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init)
        guard parts.count >= 2,
              let url = Self.quoteURL(symbol: parts[0]) else { return .text("") }
        let symbol = parts[0]
        let field = parts[1]
        let now = Date()

        lock.lock()
        let entry = cache[symbol]
        let meta = entry?.meta ?? [:]
        let shouldRun = entry == nil || (!entry!.running && now.timeIntervalSince(entry!.lastRun) >= refreshInterval)
        if shouldRun { cache[symbol] = Entry(meta: meta, lastRun: now, running: true) }
        lock.unlock()

        if shouldRun {
            session.dataTask(with: url) { [weak self] data, _, _ in
                guard let self else { return }
                let parsed = data.flatMap(Self.parseMeta) ?? [:]
                self.lock.lock()
                self.cache[symbol] = Entry(meta: parsed, lastRun: Date(), running: false)
                self.lock.unlock()
            }.resume()
        }
        return .text(Self.field(field, from: meta))
    }

    /// Build the v8 chart URL for a symbol (percent-encoded).
    static func quoteURL(symbol: String) -> URL? {
        guard !symbol.isEmpty,
              let escaped = symbol.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed)
        else { return nil }
        return URL(string: "https://query1.finance.yahoo.com/v8/finance/chart/\(escaped)")
    }

    /// Extract `chart.result[0].meta` from a v8 chart JSON response.
    static func parseMeta(_ data: Data) -> [String: Any]? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let chart = root["chart"] as? [String: Any],
              let results = chart["result"] as? [[String: Any]],
              let meta = results.first?["meta"] as? [String: Any] else { return nil }
        return meta
    }

    /// Map a Conky stock field code to the corresponding modern `meta` value.
    /// Returns "" for an empty `meta` or an unsupported/derived-unavailable code.
    static func field(_ code: String, from meta: [String: Any]) -> String {
        guard !meta.isEmpty else { return "" }
        func num(_ key: String) -> Double? { (meta[key] as? NSNumber)?.doubleValue }
        let price = num("regularMarketPrice")
        let prevClose = num("chartPreviousClose") ?? num("previousClose")

        switch code.lowercased() {
        case "price", "last", "l1", "lastprice":   return price.map(Self.fmt) ?? ""
        case "high", "h":                          return num("regularMarketDayHigh").map(Self.fmt) ?? ""
        case "low", "g":                           return num("regularMarketDayLow").map(Self.fmt) ?? ""
        case "open", "o":                          return num("regularMarketOpen").map(Self.fmt) ?? ""
        case "volume", "v":                        return num("regularMarketVolume").map { String(Int($0)) } ?? ""
        case "previousclose", "pc", "y":           return prevClose.map(Self.fmt) ?? ""
        case "52weekhigh", "52whigh":              return num("fiftyTwoWeekHigh").map(Self.fmt) ?? ""
        case "52weeklow", "52wlow":                return num("fiftyTwoWeekLow").map(Self.fmt) ?? ""
        case "currency":                           return (meta["currency"] as? String) ?? ""
        case "symbol", "s":                        return (meta["symbol"] as? String) ?? ""
        case "exchange", "x":                      return (meta["exchangeName"] as? String) ?? ""
        case "change", "c1":
            guard let p = price, let pc = prevClose else { return "" }
            return Self.fmt(p - pc)
        case "changep", "cip", "p2":
            guard let p = price, let pc = prevClose, pc != 0 else { return "" }
            return Self.fmt((p - pc) / pc * 100)
        default:
            return ""   // legacy Yahoo code with no modern equivalent
        }
    }

    /// Format a quote number: trim a trailing ".0" but keep up to two decimals.
    private static func fmt(_ value: Double) -> String {
        if value == value.rounded() { return String(Int(value)) }
        return String(format: "%.2f", value)
    }
}
