// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import Foundation
import Darwin

/// A single IPv6 address bound to an interface, with its prefix length and a
/// one-letter scope code matching Conky's `v6addr` struct (linux.cc:743–761).
struct IPv6Address {
    var address: String     // textual form via inet_ntop
    var netmask: UInt8      // prefix length (number of set bits in the netmask)
    var scope: Character    // G(lobal)/H(ost)/L(ink)/S(ite)/C(ompat) or '/' unspecified
}

/// Per-interface snapshot collected by `NetworkSource`.
struct InterfaceStats {
    var recvSpeed: Double = 0       // bytes/sec download
    var transSpeed: Double = 0      // bytes/sec upload
    var totalRecv: UInt64 = 0       // cumulative bytes received since start
    var totalTrans: UInt64 = 0      // cumulative bytes transmitted since start
    var ipv4Address: String = ""    // first AF_INET address for this interface
    var ipv4Addresses: [String] = []        // all AF_INET addresses (for `addrs`)
    var ipv6Addresses: [IPv6Address] = []    // all AF_INET6 addresses (for `v6addrs`)

    fileprivate var lastReadRecv: UInt32 = 0
    fileprivate var lastReadTrans: UInt32 = 0
    fileprivate var initialized: Bool = false
}

/// Network statistics via `getifaddrs(3)`. One pass per update tick collects all
/// per-interface data: byte-counter deltas for speed/totals and the IPv4 address.
/// Mirrors Conky's `update_net_stats()` (darwin.mm:701–769), including the 32-bit
/// rollover correction on `ifi_ibytes`/`ifi_obytes` (darwin.mm:742–762).
/// `upInterfaces` contains names of interfaces with both IFF_UP and IFF_RUNNING set —
/// matching conky's `interface_up()` default strictness (net_stat.cc:540–562).
final class NetworkSource: DataSource {
    let id = "network"

    private(set) var interfaces: [String: InterfaceStats] = [:]
    private(set) var upInterfaces: Set<String> = []
    /// Interface names in first-seen `getifaddrs` order, deduplicated. Conky's
    /// `${iface N}` indexes a 1-based list built from the routing table
    /// (linux.cc:394); macOS has no Darwin equivalent, so we take the native
    /// `getifaddrs` traversal order as the faithful analog.
    private(set) var orderedInterfaces: [String] = []
    private var lastRefresh: Date = Date.distantPast

    init() { refresh() }

    func refresh() {
        let now = Date()
        let delta = now.timeIntervalSince(lastRefresh)
        lastRefresh = now
        guard delta > 0.0001 else { return }

        var ifap: UnsafeMutablePointer<ifaddrs>? = nil
        guard getifaddrs(&ifap) == 0, let head = ifap else { return }
        defer { freeifaddrs(ifap) }

        // Address lists are rebuilt from scratch each tick (an interface's
        // addresses can come and go); the byte counters below persist. Mirrors
        // conky clearing v6addrs at the top of update_ipv6_net_stats (linux.cc:713).
        for key in interfaces.keys {
            interfaces[key]?.ipv4Addresses.removeAll(keepingCapacity: true)
            interfaces[key]?.ipv6Addresses.removeAll(keepingCapacity: true)
        }

        var newUpIfaces: Set<String> = []
        var newOrdered: [String] = []
        var seenOrdered: Set<String> = []
        var cursor: UnsafeMutablePointer<ifaddrs>? = head
        while let ifa = cursor {
            defer { cursor = ifa.pointee.ifa_next }
            guard let namePtr = ifa.pointee.ifa_name else { continue }
            let name = String(cString: namePtr)
            if seenOrdered.insert(name).inserted { newOrdered.append(name) }
            let flags = ifa.pointee.ifa_flags
            // Track IFF_UP|IFF_RUNNING per interface (net_stat.cc:540-562 default strictness)
            if (flags & UInt32(IFF_UP)) != 0 && (flags & UInt32(IFF_RUNNING)) != 0 {
                newUpIfaces.insert(name)
            }
            guard (flags & UInt32(IFF_UP)) != 0 else { continue }
            guard let addr = ifa.pointee.ifa_addr else { continue }

            let family = addr.pointee.sa_family

            if family == sa_family_t(AF_LINK) {
                guard let rawData = ifa.pointee.ifa_data else { continue }
                let ifd = rawData.assumingMemoryBound(to: if_data.self)
                let r = ifd.pointee.ifi_ibytes
                let t = ifd.pointee.ifi_obytes
                var s = interfaces[name] ?? InterfaceStats()
                let prevRecv = s.totalRecv
                let prevTrans = s.totalTrans
                if s.initialized {
                    // 32-bit rollover correction (darwin.mm:742–762)
                    let dr: UInt64 = r < s.lastReadRecv
                        ? UInt64(UInt32.max - s.lastReadRecv) + UInt64(r)
                        : UInt64(r - s.lastReadRecv)
                    let dt: UInt64 = t < s.lastReadTrans
                        ? UInt64(UInt32.max - s.lastReadTrans) + UInt64(t)
                        : UInt64(t - s.lastReadTrans)
                    s.totalRecv += dr
                    s.totalTrans += dt
                    s.recvSpeed = Double(s.totalRecv - prevRecv) / delta
                    s.transSpeed = Double(s.totalTrans - prevTrans) / delta
                }
                s.lastReadRecv = r
                s.lastReadTrans = t
                s.initialized = true
                interfaces[name] = s

            } else if family == sa_family_t(AF_INET) {
                addr.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { sinPtr in
                    var inAddr = sinPtr.pointee.sin_addr
                    var buf = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
                    guard inet_ntop(AF_INET, &inAddr, &buf, socklen_t(INET_ADDRSTRLEN)) != nil else { return }
                    let text = String(cString: buf)
                    var s = interfaces[name] ?? InterfaceStats()
                    // `addr` keeps the first AF_INET; `addrs` keeps them all.
                    if s.ipv4Address.isEmpty { s.ipv4Address = text }
                    s.ipv4Addresses.append(text)
                    interfaces[name] = s
                }

            } else if family == sa_family_t(AF_INET6) {
                // conky's print_v6addrs is Linux-only (net_stat.cc:272/287 guarded by
                // __linux__); no Darwin backend exists. Implemented from getifaddrs per
                // docs/parity-matrix.md:264. Scope derived from the address itself,
                // mapped to conky's G/H/L/S/C letters (linux.cc:743–761).
                addr.withMemoryRebound(to: sockaddr_in6.self, capacity: 1) { sin6Ptr in
                    var in6 = sin6Ptr.pointee.sin6_addr
                    var buf = [CChar](repeating: 0, count: Int(INET6_ADDRSTRLEN))
                    guard inet_ntop(AF_INET6, &in6, &buf, socklen_t(INET6_ADDRSTRLEN)) != nil else { return }
                    let text = String(cString: buf)
                    let prefix = ifa.pointee.ifa_netmask
                        .map { prefixLength(ofIPv6Netmask: $0) } ?? 0
                    var s = interfaces[name] ?? InterfaceStats()
                    s.ipv6Addresses.append(IPv6Address(address: text,
                                                       netmask: prefix,
                                                       scope: scopeLetter(of: in6)))
                    interfaces[name] = s
                }
            }
        }
        upInterfaces = newUpIfaces
        orderedInterfaces = newOrdered
    }
}

/// Count the contiguous leading set bits of an IPv6 netmask `sockaddr_in6`,
/// yielding the CIDR prefix length conky prints after `-n` (net_stat.cc:304).
private func prefixLength(ofIPv6Netmask sa: UnsafeMutablePointer<sockaddr>) -> UInt8 {
    sa.withMemoryRebound(to: sockaddr_in6.self, capacity: 1) { sin6 in
        var bits: UInt8 = 0
        withUnsafeBytes(of: sin6.pointee.sin6_addr) { raw in
            for byte in raw { bits += UInt8(byte.nonzeroBitCount) }
        }
        return bits
    }
}

/// Map an IPv6 address to conky's scope letter (linux.cc:743–761, variables.yaml:
/// v6addrs). macOS lacks the if_inet6 scope field, so we classify by address
/// prefix using the standard `IN6_IS_ADDR_*` predicates.
private func scopeLetter(of addr: in6_addr) -> Character {
    let b = withUnsafeBytes(of: addr) { Array($0) }   // 16 bytes, network order
    let isUnspecified = b.allSatisfy { $0 == 0 }
    let isLoopback = b[0..<15].allSatisfy { $0 == 0 } && b[15] == 1
    if isUnspecified { return "/" }
    if isLoopback { return "H" }                       // ::1 is host-local
    if b[0] == 0xfe && (b[1] & 0xc0) == 0x80 { return "L" }   // fe80::/10 link-local
    if b[0] == 0xfe && (b[1] & 0xc0) == 0xc0 { return "S" }   // fec0::/10 site-local
    // ::a.b.c.d IPv4-compatible (deprecated): first 12 bytes zero, not loopback/unspec
    if b[0..<12].allSatisfy({ $0 == 0 }) { return "C" }
    return "G"
}

/// Format a bytes-per-second rate in auto-scaled IEC units (e.g. "1.3KiB/s"),
/// matching Conky's `human_readable` output style for network speeds.
func humanSpeed(_ bytesPerSec: Double) -> String {
    let units = ["B/s", "KiB/s", "MiB/s", "GiB/s", "TiB/s"]
    var value = bytesPerSec
    var unit = 0
    while value >= 1024, unit < units.count - 1 {
        value /= 1024
        unit += 1
    }
    return unit == 0 ? "\(Int(value.rounded()))B/s" : String(format: "%.1f%@", value, units[unit])
}
