// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import Foundation

/// `${curl uri (interval_in_minutes)}` — download `uri` and display the response
/// body, refreshing at most once per interval. Conky fetches with libcurl on a
/// background thread (`../conky/src/data/network/ccurl_thread.cc`); the native
/// port uses `URLSession`, which is inherently asynchronous, so the render tick
/// never blocks on the network. The default interval is 15 minutes
/// (ccurl_thread.cc:209-219); an explicit value is in minutes.
///
/// Each tick returns the most recently fetched body and, when the interval has
/// elapsed, kicks off the next fetch in the background.
final class CurlObject: LaheyObject {
    static let name = "curl"

    private struct Entry { var body: String; var lastRun: Date; var running: Bool }
    private var cache: [String: Entry] = [:]
    private let lock = NSLock()
    private let session: URLSession

    init(session: URLSession = .shared) { self.session = session }

    func evaluate(_ context: ObjectContext) -> ObjectValue {
        guard let (url, interval) = Self.parse(context.argument) else { return .text("") }
        let key = url.absoluteString
        let now = Date()

        lock.lock()
        let entry = cache[key]
        let current = entry?.body ?? ""
        let shouldRun = entry == nil || (!entry!.running && now.timeIntervalSince(entry!.lastRun) >= interval)
        if shouldRun { cache[key] = Entry(body: current, lastRun: now, running: true) }
        lock.unlock()

        if shouldRun {
            session.dataTask(with: url) { [weak self] data, _, _ in
                guard let self else { return }
                let body = data.flatMap { String(data: $0, encoding: .utf8) } ?? ""
                self.lock.lock()
                self.cache[key] = Entry(body: body, lastRun: Date(), running: false)
                self.lock.unlock()
            }.resume()
        }
        return .text(current)
    }

    /// Parse `uri [interval_minutes]`. The URI is the first whitespace-delimited
    /// token; an optional interval (minutes) follows. Default 15 min; a
    /// non-positive interval falls back to 1 s (ccurl_thread.cc uses the update
    /// interval there, the smallest cadence Lahey has). Returns nil for a missing
    /// or unparseable URL.
    static func parse(_ argument: String?) -> (url: URL, interval: TimeInterval)? {
        guard let argument = argument?.trimmingCharacters(in: .whitespaces), !argument.isEmpty else {
            return nil
        }
        let tokens = argument.split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init)
        guard let first = tokens.first, let url = URL(string: first), url.scheme != nil else { return nil }
        var interval: TimeInterval = 15 * 60
        if tokens.count >= 2, let minutes = Double(tokens[1]) {
            interval = minutes > 0 ? minutes * 60 : 1
        }
        return (url, interval)
    }
}
