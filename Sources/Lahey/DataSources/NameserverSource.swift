// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import Foundation

/// DNS nameservers parsed from /etc/resolv.conf.
/// Mirrors conky's update_dns_data() in net_stat.cc:616–630: opens
/// /etc/resolv.conf, collects every line that begins with "nameserver ".
final class NameserverSource: DataSource {
    let id = "nameserver"
    private(set) var nameservers: [String] = []

    init() { refresh() }

    func refresh() {
        guard let content = try? String(contentsOfFile: "/etc/resolv.conf", encoding: .utf8) else {
            nameservers = []
            return
        }
        nameservers = content.components(separatedBy: .newlines).compactMap { line -> String? in
            guard line.hasPrefix("nameserver ") else { return nil }
            let addr = String(line.dropFirst(11)).trimmingCharacters(in: .whitespaces)
            return addr.isEmpty ? nil : addr
        }
    }
}
