// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import Foundation
import Darwin

// Conky text objects. Each maps an object name + args to a value, reading from a
// `DataSource` where one is needed. Authoritative semantics:
// `../conky/doc/variables.yaml`. See `docs/parity-matrix.md` for coverage.

/// `${cpu (cpuN)}` — CPU usage as an integer percent (the template adds `%`).
/// SLICE 2: total CPU only; per-core `cpuN` arrives with the multi-core work.
struct CPUObject: LaheyObject {
    static let name = "cpu"
    let source: CPUSource
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        .text(String(Int(source.usage.rounded())))
    }
}

/// `${cpubar}` — CPU usage as a progress bar (0…1). SLICE 5: default size; the
/// `height,width` argument and per-core `cpuN` come later.
struct CPUBarObject: LaheyObject {
    static let name = "cpubar"
    let source: CPUSource
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        .bar(fraction: source.usage / 100)
    }
}

/// `${membar}` — memory usage as a progress bar (0…1).
struct MemoryBarObject: LaheyObject {
    static let name = "membar"
    let source: MemorySource
    /// Which fraction (0…1) to fill. Defaults to overall used% (`${membar}`); the
    /// macOS-native `${memusedbar}`/`${memcachedbar}` pass appUsed%/cached% instead.
    var fraction: (MemorySource) -> Double = { $0.percent / 100 }
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        .bar(fraction: fraction(source))
    }
}

/// `${cpugauge}` — CPU usage as a semicircular dial (0…1).
struct CPUGaugeObject: LaheyObject {
    static let name = "cpugauge"
    let source: CPUSource
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        .gauge(fraction: source.usage / 100)
    }
}

/// `${memgauge}` — memory usage as a semicircular dial (0…1). The `fraction`
/// closure defaults to overall used% (`${memgauge}`); the macOS-native
/// `${memusedgauge}`/`${memcachedgauge}` pass appUsed%/cached% instead.
struct MemoryGaugeObject: LaheyObject {
    static let name = "memgauge"
    let source: MemorySource
    var fraction: (MemorySource) -> Double = { $0.percent / 100 }
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        .gauge(fraction: fraction(source))
    }
}

/// `${cpugraph}` / `${memgraph}` — a scrolling history graph. Stateful (a class):
/// it keeps a ring of recent samples (each 0…1) and pushes the current value on
/// every tick, exactly like Conky's graph specials. The `sample` closure adapts
/// whichever data source feeds it.
final class GraphObject: LaheyObject {
    static let name = "graph"
    private let sample: () -> Double
    private let capacity: Int
    private var history: [Double] = []

    init(capacity: Int = 60, sample: @escaping () -> Double) {
        self.capacity = capacity
        self.sample = sample
    }

    func evaluate(_ context: ObjectContext) -> ObjectValue {
        history.append(sample())
        if history.count > capacity {
            history.removeFirst(history.count - capacity)
        }
        return .graph(history: history)
    }
}

/// `${mem}` / `${memmax}` / `${memfree}` / `${memperc}` / `${memwired}` /
/// `${memactive}` / `${meminactive}`. Byte values are human-readable; percent is
/// an integer. darwin.mm:616 (`update_meminfo`): category counts × pagesize.
///
/// macOS-native extensions (NOT Conky names — Conky's darwin.mm leaves these unset,
/// so the Conky-named `${cached}`/`${memavail}` stay faithful 0B stubs elsewhere):
/// `${memused}`/`${memusedperc}` (Memory Used = App+Wired+Compressed, excludes cache),
/// `${memcached}`/`${memcachedperc}` (Cached Files), `${memavailable}`/
/// `${memavailableperc}` (free + reclaimable), `${memcompressed}` (compressor pool).
/// Identity: `${memused}` + `${memcached}` == `${memusedcached}` (Activity Monitor's
/// used incl. cache — differs from Conky's `${mem}`, which counts speculative
/// read-ahead as free).
struct MemoryObject: LaheyObject {
    enum Field {
        case used, total, free, percent, wired, active, inactive
        case appUsed, cached, available, compressed, usedCached
        case appUsedPercent, cachedPercent, availablePercent
    }
    static let name = "mem"
    let source: MemorySource
    let field: Field
    /// Insert a space before the byte unit (`66.2 GiB`). Conky-named objects leave
    /// this `false` (Conky fidelity); the macOS-native ones set it `true`.
    var spaced: Bool = false
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        switch field {
        case .used:     return .text(humanBytes(source.usedBytes, spaced: spaced))
        case .total:    return .text(humanBytes(source.totalBytes, spaced: spaced))
        case .free:     return .text(humanBytes(source.freeBytes, spaced: spaced))
        case .percent:  return .text(String(Int(source.percent.rounded())))
        case .wired:    return .text(humanBytes(source.wiredBytes, spaced: spaced))
        case .active:   return .text(humanBytes(source.activeBytes, spaced: spaced))
        case .inactive: return .text(humanBytes(source.inactiveBytes, spaced: spaced))
        case .appUsed:    return .text(humanBytes(source.appUsedBytes, spaced: spaced))
        case .usedCached: return .text(humanBytes(source.usedCachedBytes, spaced: spaced))
        case .cached:     return .text(humanBytes(source.cachedBytes, spaced: spaced))
        case .available:  return .text(humanBytes(source.availableBytes, spaced: spaced))
        case .compressed: return .text(humanBytes(source.compressorBytes, spaced: spaced))
        case .appUsedPercent:   return .text(String(Int(source.appUsedPercent.rounded())))
        case .cachedPercent:    return .text(String(Int(source.cachedPercent.rounded())))
        case .availablePercent: return .text(String(Int(source.availablePercent.rounded())))
        }
    }
}

/// `${memavail}` / `${buffers}` / `${cached}` / `${shmem}` / `${memdirty}` /
/// `${memlaundry}` / `${legacymem}` / `${free_bufcache}` / `${free_cached}` —
/// memory fields that `update_meminfo` never populates on Darwin. darwin.mm:616-620
/// only sets mem/memwithbuffers/memfree/memeasyfree; these stay at their
/// zero-initialised value (unlike Linux/BSD, which set them — e.g.
/// bsdcommon.cc:440 `info.legacymem = info.mem`, linux.cc:267-268
/// `info.free_cached`/`info.free_bufcache`). So a faithful macOS port prints `0B`
/// for all of them.
struct MemUnsetObject: LaheyObject {
    static let name = "memavail"
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        .text(humanBytes(0))
    }
}

// ── macOS-native system metrics (Lahey extensions; no Conky object names) ──

/// `${mem_pressure}` — macOS memory-pressure level: "normal" / "warn" / "critical"
/// from `kern.memorystatus_vm_pressure_level`. The honest "is the system short on
/// memory" signal — unlike `${memperc}`, which reads high merely because cache fills RAM.
struct MemPressureObject: LaheyObject {
    static let name = "mem_pressure"
    let source: MemorySource
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        switch source.pressureLevel {
        case 2:  return .text("warn")
        case 4:  return .text("critical")
        default: return .text("normal")   // 1 = normal
        }
    }
}

/// `${thermal_pressure}` — macOS thermal state: "nominal" / "fair" / "serious" /
/// "critical" from `ProcessInfo.thermalState` (the system throttling signal; no Conky
/// analog).
struct ThermalPressureObject: LaheyObject {
    static let name = "thermal_pressure"
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        switch ProcessInfo.processInfo.thermalState {
        case .nominal:    return .text("nominal")
        case .fair:       return .text("fair")
        case .serious:    return .text("serious")
        case .critical:   return .text("critical")
        @unknown default: return .text("nominal")
        }
    }
}

/// `${cpu_perf_cores}` / `${cpu_efficiency_cores}` — Apple Silicon logical-core counts
/// per performance level, from `hw.perflevel{0,1}.logicalcpu`. Empty on Intel (no
/// perflevels). Static — read once.
struct CoreCountObject: LaheyObject {
    enum Field { case performance, efficiency }
    static let name = "cpu_perf_cores"   // placeholder; registered per-field in Engine.swift
    let field: Field
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        let v = field == .performance ? Self.perf : Self.efficiency
        return .text(v.map(String.init) ?? "")
    }
    static let perf: Int? = sysctlIntByName("hw.perflevel0.logicalcpu")
    static let efficiency: Int? = sysctlIntByName("hw.perflevel1.logicalcpu")
}

/// `${power_source}` — system power source: "AC" / "Battery" / "UPS".
struct PowerSourceObject: LaheyObject {
    static let name = "power_source"
    let source: BatterySource
    func evaluate(_ context: ObjectContext) -> ObjectValue { .text(source.providingPower) }
}

/// `${battery_health}` / `${battery_cycles}` — battery condition from the
/// AppleSmartBattery IORegistry node. health is "N%" (AppleRawMaxCapacity ÷
/// DesignCapacity, == Settings' "Maximum Capacity"). Empty when no battery (desktops).
struct BatteryConditionObject: LaheyObject {
    enum Field { case health, cycles }
    static let name = "battery_health"   // placeholder; registered per-field in Engine.swift
    let source: BatterySource
    let field: Field
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        switch field {
        case .health: return .text(source.healthPercent.map { "\($0)%" } ?? "")
        case .cycles: return .text(source.cycleCount.map(String.init) ?? "")
        }
    }
}

/// Read an integer-valued named sysctl (e.g. `hw.perflevel0.logicalcpu`), or nil if the
/// key is absent (e.g. on Intel, which has no perflevels).
private func sysctlIntByName(_ name: String) -> Int? {
    var value: Int32 = 0
    var size = MemoryLayout<Int32>.size
    guard sysctlbyname(name, &value, &size, nil, 0) == 0 else { return nil }
    return Int(value)
}

/// `${uptime}` / `${uptime_short}` — time since boot (`sysctl kern.boottime`).
struct UptimeObject: LaheyObject {
    static let name = "uptime"
    let short: Bool
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        let seconds = max(0, Date().timeIntervalSince1970 - Self.bootTime)
        return .text(formatUptime(seconds, short: short))
    }

    /// Boot instant (epoch seconds), read once — it doesn't change while running.
    static let bootTime: TimeInterval = {
        var mib: [Int32] = [CTL_KERN, KERN_BOOTTIME]
        var tv = timeval()
        var len = MemoryLayout<timeval>.size
        guard sysctl(&mib, u_int(mib.count), &tv, &len, nil, 0) == 0 else { return 0 }
        return TimeInterval(tv.tv_sec) + TimeInterval(tv.tv_usec) / 1_000_000
    }()
}

/// `${loadavg (1|2|3)}` — system load averages from `getloadavg(3)`. No argument
/// prints all three (1-, 5-, 15-minute); an argument selects one.
struct LoadObject: LaheyObject {
    static let name = "loadavg"
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        var loads = [Double](repeating: 0, count: 3)
        let n = getloadavg(&loads, 3)
        guard n == 3 else { return .text("") }
        if let arg = context.argument, let which = Int(arg), (1...3).contains(which) {
            return .text(String(format: "%.2f", loads[which - 1]))
        }
        return .text(loads.map { String(format: "%.2f", $0) }.joined(separator: " "))
    }
}

/// `${swap}` / `${swapmax}` / `${swapfree}` / `${swapperc}`. Byte values are
/// human-readable; percent is an integer. See darwin.mm:622-629 for field mapping.
struct SwapObject: LaheyObject {
    enum Field { case used, total, free, percent }
    static let name = "swap"
    let source: SwapSource
    let field: Field
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        switch field {
        case .used: return .text(humanBytes(source.usedBytes))
        case .total: return .text(humanBytes(source.totalBytes))
        case .free: return .text(humanBytes(source.freeBytes))
        case .percent: return .text(String(Int(source.percent.rounded())))
        }
    }
}

/// `${swapbar}` — swap usage as a progress bar (0…1).
struct SwapBarObject: LaheyObject {
    static let name = "swapbar"
    let source: SwapSource
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        .bar(fraction: source.percent / 100)
    }
}

/// `${color (name|#rrggbb)}` — change the drawing color for subsequent text. No
/// argument resets to the default color. The renderer applies it as a style
/// change; it produces no visible text.
struct ColorObject: LaheyObject {
    static let name = "color"
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        guard let arg = context.argument, !arg.isEmpty else { return .color(nil) }
        return .color(Color.parse(arg))   // unparseable → nil → reset to default
    }
}

/// `${colorN}` (N=0–9) — switch to palette slot N from `conky.config.colorN`.
struct PaletteColorObject: LaheyObject {
    static let name = "color0"
    let index: Int
    let palette: [Color?]
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        .color(index >= 0 && index < palette.count ? palette[index] : nil)
    }
}

/// `${downspeed (net)}` — download speed in auto-scaled IEC units (e.g. "1.3KiB/s").
/// darwin.mm:761: recv_speed = (recv − last_recv) / delta
struct DownSpeedObject: LaheyObject {
    static let name = "downspeed"
    let source: NetworkSource
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        let iface = context.argument?.trimmingCharacters(in: .whitespaces) ?? ""
        return .text(humanSpeed(source.interfaces[iface]?.recvSpeed ?? 0))
    }
}

/// `${upspeed (net)}` — upload speed in auto-scaled IEC units.
/// darwin.mm:762: trans_speed = (trans − last_trans) / delta
struct UpSpeedObject: LaheyObject {
    static let name = "upspeed"
    let source: NetworkSource
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        let iface = context.argument?.trimmingCharacters(in: .whitespaces) ?? ""
        return .text(humanSpeed(source.interfaces[iface]?.transSpeed ?? 0))
    }
}

/// `${downspeedf (net)}` — download speed in KiB/s with one decimal (darwin.mm:761).
struct DownSpeedFObject: LaheyObject {
    static let name = "downspeedf"
    let source: NetworkSource
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        let iface = context.argument?.trimmingCharacters(in: .whitespaces) ?? ""
        let kib = (source.interfaces[iface]?.recvSpeed ?? 0) / 1024
        return .text(String(format: "%.1f KiB", kib))
    }
}

/// `${upspeedf (net)}` — upload speed in KiB/s with one decimal (darwin.mm:762).
struct UpSpeedFObject: LaheyObject {
    static let name = "upspeedf"
    let source: NetworkSource
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        let iface = context.argument?.trimmingCharacters(in: .whitespaces) ?? ""
        let kib = (source.interfaces[iface]?.transSpeed ?? 0) / 1024
        return .text(String(format: "%.1f KiB", kib))
    }
}

/// `${totaldown (net)}` — cumulative bytes received since Lahey started.
/// Accumulates recv deltas from first sample (darwin.mm:746–762, ns->recv).
struct TotalDownObject: LaheyObject {
    static let name = "totaldown"
    let source: NetworkSource
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        let iface = context.argument?.trimmingCharacters(in: .whitespaces) ?? ""
        return .text(humanBytes(source.interfaces[iface]?.totalRecv ?? 0))
    }
}

/// `${totalup (net)}` — cumulative bytes transmitted since Lahey started.
/// Accumulates trans deltas from first sample (darwin.mm:753–762, ns->trans).
struct TotalUpObject: LaheyObject {
    static let name = "totalup"
    let source: NetworkSource
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        let iface = context.argument?.trimmingCharacters(in: .whitespaces) ?? ""
        return .text(humanBytes(source.interfaces[iface]?.totalTrans ?? 0))
    }
}

/// `${addr (iface)}` — IPv4 address of the named interface, or "No Address".
/// darwin.mm:733–734: scans AF_INET siblings of the AF_LINK entry.
struct AddrObject: LaheyObject {
    static let name = "addr"
    let source: NetworkSource
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        let iface = context.argument?.trimmingCharacters(in: .whitespaces) ?? ""
        let ip = source.interfaces[iface]?.ipv4Address ?? ""
        return .text(ip.isEmpty ? "No Address" : ip)
    }
}

/// `${iface (number)}` — Nth interface name (1-based), or the comma-separated
/// list of all interfaces when no number is given. Conky: variables.yaml `iface`,
/// callback `print_iface` (linux.cc:459–483) — `interfaces_arr` is 1-based.
struct IfaceObject: LaheyObject {
    static let name = "iface"
    let source: NetworkSource
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        let arg = context.argument?.trimmingCharacters(in: .whitespaces) ?? ""
        let order = source.orderedInterfaces
        if arg.isEmpty {
            return .text(order.joined(separator: ", "))
        }
        guard let n = Int(arg), n >= 1, n <= order.count else { return .text("") }
        return .text(order[n - 1])
    }
}

/// `${addrs (iface)}` — all IPv4 addresses of an interface, comma-separated, or
/// "0.0.0.0" if none. Conky: variables.yaml `addrs`, callback `print_addrs`
/// (net_stat.cc:273–284) — Linux-only there; implemented natively from getifaddrs.
struct AddrsObject: LaheyObject {
    static let name = "addrs"
    let source: NetworkSource
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        let iface = context.argument?.trimmingCharacters(in: .whitespaces)
        let name = (iface?.isEmpty ?? true) ? "en0" : iface!   // DEFAULTNETDEV
        let addrs = source.interfaces[name]?.ipv4Addresses ?? []
        return .text(addrs.isEmpty ? "0.0.0.0" : addrs.joined(separator: ", "))
    }
}

/// `${v6addrs (-n) (-s) (iface)}` — all IPv6 addresses of an interface, comma-
/// separated; `-n`/`--netmask` appends `/prefix`, `-s`/`--scope` appends `(X)`.
/// "No Address" if none. Conky: variables.yaml `v6addrs`, callback `print_v6addrs`
/// (net_stat.cc:287–317) — Linux-only there; implemented natively from getifaddrs.
struct V6AddrsObject: LaheyObject {
    static let name = "v6addrs"
    let source: NetworkSource
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        var showNetmask = false
        var showScope = false
        var iface = ""
        // Arg order is flags then interface (net_stat.cc:159–181); `-ns` packs both.
        for token in (context.argument ?? "").split(whereSeparator: { $0 == " " }) {
            let t = String(token)
            if t == "-n" || t == "--netmask" {
                showNetmask = true
            } else if t == "-s" || t == "--scope" {
                showScope = true
            } else if t.hasPrefix("-") {
                if t.contains("n") { showNetmask = true }
                if t.contains("s") { showScope = true }
            } else {
                iface = t
            }
        }
        let name = iface.isEmpty ? "en0" : iface   // DEFAULTNETDEV
        let addrs = source.interfaces[name]?.ipv6Addresses ?? []
        guard !addrs.isEmpty else { return .text("No Address") }
        let parts = addrs.map { a -> String in
            var s = a.address
            if showNetmask { s += "/\(a.netmask)" }
            if showScope { s += "(\(a.scope))" }
            return s
        }
        return .text(parts.joined(separator: ", "))
    }
}

/// `${gw_iface}` — name of the default gateway interface, or "N/A".
/// linux.cc:452–466 (Linux reads /proc/net/route); macOS: SCDynamicStore
/// "State:/Network/Global/IPv4" → "PrimaryInterface".
struct GwIfaceObject: LaheyObject {
    static let name = "gw_iface"
    let source: GatewaySource
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        let iface = source.gatewayInterface
        return .text(iface.isEmpty ? "N/A" : iface)
    }
}

/// `${gw_ip}` — IPv4 address of the default gateway, or "N/A".
/// linux.cc:485–497 (Linux reads /proc/net/route); macOS: SCDynamicStore
/// "State:/Network/Global/IPv4" → "Router".
struct GwIPObject: LaheyObject {
    static let name = "gw_ip"
    let source: GatewaySource
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        let ip = source.gatewayIP
        return .text(ip.isEmpty ? "N/A" : ip)
    }
}

/// `${nameserver (index)}` — nth nameserver from /etc/resolv.conf (default index 0).
/// net_stat.cc:616–641: opens /etc/resolv.conf, collects "nameserver <addr>" lines,
/// prints ns_list[obj->data.l] (empty string if index out of range).
struct NameserverObject: LaheyObject {
    static let name = "nameserver"
    let source: NameserverSource
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        let idx = context.argument.flatMap { Int($0.trimmingCharacters(in: .whitespaces)) } ?? 0
        guard source.nameservers.indices.contains(idx) else { return .text("") }
        return .text(source.nameservers[idx])
    }
}

/// `${tcp_portmon port_begin port_end item (index)}` — query established TCP
/// connections whose local port is in `[port_begin, port_end]`.
///
/// Argument grammar matches conky's `sscanf(arg, "%d %d %31s %d")`
/// (`tcp-portmon.cc:43-88`): 3 args for `count`, 4 (with a 0-based connection
/// index) for the per-connection items. Items mirror `peek_tcp_port_monitor`
/// (`libtcp-portmon.cc:386-446`):
///   `count` → connections in range; `rip`/`lip` → numeric remote/local IP;
///   `rhost`/`lhost` → reverse-DNS name (numeric on failure);
///   `rport`/`lport` → port number; `rservice`/`lservice` → service name from
///   `/etc/services` (numeric port on failure).
/// An out-of-range index yields empty output (conky clears the buffer and
/// returns, `libtcp-portmon.cc:380-384`); malformed arguments also yield empty
/// (conky rejects them at config-parse time, which Lahey has no hook for here).
struct TCPPortMonObject: LaheyObject {
    static let name = "tcp_portmon"
    let source: TCPPortMonSource

    func evaluate(_ context: ObjectContext) -> ObjectValue {
        let tokens = (context.argument ?? "").split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init)
        // 3 or 4 tokens; ports valid and ordered; index (if present) >= 0.
        guard tokens.count == 3 || tokens.count == 4,
              let begin = Int(tokens[0]), let end = Int(tokens[1]),
              (1...65535).contains(begin), (1...65535).contains(end), begin <= end
        else { return .text("") }

        let item = tokens[2]
        let matched = source.connections.filter { (begin...end).contains(Int($0.localPort)) }

        if item == "count" {
            // `count` takes the 3-arg form only.
            guard tokens.count == 3 else { return .text("") }
            return .text(String(matched.count))
        }

        // All other items require a non-negative connection index.
        guard tokens.count == 4, let idx = Int(tokens[3]), idx >= 0 else { return .text("") }
        guard matched.indices.contains(idx) else { return .text("") }
        let c = matched[idx]

        switch item {
        case "rip":      return .text(c.remoteIP)
        case "lip":      return .text(c.localIP)
        case "rport":    return .text(String(c.remotePort))
        case "lport":    return .text(String(c.localPort))
        case "rhost":    return .text(hostName(ip: c.remoteIP, family: c.family))
        case "lhost":    return .text(hostName(ip: c.localIP, family: c.family))
        case "rservice": return .text(serviceName(port: c.remotePort))
        case "lservice": return .text(serviceName(port: c.localPort))
        default:         return .text("")
        }
    }
}

/// Service name for a TCP port from `/etc/services` (`getservbyport`), the
/// numeric port string when none is registered. Conky resolves this via
/// `getnameinfo` without `NI_NUMERICSERV` (`libtcp-portmon.cc:412-416`), which
/// reads the same database.
func serviceName(port: UInt16) -> String {
    guard let ent = getservbyport(Int32(UInt16(bigEndian: port)), "tcp"),
          let name = ent.pointee.s_name else { return String(port) }
    return String(cString: name)
}

/// Reverse-DNS name for a numeric IP, falling back to the numeric form on
/// failure — conky's `print_host(..., fqdn=1)` (`libtcp-portmon.cc:270-290`).
func hostName(ip: String, family: Int32) -> String {
    var hints = addrinfo()
    hints.ai_family = family
    hints.ai_flags = AI_NUMERICHOST
    var res: UnsafeMutablePointer<addrinfo>?
    guard getaddrinfo(ip, nil, &hints, &res) == 0, let info = res else { return ip }
    defer { freeaddrinfo(info) }
    var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
    guard getnameinfo(info.pointee.ai_addr, info.pointee.ai_addrlen,
                      &host, socklen_t(NI_MAXHOST), nil, 0, 0) == 0 else { return ip }
    return String(cString: host)
}

/// `${fs_used}` / `${fs_free}` / `${fs_size}` / `${fs_used_perc}` / `${fs_free_perc}` —
/// filesystem stats for the mountpoint given as argument (default `/`).
/// Formulas from fs.cc `update_fs_stat()` (fs.cc:149–158, macOS `statfs` branch).
struct DiskObject: LaheyObject {
    enum Field { case used, free, size, usedPerc, freePerc }
    static let name = "fs_used"
    let source: DiskSource
    let field: Field
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        let path = context.argument.map { $0.trimmingCharacters(in: .whitespaces) }.flatMap { $0.isEmpty ? nil : $0 } ?? "/"
        let stats = source.mounts[path] ?? DiskStats()
        switch field {
        case .used:     return .text(humanBytes(stats.usedBytes))
        case .free:     return .text(humanBytes(stats.availBytes))
        case .size:     return .text(humanBytes(stats.sizeBytes))
        case .usedPerc: return .text(String(Int((stats.usedFraction * 100).rounded())))
        case .freePerc: return .text(String(Int((stats.availFraction * 100).rounded())))
        }
    }
}

/// `${fs_bar (mountpoint)}` — filesystem used fraction as a progress bar (fs.cc:258,
/// `fs_barval` = (f_blocks − f_bfree) / f_blocks).
/// `${fs_bar_free (mountpoint)}` — FREE fraction (fs.cc:260, `fs_free_barval` =
/// f_bavail / f_blocks); the inverse view. `free` selects which formula.
struct DiskBarObject: LaheyObject {
    static let name = "fs_bar"
    let source: DiskSource
    var free: Bool = false
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        let path = context.argument.map { $0.trimmingCharacters(in: .whitespaces) }.flatMap { $0.isEmpty ? nil : $0 } ?? "/"
        let stats = source.mounts[path]
        let fraction = free ? (stats?.availFraction ?? 0) : (stats?.usedFraction ?? 0)
        return .bar(fraction: fraction)
    }
}

/// `${fs_type (mountpoint)}` — filesystem type string (e.g. "apfs", "hfs").
/// Uses `f_fstypename` from `statfs`; macOS branch of fs.cc:169–179.
struct DiskTypeObject: LaheyObject {
    static let name = "fs_type"
    let source: DiskSource
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        let path = context.argument.map { $0.trimmingCharacters(in: .whitespaces) }.flatMap { $0.isEmpty ? nil : $0 } ?? "/"
        return .text(source.mounts[path]?.fsType ?? "unknown")
    }
}

/// `${kernel}` — kernel release (uname.release). common.cc:612-615.
/// `${sysname}` — OS name, e.g. "Darwin". common.cc:639-642.
/// `${nodename}` — hostname. common.cc:622-625.
/// `${nodename_short}` — hostname truncated at first '.'. Reuses UnameSource.
/// `${machine}` — CPU architecture, e.g. "arm64". common.cc:617-620.
/// `${distribution}` — macOS version string "macOS X.Y.Z". Remapped from Linux's
/// /etc/os-release NAME (linux.cc:2826-2883); no darwin.mm implementation.
/// Uses sysctlbyname("kern.osproductversion"). parity-matrix §OS/distribution.
struct UnameObject: LaheyObject {
    enum Field { case kernel, sysname, nodename, nodenameShort, machine, distribution }
    static let name = "uname"
    let source: UnameSource
    let field: Field
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        switch field {
        case .kernel:
            return .text(source.release)
        case .sysname:
            return .text(source.sysname)
        case .nodename:
            return .text(source.nodename)
        case .nodenameShort:
            return .text(source.nodename.components(separatedBy: ".").first ?? source.nodename)
        case .machine:
            return .text(source.machine)
        case .distribution:
            return .text(source.distribution)
        }
    }
}

/// `${keyboard_layout}` — active keyboard layout name. core.cc:882 emits the XKB
/// group name (x11.cc:1434-1449); we emit the macOS input source's localized name
/// from Carbon TIS (parity-matrix §keyboard_layout), e.g. "U.S.".
struct KeyboardLayoutObject: LaheyObject {
    static let name = "keyboard_layout"
    let source: KeyboardSource
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        .text(source.layout)
    }
}

/// `${key_caps_lock}` — Caps Lock indicator. x11.cc:1416-1420 prints "On"/"Off"
/// from the X keyboard LED mask; we read the same state natively from
/// CoreGraphics' combined session modifier flags (parity-matrix §key_caps_lock).
struct KeyCapsLockObject: LaheyObject {
    static let name = "key_caps_lock"
    let source: CapsLockSource
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        .text(source.on ? "On" : "Off")
    }
}

/// `${key_num_lock}` — Num Lock indicator. x11.cc:1422-1425 prints "On"/"Off"
/// from `led_mask & 2`; we read the Num Lock LED element from the HID keyboard
/// tree (parity-matrix §key_num_lock). Apple keyboards lack the key, so "Off".
struct KeyNumLockObject: LaheyObject {
    static let name = "key_num_lock"
    let source: KeyboardLEDSource
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        .text(source.numLockOn ? "On" : "Off")
    }
}

/// `${key_scroll_lock}` — Scroll Lock indicator. x11.cc:1428-1431 prints "On"/"Off"
/// from `led_mask & 4`; we read the Scroll Lock LED element from the HID keyboard
/// tree (parity-matrix §key_scroll_lock). Apple keyboards lack the key, so "Off".
struct KeyScrollLockObject: LaheyObject {
    static let name = "key_scroll_lock"
    let source: KeyboardLEDSource
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        .text(source.scrollLockOn ? "On" : "Off")
    }
}

/// `${monitor}` — 0-based index of the display Lahey runs on. core.cc:1275
/// emits `XDefaultScreen(display)` (x11.cc:1065-1075); we report the index of the
/// window's screen within `NSScreen.screens` (parity-matrix §monitor).
struct MonitorObject: LaheyObject {
    static let name = "monitor"
    let source: DisplaySource
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        .text(String(source.index))
    }
}

/// `${monitor_number}` — number of connected displays. core.cc:1276 emits
/// `XScreenCount(display)` (x11.cc:1075-1084); we report `NSScreen.screens.count`
/// (parity-matrix §monitor_number).
struct MonitorNumberObject: LaheyObject {
    static let name = "monitor_number"
    let source: DisplaySource
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        .text(String(source.count))
    }
}

/// `${desktop}` — 1-based index of the current virtual desktop. core.cc:1277
/// emits `info.x11.desktop.current` (x11.cc:1086-1095, EWMH
/// `_NET_CURRENT_DESKTOP`); we report the current Mission Control Space's
/// 1-based index on the main display (parity-matrix §desktop, private CGS).
struct DesktopObject: LaheyObject {
    static let name = "desktop"
    let source: DesktopSpacesSource
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        .text(String(source.index))
    }
}

/// `${desktop_number}` — total number of virtual desktops. core.cc:1278 emits
/// `info.x11.desktop.number` (x11.cc:1096-1106, EWMH `_NET_NUMBER_OF_DESKTOPS`);
/// we report the Space count on the main display (parity-matrix §desktop_number).
struct DesktopNumberObject: LaheyObject {
    static let name = "desktop_number"
    let source: DesktopSpacesSource
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        .text(String(source.count))
    }
}

/// Lahey's own version string, the native analogue of conky's compile-time
/// `VERSION` macro (cmake/Conky.cmake). Pre-1.0 while the engine is being ported.
let LaheyVersion = "0.1.0"

/// `${conky_version}` — the running build's version. core.cc:841 emits the
/// compile-time `VERSION` macro as plain text; we emit Lahey's own version.
struct ConkyVersionObject: LaheyObject {
    static let name = "conky_version"
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        .text(LaheyVersion)
    }
}

/// `${conky_build_arch}` — the CPU architecture the build targets. core.cc:842
/// emits the compile-time `BUILD_ARCH` macro, defined by cmake as the output of
/// `uname -sm` (cmake/Conky.cmake:190-193), e.g. "Darwin arm64". We reproduce
/// that faithfully from UnameSource (sysname + " " + machine).
struct ConkyBuildArchObject: LaheyObject {
    static let name = "conky_build_arch"
    let source: UnameSource
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        .text("\(source.sysname) \(source.machine)")
    }
}

/// `${user_number}` — count of USER_PROCESS utmpx sessions. users.cc:49-58,226-230; core.cc:1560.
/// On macOS, GUI sessions may not write utmpx records; only terminal/SSH sessions are counted.
struct UserNumberObject: LaheyObject {
    static let name = "user_number"
    let source: UserSessionSource
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        .text(String(source.names.count))
    }
}

/// `${user_names}` — space-separated names of logged-in users. users.cc:38-48,202-206; core.cc:1550.
/// On macOS, only terminal/SSH sessions appear in utmpx records; GUI logins may be absent.
struct UserNamesObject: LaheyObject {
    static let name = "user_names"
    let source: UserSessionSource
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        .text(source.names.joined(separator: " "))
    }
}

/// `${user_terms}` — consoles (ttys) in use, space-separated. users.cc:59-69,208-212; core.cc:1558.
/// On macOS, only terminal/SSH sessions appear in utmpx records; GUI logins may be absent.
struct UserTermsObject: LaheyObject {
    static let name = "user_terms"
    let source: UserSessionSource
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        .text(source.sessions.map(\.line).joined(separator: " "))
    }
}

/// `${user_times}` — how long each user has been logged in, space-separated.
/// users.cc:70-87,214-218; core.cc:1552. Each duration is `now - ut_tv.tv_sec`
/// formatted via Conky's `format_seconds`.
struct UserTimesObject: LaheyObject {
    static let name = "user_times"
    let source: UserSessionSource
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        let now = Int(Date().timeIntervalSince1970)
        let parts = source.sessions.map { formatSeconds(now - $0.loginTime) }
        return .text(parts.joined(separator: " "))
    }
}

/// `${user_time <console>}` — how long the given console's user has been logged in.
/// users.cc:88-108,220-224; core.cc:1554 (`OBJ_ARG`, console name required).
/// Matches `ut_line` against the argument; empty string when no such console.
struct UserTimeObject: LaheyObject {
    static let name = "user_time"
    let source: UserSessionSource
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        guard let tty = context.argument?.trimmingCharacters(in: .whitespaces), !tty.isEmpty,
              let session = source.sessions.first(where: { $0.line == tty })
        else { return .text("") }
        let now = Int(Date().timeIntervalSince1970)
        return .text(formatSeconds(now - session.loginTime))
    }
}

/// `${battery (bat)}` — combined status + percent: "charging N%" / "discharging N%" /
/// "charged" / "not present". darwin.mm:1012–1015 is a stub; uses IOPowerSources public API.
struct BatteryObject: LaheyObject {
    static let name = "battery"
    let source: BatterySource
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        .text(source.status(for: context.argument).longString)
    }
}

/// `${battery_percent (bat)}` — integer percent 0–100.
/// darwin.mm:1017–1020 is a stub. kIOPSCurrentCapacityKey (parity-matrix §battery).
struct BatteryPercentObject: LaheyObject {
    static let name = "battery_percent"
    let source: BatterySource
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        .text(String(source.status(for: context.argument).percent))
    }
}

/// `${battery_short (bat)}` — single status letter: C/D/F/N/E.
/// darwin.mm:1113–1115 is a stub. Mapping per common.cc:818–821.
struct BatteryShortObject: LaheyObject {
    static let name = "battery_short"
    let source: BatterySource
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        .text(source.status(for: context.argument).shortCode)
    }
}

/// `${battery_status (bat)}` — canonical status word only: "charging" / "discharging" /
/// "charged" / "not present" / "empty". darwin shares the `battery` stub; the canonical
/// normalization is print_battery_status (common.cc:823–841).
struct BatteryStatusObject: LaheyObject {
    static let name = "battery_status"
    let source: BatterySource
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        .text(source.status(for: context.argument).canonicalStatus)
    }
}

/// `${battery_time (bat)}` — remaining charge time, formatted via Conky's `format_seconds`
/// (common.cc; linux.cc:2136–2140). "unknown" while calculating (IOPS returns −1; conky
/// emits "unknown" when it cannot estimate, linux.cc:2146–2178). Minutes come from
/// kIOPSTimeTo{Empty,FullCharge}Key (parity-matrix §battery_time).
struct BatteryTimeObject: LaheyObject {
    static let name = "battery_time"
    let source: BatterySource
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        let minutes = source.timeRemaining(for: context.argument)
        guard minutes >= 0 else { return .text("unknown") }
        return .text(formatSeconds(minutes * 60))
    }
}

/// `${battery_bar (bat)}` — battery percent as a progress bar (0…1).
/// darwin.mm:1026–1028 is a stub. Fraction from kIOPSCurrentCapacityKey.
struct BatteryBarObject: LaheyObject {
    static let name = "battery_bar"
    let source: BatterySource
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        .bar(fraction: source.status(for: context.argument).fraction)
    }
}

/// `${battery_power_draw (bat)}` — instantaneous power draw in watts, "%.1f".
/// darwin.mm:1022–1025 is a stub; the public IOPS API omits voltage, so BatterySource reads
/// the IOPMPowerSource registry's Amperage+Voltage (XRGBatteryMiner.m:74–108). Linux emits
/// power_now (µW) × 1e-6 as "%.1f" (linux.cc:2417); we match that format and scale.
struct BatteryPowerDrawObject: LaheyObject {
    static let name = "battery_power_draw"
    let source: BatterySource
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        .text(String(format: "%.1f", source.powerDraw(for: context.argument)))
    }
}

/// `${freq (n)}` — factory CPU frequency in MHz (darwin.mm:1050–1101, `get_freq`, format "%.0f").
/// Per-core arg is ignored on both Intel and Apple Silicon — darwin.mm:1079 notes the value is
/// always the same for every core on the non-IPGFREQ path.
struct FreqObject: LaheyObject {
    static let name = "freq"
    let source: CPUFreqSource
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        .text(String(format: "%.0f", source.mhz))
    }
}

/// `${freq_g (n)}` — factory CPU frequency in GHz (darwin.mm:1098: divisor×1000 → freq_Hz/1e9).
struct FreqGObject: LaheyObject {
    static let name = "freq_g"
    let source: CPUFreqSource
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        .text(String(format: "%.2f", source.ghz))
    }
}

/// `${processes}` — total user-level process count (darwin.mm:831-832).
struct ProcessesObject: LaheyObject {
    static let name = "processes"
    let source: ProcessSource
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        .text(String(source.total))
    }
}

/// `${running_processes}` — runnable process count (p_stat == SRUN; darwin.mm:872-892).
struct RunningProcessesObject: LaheyObject {
    static let name = "running_processes"
    let source: ProcessSource
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        .text(String(source.running))
    }
}

/// `${threads}` — total thread count across all processes.
/// Uses `processor_set_statistics(PROCESSOR_SET_LOAD_INFO)` → `thread_count`;
/// same Mach call as conky's `helper_update_threads_processes()` (darwin.mm:175-200).
struct ThreadsObject: LaheyObject {
    static let name = "threads"
    let source: ProcessSource
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        .text(String(source.threadCount))
    }
}

/// `${running_threads}` — threads in TH_STATE_RUNNING across runnable processes
/// (conky `update_running_threads`, darwin.mm:788-828).
struct RunningThreadsObject: LaheyObject {
    static let name = "running_threads"
    let source: ProcessSource
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        .text(String(source.runningThreads))
    }
}

// MARK: - Top process table

/// `${top type rank}` / `${top_mem type rank}` / `${top_time type rank}` /
/// `${top_io type rank}` — per-process stats sorted by CPU%, RSS, cumulative CPU
/// time, or interval disk-I/O respectively.
///
/// Argument: `"type rank"` e.g. `"name 1"` or `"cpu 3"`. Rank is 1-indexed, max 10.
/// Field types: name, pid, cpu, mem, mem_res, mem_vsize, time, uid, user,
/// io_read, io_write, io_perc.
/// Mirrors conky's `parse_top_args()` / `print_top_*` family (top.cc:575-638).
final class TopObject: LaheyObject {
    enum SortKey { case cpu, mem, time, io }
    static let name = "top"

    let source: TopSource
    let sortKey: SortKey

    init(source: TopSource, sortKey: SortKey) {
        self.source = source
        self.sortKey = sortKey
    }

    func evaluate(_ context: ObjectContext) -> ObjectValue {
        let arg = context.argument?.trimmingCharacters(in: .whitespaces) ?? ""
        let parts = arg.split(separator: " ", maxSplits: 1,
                              omittingEmptySubsequences: true).map(String.init)
        guard parts.count == 2, let rank = Int(parts[1]), (1...10).contains(rank) else {
            return .text("")
        }
        // Enable the per-process I/O collection once a top_io or io_* field is
        // referenced — conky likewise only gathers I/O when `top_io` is set
        // (top.cc:373-375). Takes effect from the next refresh (first tick = 0).
        if sortKey == .io || parts[0].hasPrefix("io_") { source.ioEnabled = true }
        let list: [TopEntry]
        switch sortKey {
        case .cpu:  list = source.byCPU
        case .mem:  list = source.byMem
        case .time: list = source.byTime
        case .io:   list = source.byIO
        }
        guard rank - 1 < list.count else { return .text("") }
        return formatTopField(parts[0], entry: list[rank - 1], source: source)
    }
}

/// Format a single top field for display, matching conky's print_top_* functions (top.cc:467-560).
func formatTopField(_ field: String, entry: TopEntry, source: TopSource) -> ObjectValue {
    switch field {
    case "name":
        // print_top_name: left-justified, top_name_width default=15 (top.cc:461)
        let truncated = String(entry.name.prefix(15))
        return .text(truncated.padding(toLength: 15, withPad: " ", startingAt: 0))
    case "pid":
        // PRINT_TOP_GENERATOR(pid, 8, "%7i", pid) — top.cc:557
        return .text(String(format: "%7i", entry.pid))
    case "cpu":
        // PRINT_TOP_GENERATOR(cpu, 7, "%6.2f", amount) — top.cc:554
        return .text(String(format: "%6.2f", entry.cpuPercent))
    case "mem":
        // print_top_mem: (rss / memmax_kB) / 10 where memmax_kB = totalRAMBytes/1024 (top.cc:488-501)
        let memMaxKB = Float(source.totalRAMBytes / 1024)
        let pct = memMaxKB > 0 ? Float(entry.rss) / memMaxKB / 10.0 : 0.0
        return .text(String(format: "%6.2f", pct))
    case "mem_res":
        // PRINT_TOP_HR_GENERATOR(mem_res, rss, 1) — top.cc:562
        return .text(humanBytes(entry.rss))
    case "mem_vsize":
        // PRINT_TOP_HR_GENERATOR(mem_vsize, vsize, 1) — top.cc:563
        return .text(humanBytes(entry.vsize))
    case "time":
        // print_top_time: format_time(total_cpu_time, 9) right-justified in 9 chars (top.cc:503-518)
        let timeStr = formatTopTime(entry.totalCentis)
        let padded = String(repeating: " ", count: max(0, 9 - timeStr.count)) + timeStr
        return .text(padded)
    case "uid":
        // PRINT_TOP_GENERATOR(uid, 6, "%5i", uid) — top.cc:558
        return .text(String(format: "%5i", entry.uid))
    case "user":
        // print_top_user: getpwuid lookup, max 8 chars (top.cc:520-535)
        if let pw = getpwuid(entry.uid) {
            return .text(String(String(cString: pw.pointee.pw_name).prefix(8)))
        }
        return .text(String(entry.uid))
    case "io_read":
        // PRINT_TOP_HR_GENERATOR(read_bytes, read_bytes, interval) — human_readable
        // of the per-interval delta ÷ update interval, i.e. a bytes/s rate (top.cc:560).
        return .text(humanBytes(entry.ioReadRate))
    case "io_write":
        // PRINT_TOP_HR_GENERATOR(write_bytes, write_bytes, interval) — top.cc:561
        return .text(humanBytes(entry.ioWriteRate))
    case "io_perc":
        // PRINT_TOP_GENERATOR(io_perc, 7, "%6.2f", io_perc) — top.cc:562
        return .text(String(format: "%6.2f", entry.ioPerc))
    default:
        return .text("")
    }
}

/// `${downspeedgraph (iface)}` / `${upspeedgraph (iface)}` — scrolling history graph of
/// download or upload speed (bytes/s) for the named interface. The argument is optional;
/// omitting it (empty string) maps to the aggregate/loopback entry. Maintains a separate
/// ring buffer per interface argument so each occurrence in a config gets independent state.
/// Raw bytes/s values are stored; the renderer normalises to the visible max.
/// Conky does the same: graph_data is just sampled speed, auto-scaled in the graphics layer.
final class NetworkGraphObject: LaheyObject {
    static let name = "networkgraph"   // internal; registered as downspeedgraph/upspeedgraph
    enum Field { case recv, trans }

    private let source: NetworkSource
    private let field: Field
    private let capacity: Int
    private var histories: [String: [Double]] = [:]

    init(capacity: Int = 60, source: NetworkSource, field: Field) {
        self.capacity = capacity
        self.source = source
        self.field = field
    }

    func evaluate(_ context: ObjectContext) -> ObjectValue {
        let iface = context.argument?.trimmingCharacters(in: .whitespaces) ?? ""
        let value: Double
        switch field {
        case .recv:  value = source.interfaces[iface]?.recvSpeed ?? 0
        case .trans: value = source.interfaces[iface]?.transSpeed ?? 0
        }
        var history = histories[iface] ?? []
        history.append(value)
        if history.count > capacity { history.removeFirst(history.count - capacity) }
        histories[iface] = history
        return .graph(history: history)
    }
}

/// `${diskio (device)}` / `${diskio_read (device)}` / `${diskio_write (device)}` —
/// disk I/O rate in auto-scaled IEC units/s. Device arg is BSD name ("disk0");
/// omit for aggregate across all devices. darwin.mm:1108–1110 is a stub;
/// implemented via IOKit IOBlockStorageDriver "Statistics" counters.
struct DiskIOObject: LaheyObject {
    enum Field { case total, read, write }
    static let name = "diskio"
    let source: DiskIOSource
    let field: Field
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        let key = context.argument?.trimmingCharacters(in: .whitespaces) ?? ""
        let stats = source.devices[key] ?? DiskIOStats()
        switch field {
        case .total: return .text(humanSpeed(stats.totalRate))
        case .read:  return .text(humanSpeed(stats.readRate))
        case .write: return .text(humanSpeed(stats.writeRate))
        }
    }
}

/// `${mixer}` / `${mixerl}` / `${mixerr}` — output volume as integer 0–100.
/// Conky: mixer.cc:94–121; OSS `/dev/mixer` ioctl remapped to CoreAudio.
/// Named device arg is ignored in v1 (always default output device).
/// Per-channel fallback: if device has no stereo control, left/right mirror master.
struct MixerObject: LaheyObject {
    enum Channel { case master, left, right }
    static let name = "mixer"
    let source: MixerSource
    let channel: Channel
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        let vol: Float
        switch channel {
        case .master: vol = source.masterVolume
        case .left:   vol = source.leftVolume
        case .right:  vol = source.rightVolume
        }
        return .text(String(Int(vol.rounded())))
    }
}

/// `${mixerbar}` / `${mixerlbar}` / `${mixerrbar}` — output volume as bar (0…1).
/// Conky: mixer.cc:141–151; fraction = volume/100.
struct MixerBarObject: LaheyObject {
    static let name = "mixerbar"
    let source: MixerSource
    let channel: MixerObject.Channel
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        let vol: Float
        switch channel {
        case .master: vol = source.masterVolume
        case .left:   vol = source.leftVolume
        case .right:  vol = source.rightVolume
        }
        return .bar(fraction: Double(vol) / 100)
    }
}

// MARK: - PID info objects

/// `${pid_exe pid}` — path to the executable that started the process.
/// macOS: proc_pidpath(pid) from libproc — Darwin equivalent of Linux /proc/<pid>/exe readlink.
/// proc.cc:285-292: reads /proc/<pid>/exe; PROC_PIDPATHINFO_MAXSIZE = 4*MAXPATHLEN = 4096.
struct PidExeObject: LaheyObject {
    static let name = "pid_exe"
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        guard let pidStr = context.argument?.trimmingCharacters(in: .whitespaces),
              let pidVal = Int32(pidStr), pidVal > 0 else { return .text("") }
        var buf = [CChar](repeating: 0, count: 4096)
        let ret = proc_pidpath(pidVal, &buf, UInt32(buf.count))
        guard ret > 0 else { return .text("") }
        return .text(String(cString: buf))
    }
}

/// `${pid_cmdline pid}` — full command line the process was invoked with.
/// macOS: sysctl([CTL_KERN, KERN_PROCARGS2, pid]). Format: int argc, exec_path\0,
/// padding\0*, argv[0]\0…argv[argc-1]\0. Join argv[0..n-1] with spaces to match
/// Linux /proc/<pid>/cmdline null-replaced output (proc.cc:171-193).
struct PidCmdlineObject: LaheyObject {
    static let name = "pid_cmdline"
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        guard let pidStr = context.argument?.trimmingCharacters(in: .whitespaces),
              let pidVal = Int32(pidStr), pidVal > 0,
              let cmd = pidCmdline(pidVal) else { return .text("") }
        return .text(cmd)
    }
}

/// `${cmdline_to_pid string}` — pid of the first process whose command line
/// contains `string` (variables.yaml:237). conky scans every numeric /proc entry
/// and substring-matches the null-flattened /proc/<pid>/cmdline, returning the
/// first hit (proc.cc:535-577). The arg is first normalised: runs of spaces are
/// collapsed to one and a trailing space is stripped (scan_cmdline_to_pid_arg,
/// proc.cc:511-533). macOS has no procfs, so we enumerate pids via
/// sysctl(KERN_PROC_ALL) and join each process's argv (KERN_PROCARGS2, via
/// pidCmdline) — the same space-joined string conky matches against. Processes
/// are visited in ascending pid order so "first" is deterministic (readdir order
/// is unspecified on Linux; lowest pid is the natural reading of "first").
struct CmdlineToPidObject: LaheyObject {
    static let name = "cmdline_to_pid"
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        // Normalise the needle exactly as scan_cmdline_to_pid_arg does.
        guard let needle = normalizeCmdlineArg(context.argument), !needle.isEmpty else {
            return .text("")
        }
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_ALL]
        var length = 0
        guard sysctl(&mib, u_int(mib.count), nil, &length, nil, 0) == 0, length > 0 else {
            return .text("")
        }
        let count = length / MemoryLayout<kinfo_proc>.stride
        var buf = [kinfo_proc](repeating: kinfo_proc(), count: count)
        var actual = length
        guard sysctl(&mib, u_int(mib.count), &buf, &actual, nil, 0) == 0 else { return .text("") }
        let n = actual / MemoryLayout<kinfo_proc>.stride
        let pids = (0..<n).map { buf[$0].kp_proc.p_pid }.filter { $0 > 0 }.sorted()
        for pid in pids {
            if let cmd = pidCmdline(pid), cmd.contains(needle) {
                return .text(String(pid))
            }
        }
        return .text("")
    }
}

/// Collapse runs of spaces to one and drop a single trailing space, mirroring
/// conky's scan_cmdline_to_pid_arg (proc.cc:518-523). Returns nil for nil/empty.
private func normalizeCmdlineArg(_ arg: String?) -> String? {
    guard let arg = arg, !arg.isEmpty else { return nil }
    var out = ""
    var prevSpace = false
    for ch in arg {
        if ch == " " {
            if prevSpace { continue }
            prevSpace = true
        } else {
            prevSpace = false
        }
        out.append(ch)
    }
    if out.hasSuffix(" ") { out.removeLast() }
    return out
}

/// `${pid_parent}` / `${pid_uid}` / `${pid_euid}` / `${pid_gid}` / `${pid_egid}` /
/// `${pid_fsuid}` / `${pid_fsgid}` /
/// `${pid_nice}` / `${pid_priority}` / `${pid_state}` / `${pid_state_short}` / `${pid_threads}` /
/// `${pid_time_usermode}` / `${pid_time_kernelmode}` / `${pid_time}` /
/// `${pid_vmsize}` / `${pid_vmrss}` — per-process info for the pid given as the arg.
///
/// conky's Linux path reads `/proc/<pid>/{status,stat}` (proc.cc:294–1008); macOS
/// has no procfs, so one `proc_pidinfo(PROC_PIDTASKALLINFO)` snapshot fills a
/// `proc_taskallinfo` (`pbsd`: proc_bsdinfo, `ptinfo`: proc_taskinfo) and every
/// field maps natively per docs/parity-matrix.md:1111-1122. darwin.mm uses the
/// same struct for its top data (darwin.mm:809, 1182-1183).
struct PidInfoObject: LaheyObject {
    enum Field {
        case parent, uid, euid, gid, egid, fsuid, fsgid, nice, priority
        case state, stateShort, threads
        case timeUser, timeKernel, timeTotal
        case vmsize, vmrss
    }
    static let name = "pid_parent"   // placeholder; registered per-field in Engine.swift
    let field: Field
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        guard let pidStr = context.argument?.trimmingCharacters(in: .whitespaces),
              let pid = Int32(pidStr), pid > 0,
              let info = pidTaskAllInfo(pid) else { return .text("") }
        let bsd = info.pbsd, task = info.ptinfo
        switch field {
        // proc_bsdinfo: real uid/gid are pbi_ruid/pbi_rgid; effective are pbi_uid/
        // pbi_gid (parity-matrix.md:1112-1116; proc_info.h:64-68).
        case .parent:     return .text(String(bsd.pbi_ppid))
        case .uid:        return .text(String(bsd.pbi_ruid))
        case .euid:       return .text(String(bsd.pbi_uid))
        case .gid:        return .text(String(bsd.pbi_rgid))
        case .egid:       return .text(String(bsd.pbi_gid))
        // Linux reads the 4th (fs) field of /proc/<pid>/status's Uid:/Gid: lines
        // (proc.cc xid_type::fsuid/fsgid). macOS has no separate fs uid/gid; on the
        // normal path Linux's fsuid/fsgid track the effective ids, so we remap to the
        // effective uid/gid (pbi_uid/pbi_gid — same source as pid_euid/pid_egid).
        case .fsuid:      return .text(String(bsd.pbi_uid))
        case .fsgid:      return .text(String(bsd.pbi_gid))
        case .nice:       return .text(String(bsd.pbi_nice))   // proc.cc:311 "%ld"
        // pid_priority: conky prints /proc/<pid>/stat field 18 (proc.cc:395-417,
        // parse at :114). For SCHED_OTHER procs the kernel reports that field as
        // nice+20 (NICE_TO_PRIO; range 0..39 ↔ nice -20..19, per `man 5 proc`,
        // which variables.yaml:1751 cites). pbi_nice is the same nice pid_nice
        // uses, so priority = 20 + nice. (parity-matrix.md:1122 suggests 20-nice,
        // but that inverts the sign vs. the man-page definition.)
        case .priority:   return .text(String(20 + Int(bsd.pbi_nice)))
        case .state:      return .text(pidStateLong(bsd.pbi_status))
        case .stateShort: return .text(pidStateShort(bsd.pbi_status))
        case .threads:    return .text(String(task.pti_threadnum))   // darwin.mm:809
        // pti_total_user/system are mach-time ticks; convert to seconds and print
        // "%.2f" to match conky's print_pid_time_* (proc.cc:658,683,707).
        case .timeUser:   return .text(formatPidCPUSeconds(task.pti_total_user))
        case .timeKernel: return .text(formatPidCPUSeconds(task.pti_total_system))
        case .timeTotal:  return .text(formatPidCPUSeconds(task.pti_total_user &+ task.pti_total_system))
        // Linux prints the "12345 kB" string from /proc/<pid>/status; this port
        // emits humanBytes of the byte-valued pti_* fields (proc_info.h:125-126).
        case .vmsize:     return .text(humanBytes(task.pti_virtual_size))
        case .vmrss:      return .text(humanBytes(task.pti_resident_size))
        }
    }
}

/// `${pid_read pid}` / `${pid_write pid}` — cumulative bytes the process has read
/// from / written to storage. conky's Linux path parses `/proc/<pid>/io`
/// `read_bytes:` / `write_bytes:` (proc.cc:967-1015). macOS exposes the same
/// cumulative disk-I/O counters through `proc_pid_rusage(RUSAGE_INFO_V4)` —
/// `ri_diskio_bytesread` / `ri_diskio_byteswritten` (parity-matrix.md:1160-1161;
/// the fields exist from rusage_info_v2 onward). Like pid_vmsize/pid_vmrss this
/// port emits humanBytes rather than conky's raw "read_bytes: N" line.
struct PidIOObject: LaheyObject {
    enum Field { case read, write }
    static let name = "pid_read"   // placeholder; registered per-field in Engine.swift
    let field: Field
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        guard let pidStr = context.argument?.trimmingCharacters(in: .whitespaces),
              let pid = Int32(pidStr), pid > 0,
              let io = pidDiskIO(pid) else { return .text("") }
        switch field {
        case .read:  return .text(humanBytes(io.read))
        case .write: return .text(humanBytes(io.write))
        }
    }
}

/// `${pid_footprint pid}` / `${pid_footprint_peak pid}` / `${pid_wired pid}` —
/// macOS-NATIVE per-process memory accessors (Lahey extensions, **not** Conky names).
///
/// Conky's Linux `pid_vm*` family reads `/proc/<pid>/status` segment/peak/locked
/// fields that macOS `proc_pidinfo` does not expose; `pid_vmdata/vmexe/vmlib/vmstk/
/// vmpte` and `pid_chroot` have no faithful source without `task_for_pid` privilege,
/// so those Conky names stay deferred. These instead surface what macOS DOES track,
/// via `proc_pid_rusage(RUSAGE_INFO_V4)` — the same call (and accessibility) as
/// `pid_read`/`pid_write`:
///   - footprint: `ri_phys_footprint` — current phys footprint (the value Activity
///     Monitor's "Memory" column shows; the canonical macOS per-process memory metric).
///   - peak:      `ri_lifetime_max_phys_footprint` — lifetime peak footprint (the
///     honest analog for the SPIRIT of `pid_vmhwm`/`pid_vmpeak`; a phys-footprint
///     high-water mark, NOT a Linux RSS/VSZ peak).
///   - wired:     `ri_wired_size` — wired (unpageable) memory (analog for `pid_vmlck`).
/// Empty for a gone / inaccessible pid, matching the other `pid_*` objects.
struct PidFootprintObject: LaheyObject {
    enum Field { case footprint, peak, wired }
    static let name = "pid_footprint"   // placeholder; registered per-field in Engine.swift
    let field: Field
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        guard let pidStr = context.argument?.trimmingCharacters(in: .whitespaces),
              let pid = Int32(pidStr), pid > 0,
              let m = pidMemFootprint(pid) else { return .text("") }
        switch field {
        case .footprint: return .text(humanBytes(m.footprint))
        case .peak:      return .text(humanBytes(m.peak))
        case .wired:     return .text(humanBytes(m.wired))
        }
    }
}

/// `${pid_suid pid}` / `${pid_sgid pid}` — the saved set-user-id / set-group-id of
/// the process. conky's Linux path reads the 3rd field of `/proc/<pid>/status`'s
/// `Uid:` / `Gid:` line (real, effective, **saved**, fs — proc.cc:719-805,
/// xid_type::suid/sgid). proc_pidinfo's proc_bsdinfo carries only real/effective
/// ids, so the saved-set ids come from `sysctl(KERN_PROC_PID)` →
/// `kinfo_proc.kp_eproc.e_pcred.p_svuid` / `p_svgid` (sys/sysctl.h:455-461).
struct PidSavedIDObject: LaheyObject {
    enum Field { case suid, sgid }
    static let name = "pid_suid"   // placeholder; registered per-field in Engine.swift
    let field: Field
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        guard let pidStr = context.argument?.trimmingCharacters(in: .whitespaces),
              let pid = Int32(pidStr), pid > 0,
              let cred = pidSavedIDs(pid) else { return .text("") }
        switch field {
        case .suid: return .text(String(cred.svuid))
        case .sgid: return .text(String(cred.svgid))
        }
    }
}

/// `${pid_environ pid varname}` — value of a named environment variable of the
/// process. conky reads `/proc/<pid>/environ` and matches `VARNAME=` after
/// uppercasing the queried name, printing the text after the '=' (proc.cc:212-256).
/// We uppercase the queried name the same way and search the KERN_PROCARGS2 env
/// block, so the match set is identical to conky's (uppercase env keys only).
struct PidEnvironObject: LaheyObject {
    static let name = "pid_environ"
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        let parts = (context.argument ?? "").split { $0 == " " || $0 == "\t" }
        guard parts.count >= 2, let pid = Int32(parts[0]), pid > 0 else { return .text("") }
        let name = parts[1].uppercased()   // proc.cc:241 toupper(var_name)
        guard !name.isEmpty, let env = pidEnviron(pid) else { return .text("") }
        let prefix = name + "="
        for entry in env where entry.hasPrefix(prefix) {
            return .text(String(entry.dropFirst(prefix.count)))
        }
        return .text("")
    }
}

/// `${pid_environ_list pid}` — names of the environment variables the process can
/// see, joined by ';' with no trailing separator (proc.cc:258-282: copies the text
/// before each '='). Order follows the env block.
struct PidEnvironListObject: LaheyObject {
    static let name = "pid_environ_list"
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        guard let pidStr = context.argument?.trimmingCharacters(in: .whitespaces),
              let pid = Int32(pidStr), pid > 0,
              let env = pidEnviron(pid) else { return .text("") }
        let names = env.map { entry -> String in
            if let eq = entry.firstIndex(of: "=") { return String(entry[..<eq]) }
            return entry   // proc.cc:275 %[^=] copies the whole token when no '='
        }
        return .text(names.joined(separator: ";"))
    }
}

/// `${pid_cwd pid}` — current working directory of the process. conky's Linux path
/// readlink()s `/proc/<pid>/cwd` and prints the target (proc.cc:195-210). macOS has
/// no procfs symlink; `proc_pidinfo(PROC_PIDVNODEPATHINFO)` fills a
/// `proc_vnodepathinfo` whose `pvi_cdir.vip_path` is the cwd as a C-string up to
/// MAXPATHLEN (parity-matrix.md:1138).
struct PidCwdObject: LaheyObject {
    static let name = "pid_cwd"
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        guard let pidStr = context.argument?.trimmingCharacters(in: .whitespaces),
              let pid = Int32(pidStr), pid > 0,
              let cwd = pidCwd(pid) else { return .text("") }
        return .text(cwd)
    }
}

/// `${pid_thread_list pid}` — comma-separated thread IDs of the process. conky's
/// Linux path lists the `/proc/<pid>/task/` directory names (the kernel TIDs) and
/// joins them with ',' (proc.cc:606-640). macOS has no procfs; the native
/// equivalent `proc_pidinfo(PROC_PIDLISTTHREADS)` returns the 64-bit system thread
/// IDs — the same identifiers `ps -M`/Activity Monitor show (parity-matrix.md:1167).
struct PidThreadListObject: LaheyObject {
    static let name = "pid_thread_list"
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        guard let pidStr = context.argument?.trimmingCharacters(in: .whitespaces),
              let pid = Int32(pidStr), pid > 0,
              let tids = pidThreadIDs(pid) else { return .text("") }
        return .text(tids.map(String.init).joined(separator: ","))
    }
}

/// `${pid_openfiles pid}` — '; '-joined list of files the process has open. conky's
/// Linux path readlink()s every entry in `/proc/<pid>/fd/`, de-duplicates, and joins
/// with '; ' (proc.cc:320-366). macOS has no procfs; the native equivalent lists the
/// process's descriptors with `proc_pidinfo(PROC_PIDLISTFDS)` and resolves each VNODE
/// fd's path with `proc_pidfdinfo(PROC_PIDFDVNODEPATHINFO)`. Non-file descriptors
/// (sockets/pipes/kqueues) carry no path and are skipped — the same set Linux's
/// readlink yields a filesystem path for (parity-matrix.md:1183).
struct PidOpenFilesObject: LaheyObject {
    static let name = "pid_openfiles"
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        guard let pidStr = context.argument?.trimmingCharacters(in: .whitespaces),
              let pid = Int32(pidStr), pid > 0,
              let files = pidOpenFiles(pid) else { return .text("") }
        return .text(files.joined(separator: "; "))
    }
}

/// `${pid_stdin pid}` — path to which the process's standard input (fd 0) is bound.
/// conky's Linux path readlink()s `/proc/<pid>/fd/0` (proc.cc:489-498). macOS
/// resolves the fd's vnode path with `proc_pidfdinfo(PROC_PIDFDVNODEPATHINFO)`;
/// pipes/sockets carry no path and yield empty (parity-matrix.md:1180).
struct PidStdinObject: LaheyObject {
    static let name = "pid_stdin"
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        guard let pidStr = context.argument?.trimmingCharacters(in: .whitespaces),
              let pid = Int32(pidStr), pid > 0,
              let path = pidFDPath(pid, 0) else { return .text("") }
        return .text(path)
    }
}

/// `${pid_stdout pid}` — path to which standard output (fd 1) is bound. conky's
/// Linux path readlink()s `/proc/<pid>/fd/1` (proc.cc:500-509); macOS reads the
/// fd-1 vnode path, empty for non-vnode fds (parity-matrix.md:1181).
struct PidStdoutObject: LaheyObject {
    static let name = "pid_stdout"
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        guard let pidStr = context.argument?.trimmingCharacters(in: .whitespaces),
              let pid = Int32(pidStr), pid > 0,
              let path = pidFDPath(pid, 1) else { return .text("") }
        return .text(path)
    }
}

/// `${pid_stderr pid}` — path to which standard error (fd 2) is bound. conky's
/// Linux path readlink()s `/proc/<pid>/fd/2` (proc.cc:478-487); macOS reads the
/// fd-2 vnode path, empty for non-vnode fds (parity-matrix.md:1182).
struct PidStderrObject: LaheyObject {
    static let name = "pid_stderr"
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        guard let pidStr = context.argument?.trimmingCharacters(in: .whitespaces),
              let pid = Int32(pidStr), pid > 0,
              let path = pidFDPath(pid, 2) else { return .text("") }
        return .text(path)
    }
}

/// The space-joined command line (argv[0..argc-1]) of `pid` from
/// `sysctl(KERN_PROCARGS2)`, or nil if inaccessible. Buffer layout: argc,
/// exec_path\0, null padding, then argc single-null-terminated argv strings.
/// Joining with spaces matches Linux's null-flattened /proc/<pid>/cmdline
/// (proc.cc:171-193). argv skipping mirrors pidEnviron below.
private func pidCmdline(_ pid: Int32) -> String? {
    var mib: [Int32] = [CTL_KERN, KERN_PROCARGS2, pid]
    var size = 0
    guard sysctl(&mib, 3, nil, &size, nil, 0) == 0, size > 4 else { return nil }
    var raw = [UInt8](repeating: 0, count: size)
    guard sysctl(&mib, 3, &raw, &size, nil, 0) == 0 else { return nil }
    let argc = Int(raw[0]) | (Int(raw[1]) << 8) | (Int(raw[2]) << 16) | (Int(raw[3]) << 24)
    guard argc > 0 else { return nil }
    var i = 4
    while i < size && raw[i] != 0 { i += 1 }   // skip exec_path
    while i < size && raw[i] == 0 { i += 1 }    // skip null padding
    var args: [String] = []
    for _ in 0..<argc {
        guard i < size else { break }
        let start = i
        while i < size && raw[i] != 0 { i += 1 }
        if let s = String(bytes: raw[start..<i], encoding: .utf8) { args.append(s) }
        i += 1
    }
    return args.joined(separator: " ")
}

/// Environment strings ("KEY=VALUE") of `pid` from `sysctl(KERN_PROCARGS2)`, or
/// nil if inaccessible. The buffer holds: argc, exec_path\0, null padding,
/// argv[0..argc-1]\0, then the environment array (each KEY=VALUE\0) terminated by
/// an empty string — the envp NULL terminator — after which the kernel appends the
/// `apple[]` strings (executable_path=…, dyld_file=…, th_port=…). Stopping at that
/// empty string keeps the apple[] strings out, yielding the same set Linux's
/// /proc/<pid>/environ exposes. argv skipping mirrors PidCmdlineObject above.
private func pidEnviron(_ pid: Int32) -> [String]? {
    var mib: [Int32] = [CTL_KERN, KERN_PROCARGS2, pid]
    var size = 0
    guard sysctl(&mib, 3, nil, &size, nil, 0) == 0, size > 4 else { return nil }
    var raw = [UInt8](repeating: 0, count: size)
    guard sysctl(&mib, 3, &raw, &size, nil, 0) == 0 else { return nil }
    let argc = Int(raw[0]) | (Int(raw[1]) << 8) | (Int(raw[2]) << 16) | (Int(raw[3]) << 24)
    guard argc >= 0 else { return nil }
    var i = 4
    // Skip exec_path and its trailing null padding.
    while i < size && raw[i] != 0 { i += 1 }
    while i < size && raw[i] == 0 { i += 1 }
    // Skip the argc argv strings (each single-null-terminated).
    for _ in 0..<argc {
        while i < size && raw[i] != 0 { i += 1 }
        i += 1
    }
    // Remaining strings are the environment, terminated by an empty string.
    var env: [String] = []
    while i < size {
        let start = i
        while i < size && raw[i] != 0 { i += 1 }
        if i == start { break }   // empty string → end of envp; apple[] follows
        if let s = String(bytes: raw[start..<i], encoding: .utf8) { env.append(s) }
        i += 1
    }
    return env
}

/// Cumulative storage read/write byte counters for `pid` via
/// `proc_pid_rusage(RUSAGE_INFO_V4)`, or nil if the process is gone / inaccessible.
private func pidDiskIO(_ pid: Int32) -> (read: UInt64, write: UInt64)? {
    var ri = rusage_info_v4()
    let rc = withUnsafeMutablePointer(to: &ri) { p -> Int32 in
        UnsafeMutableRawPointer(p).withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
            proc_pid_rusage(pid, RUSAGE_INFO_V4, $0)
        }
    }
    guard rc == 0 else { return nil }
    return (ri.ri_diskio_bytesread, ri.ri_diskio_byteswritten)
}

/// macOS-native per-process memory from `proc_pid_rusage(RUSAGE_INFO_V4)`: current
/// phys footprint, lifetime-peak phys footprint, and wired size — or nil if the
/// process is gone / inaccessible. Same call and accessibility as `pidDiskIO`.
private func pidMemFootprint(_ pid: Int32) -> (footprint: UInt64, peak: UInt64, wired: UInt64)? {
    var ri = rusage_info_v4()
    let rc = withUnsafeMutablePointer(to: &ri) { p -> Int32 in
        UnsafeMutableRawPointer(p).withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
            proc_pid_rusage(pid, RUSAGE_INFO_V4, $0)
        }
    }
    guard rc == 0 else { return nil }
    return (ri.ri_phys_footprint, ri.ri_lifetime_max_phys_footprint, ri.ri_wired_size)
}

/// Current working directory of `pid` via `proc_pidinfo(PROC_PIDVNODEPATHINFO)` —
/// `pvi_cdir.vip_path` — or nil if the process is gone / inaccessible. The vnode
/// path is a fixed MAXPATHLEN C-string tuple; read it as a NUL-terminated string.
private func pidCwd(_ pid: Int32) -> String? {
    var vpi = proc_vnodepathinfo()
    let sz = Int32(MemoryLayout<proc_vnodepathinfo>.size)
    guard proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &vpi, sz) == sz else { return nil }
    let path = withUnsafeBytes(of: &vpi.pvi_cdir.vip_path) { raw -> String in
        String(cString: raw.baseAddress!.assumingMemoryBound(to: CChar.self))
    }
    return path.isEmpty ? nil : path
}

/// System thread IDs of `pid` via `proc_pidinfo(PROC_PIDLISTTHREADS)` — an array of
/// `uint64_t` IDs — or nil if the process is gone / inaccessible (parity-matrix.md:1167).
/// Unlike PROC_PIDLISTFDS, this flavor's NULL-buffer sizing call returns 0, so we
/// fill a fixed buffer and grow if it comes back full (possible truncation). 8192
/// threads is far beyond any real process and bounds the loop.
private func pidThreadIDs(_ pid: Int32) -> [UInt64]? {
    var capacity = 64
    while capacity <= 8192 {
        var tids = [UInt64](repeating: 0, count: capacity)
        let got = tids.withUnsafeMutableBytes {
            proc_pidinfo(pid, PROC_PIDLISTTHREADS, 0, $0.baseAddress, Int32($0.count))
        }
        let n = Int(got) / MemoryLayout<UInt64>.stride
        guard n > 0 else { return nil }
        if n < capacity { return Array(tids.prefix(n)) }   // buffer not full → complete
        capacity *= 2
    }
    return nil
}

/// Open filesystem paths of `pid` via `proc_pidinfo(PROC_PIDLISTFDS)` then
/// `proc_pidfdinfo(PROC_PIDFDVNODEPATHINFO)` for each VNODE fd — or nil if the
/// process is gone / inaccessible. Only `PROX_FDTYPE_VNODE` descriptors carry a
/// path; sockets/pipes/kqueues are skipped. Duplicate paths are collapsed, matching
/// conky's `inlist` de-dup (proc.cc:342; parity-matrix.md:1183).
private func pidOpenFiles(_ pid: Int32) -> [String]? {
    let needed = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, nil, 0)
    let count = Int(needed) / MemoryLayout<proc_fdinfo>.stride
    guard count > 0 else { return nil }
    var fds = [proc_fdinfo](repeating: proc_fdinfo(), count: count)
    let got = fds.withUnsafeMutableBytes {
        proc_pidinfo(pid, PROC_PIDLISTFDS, 0, $0.baseAddress, Int32($0.count))
    }
    let n = Int(got) / MemoryLayout<proc_fdinfo>.stride
    guard n > 0 else { return nil }
    var paths: [String] = []
    var seen = Set<String>()
    for fd in fds.prefix(n) where fd.proc_fdtype == UInt32(PROX_FDTYPE_VNODE) {
        var vip = vnode_fdinfowithpath()
        let sz = Int32(MemoryLayout<vnode_fdinfowithpath>.size)
        guard proc_pidfdinfo(pid, fd.proc_fd, PROC_PIDFDVNODEPATHINFO, &vip, sz) == sz else { continue }
        let path = withUnsafeBytes(of: &vip.pvip.vip_path) {
            String(cString: $0.baseAddress!.assumingMemoryBound(to: CChar.self))
        }
        if !path.isEmpty, seen.insert(path).inserted { paths.append(path) }
    }
    return paths
}

/// Filesystem path bound to a single descriptor `fd` of `pid` via
/// `proc_pidfdinfo(PROC_PIDFDVNODEPATHINFO)` — `pvip.vip_path` — or nil if the
/// process is gone, the fd is closed, or the fd is not a vnode. conky's Linux path
/// readlink()s `/proc/<pid>/fd/<fd>` (proc.cc:478-509). Linux resolves pipe/socket
/// fds to pseudo-paths (`pipe:[ino]`); macOS `proc_pidfdinfo` returns no path for
/// non-vnode descriptors, so those yield nil (parity-matrix.md:1180-1182,1255).
private func pidFDPath(_ pid: Int32, _ fd: Int32) -> String? {
    var vip = vnode_fdinfowithpath()
    let sz = Int32(MemoryLayout<vnode_fdinfowithpath>.size)
    guard proc_pidfdinfo(pid, fd, PROC_PIDFDVNODEPATHINFO, &vip, sz) == sz else { return nil }
    let path = withUnsafeBytes(of: &vip.pvip.vip_path) {
        String(cString: $0.baseAddress!.assumingMemoryBound(to: CChar.self))
    }
    return path.isEmpty ? nil : path
}

/// One `proc_taskallinfo` snapshot for `pid`, or nil if the process is gone /
/// inaccessible (proc_pidinfo returns < the requested size).
private func pidTaskAllInfo(_ pid: Int32) -> proc_taskallinfo? {
    var info = proc_taskallinfo()
    let sz = Int32(MemoryLayout<proc_taskallinfo>.size)
    guard proc_pidinfo(pid, PROC_PIDTASKALLINFO, 0, &info, sz) == sz else { return nil }
    return info
}

/// Saved set uid/gid for `pid` via `sysctl(CTL_KERN, KERN_PROC, KERN_PROC_PID)`.
/// proc_pidinfo's proc_bsdinfo exposes only real/effective ids; the saved-set ids
/// live in `kinfo_proc.kp_eproc.e_pcred` (p_svuid/p_svgid). nil if the process is
/// gone or the call fails (matches conky printing nothing on a missing process).
private func pidSavedIDs(_ pid: Int32) -> (svuid: uid_t, svgid: gid_t)? {
    var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
    var info = kinfo_proc()
    var size = MemoryLayout<kinfo_proc>.stride
    guard sysctl(&mib, u_int(mib.count), &info, &size, nil, 0) == 0,
          size >= MemoryLayout<kinfo_proc>.stride else { return nil }
    return (info.kp_eproc.e_pcred.p_svuid, info.kp_eproc.e_pcred.p_svgid)
}

/// Cached mach timebase for `pti_total_*` tick→ns conversion (lazy, thread-safe).
private let pidMachTimebase: mach_timebase_info_data_t = {
    var tb = mach_timebase_info_data_t()
    mach_timebase_info(&tb)
    return tb
}()

/// mach-time ticks → CPU seconds, formatted "%.2f". Mirrors conky's macOS path:
/// ns = ticks·numer/denom, centis = ns/1e7 (darwin_top_helpers.cc:62-79), then
/// "%.2f" of centis/100 — the same two-decimal shape as the Linux jiffy/100 print.
private func formatPidCPUSeconds(_ ticks: UInt64) -> String {
    let numer = UInt64(pidMachTimebase.numer == 0 ? 1 : pidMachTimebase.numer)
    let denom = UInt64(pidMachTimebase.denom == 0 ? 1 : pidMachTimebase.denom)
    let centis = ticks &* numer / denom / 10_000_000
    return String(format: "%.2f", Double(centis) / 100)
}

/// Long process-state name from proc_bsdinfo.pbi_status (parity-matrix.md:1119).
/// macOS exposes 5 states vs Linux's R/S/D/Z/T/W; unmapped values fold to "sleeping".
private func pidStateLong(_ status: UInt32) -> String {
    switch status {
    case 1:  return "idle"      // SIDL
    case 2:  return "running"   // SRUN
    case 3:  return "sleeping"  // SSLEEP
    case 4:  return "stopped"   // SSTOP
    case 5:  return "zombie"    // SZOMB
    default: return "sleeping"
    }
}

/// Single-char process state from pbi_status (parity-matrix.md:1120). macOS subset:
/// no "D"/"W" chars exist; unmapped values fold to "S".
private func pidStateShort(_ status: UInt32) -> String {
    switch status {
    case 1:  return "I"
    case 2:  return "R"
    case 3:  return "S"
    case 4:  return "T"
    case 5:  return "Z"
    default: return "S"
    }
}

// MARK: - Text-file utilities

/// `${cat path}` — emit entire file contents. arg = file path. misc.cc:73–74.
struct CatObject: LaheyObject {
    static let name = "cat"
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        guard let path = context.argument?.trimmingCharacters(in: .whitespaces), !path.isEmpty else {
            return .text("")
        }
        return .text((try? String(contentsOfFile: path, encoding: .utf8)) ?? "")
    }
}

/// `${to_bytes size_string}` — convert a human-readable size to a byte count string.
/// common.cc:1000–1023: `sscanf(buf, "%Lf%s", &bytes, unit)` then first-char unit check.
/// Multipliers: b=1, k=1024, m=1024², g=1024³, t=1024⁴ (case-insensitive).
/// If unparseable, returns the arg unchanged (matching conky's sscanf-fail path).
struct ToBytesObject: LaheyObject {
    static let name = "to_bytes"
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        .text(parseSizeToBytes(context.argument?.trimmingCharacters(in: .whitespaces) ?? ""))
    }
}

/// `${lines textfile}` — count newlines in file. arg = file path. tailhead.cc:193–212.
struct LinesObject: LaheyObject {
    static let name = "lines"
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        guard let path = context.argument?.trimmingCharacters(in: .whitespaces), !path.isEmpty else {
            return .text("0")
        }
        guard let content = try? String(contentsOfFile: path, encoding: .utf8) else {
            return .text("File Unreadable")
        }
        return .text(String(content.reduce(0) { $1 == "\n" ? $0 + 1 : $0 }))
    }
}

/// `${words textfile}` — count whitespace-separated tokens in file. tailhead.cc:214–241.
/// Matches C `isspace()` word-boundary logic: transition from non-space to space increments count.
struct WordsObject: LaheyObject {
    static let name = "words"
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        guard let path = context.argument?.trimmingCharacters(in: .whitespaces), !path.isEmpty else {
            return .text("0")
        }
        guard let content = try? String(contentsOfFile: path, encoding: .utf8) else {
            return .text("File Unreadable")
        }
        var count = 0
        var inWord = false
        for c in content {
            if c.isWhitespace {
                inWord = false
            } else if !inWord {
                count += 1
                inWord = true
            }
        }
        return .text(String(count))
    }
}

/// `${head logfile lines (nextcheck)}` / `${tail logfile lines (nextcheck)}` —
/// display first/last N lines (max 30) of a file.
/// Caches output for `nextcheck` ticks to avoid re-reading every update.
/// tailhead.cc:154–165; DEFAULT_MAX_HEADTAIL_LINES=30, DEFAULT_MAX_HEADTAIL_USES=2 (tailhead.cc:42–43).
final class HeadTailObject: LaheyObject {
    static let name = "headtail"    // internal; registered as "head" / "tail"
    enum Mode { case head, tail }

    private let mode: Mode
    private struct CacheEntry { var output: String; var useCount: Int; var maxUses: Int }
    private var cache: [String: CacheEntry] = [:]

    init(mode: Mode) { self.mode = mode }

    func evaluate(_ context: ObjectContext) -> ObjectValue {
        let arg = context.argument ?? ""
        let (path, lines, nextcheck) = parseHeadTailArg(arg)
        guard lines > 0, !path.isEmpty else { return .text("") }

        if var entry = cache[arg] {
            // tailhead.cc:122–125: serve from cache while use count is below max_uses-1
            if entry.useCount < entry.maxUses - 1 {
                entry.useCount += 1
                cache[arg] = entry
                return .text(entry.output)
            }
            cache.removeValue(forKey: arg)      // expired — fall through to re-read
        }

        let output = readFile(path: path, lines: lines)
        cache[arg] = CacheEntry(output: output, useCount: 0, maxUses: nextcheck)
        return .text(output)
    }

    private func readFile(path: String, lines: Int) -> String {
        guard let raw = try? String(contentsOfFile: path, encoding: .utf8) else { return "" }
        // Strip trailing newline to match tailstring()'s normalisation (tailhead.cc:63–65).
        let content = raw.hasSuffix("\n") ? String(raw.dropLast()) : raw
        let allLines = content.components(separatedBy: "\n")
        switch mode {
        case .head: return allLines.prefix(lines).joined(separator: "\n")
        case .tail: return allLines.suffix(lines).joined(separator: "\n")
        }
    }
}

// MARK: - sysctl

/// `${sysctlbyname name}` — print the value of the named sysctl entry.
///
/// Conky gates this object behind `#ifdef __FreeBSD__` (core.cc:886–890), so its
/// macOS port never exposes it — but `sysctlbyname(3)` is the same POSIX/BSD
/// syscall on Darwin (darwin.mm itself calls it at darwin.mm:123). Exposing the
/// object here is a faithful capability gain; parity-matrix §sysctlbyname.
///
/// Behaviour mirrors `print_sysctlbyname` (freebsd.cc:757–781) byte-for-byte:
/// attempt a numeric read into a 3×u_int buffer first; if that fails, fall back
/// to a 256-byte string read; emit the string if non-empty, else the first
/// 32-bit word as a decimal. Note the upstream quirk this preserves — a string
/// value ≤ 12 bytes (e.g. `kern.ostype`) satisfies the numeric read and is
/// printed as its little-endian integer interpretation, not as text.
struct SysctlByNameObject: LaheyObject {
    static let name = "sysctlbyname"
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        guard let name = context.argument?.trimmingCharacters(in: .whitespaces), !name.isEmpty else {
            return .text("sysctlbyname takes an argument")   // freebsd.cc:763–766
        }
        // Numeric read first: u_int val[3], len = sizeof(val) (freebsd.cc:759,762,768).
        var val = [UInt32](repeating: 0, count: 3)
        var len = MemoryLayout<UInt32>.size * 3
        if sysctlbyname(name, &val, &len, nil, 0) != 0 {
            // String fallback: char buf[256] (freebsd.cc:760,763,769).
            var buf = [CChar](repeating: 0, count: 256)
            var len2 = buf.count
            if sysctlbyname(name, &buf, &len2, nil, 0) != 0 {
                return .text("")                              // both reads failed (freebsd.cc:770–771)
            }
            let s = String(cString: buf)
            return .text(s.isEmpty ? String(val[0]) : s)      // freebsd.cc:775–779
        }
        // Numeric read succeeded → buf stays empty upstream, so emit val[0] (freebsd.cc:778).
        return .text(String(val[0]))
    }
}

// MARK: - Network socket objects (read_tcp / read_udp / tcp_ping)

/// Parse the argument shared by `${read_tcp}` and `${read_udp}`. Mirrors
/// `parse_read_tcpip_arg` (read_tcpip.cc:52–66): the first token is the host and
/// a second token is the port; with only ONE token, that token IS the port and
/// the host defaults to "localhost". The port must be in 1–65535 (read_tcpip.cc:67).
/// Returns nil when no valid port can be derived (the upstream COMMAND_ARG_ERR case).
func parseReadTCPIPArg(_ arg: String?) -> (host: String, port: UInt16)? {
    let tokens = (arg ?? "").split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init)
    var host = "localhost"
    var port = 0
    if tokens.count >= 2 {
        host = tokens[0]
        port = Int(tokens[1]) ?? 0
    } else if tokens.count == 1 {
        // One token: conky's sscanf leaves port==0, then strtol(host) becomes the
        // port and host is reset to "localhost" (read_tcpip.cc:63–66).
        port = Int(tokens[0]) ?? 0
    }
    guard (1...65535).contains(port) else { return nil }
    return (host, UInt16(port))
}

/// Parse the `${tcp_ping host [port]}` argument. Mirrors `parse_tcp_ping_arg`'s
/// `sscanf(arg, "%s %u16")` (read_tcpip.cc:87–96): the first token is always the
/// host; an optional second token is the port, defaulting to 80 (DEFAULT_TCP_PING_PORT).
func parseTCPPingArg(_ arg: String?) -> (host: String, port: UInt16) {
    let tokens = (arg ?? "").split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init)
    let host = tokens.first ?? "localhost"
    var port: UInt16 = 80
    if tokens.count >= 2, let p = UInt16(tokens[1]) { port = p }
    return (host, port)
}

/// Connect to `host:port` (resolving via `getaddrinfo`, AF_UNSPEC) and read one
/// chunk of whatever the peer sends, with a 1-second readiness wait. Faithful port
/// of `print_read_tcpip` (read_tcpip.cc:158–218): try each resolved address in turn
/// (skip on `socket()` failure, bail on the first `connect()` failure); for UDP,
/// announce ourselves with a zero-length datagram (read_tcpip.cc:198–204); then
/// wait for the socket to become readable and `recv` once. We use `poll()` as the
/// native equivalent of conky's `select()` — identical readiness-wait semantics
/// without Darwin's awkward `fd_set` macros. Returns "" on any failure (the empty
/// buffer conky would print).
func socketReadTCPIP(host: String, port: UInt16, isUDP: Bool) -> String {
    var hints = addrinfo()
    hints.ai_family = AF_UNSPEC
    hints.ai_socktype = isUDP ? SOCK_DGRAM : SOCK_STREAM
    hints.ai_protocol = isUDP ? IPPROTO_UDP : IPPROTO_TCP
    var airesult: UnsafeMutablePointer<addrinfo>? = nil
    guard getaddrinfo(host, String(port), &hints, &airesult) == 0 else { return "" }
    defer { freeaddrinfo(airesult) }

    var sock: Int32 = -1
    var rp = airesult
    while let info = rp {
        sock = socket(info.pointee.ai_family, info.pointee.ai_socktype, info.pointee.ai_protocol)
        if sock == -1 { rp = info.pointee.ai_next; continue }
        if connect(sock, info.pointee.ai_addr, info.pointee.ai_addrlen) != -1 { break }
        close(sock)
        return ""   // first connect failure aborts, matching read_tcpip.cc:184–186
    }
    guard rp != nil, sock != -1 else { return "" }   // no address worked
    defer { close(sock) }

    if isUDP {
        // Zero-length datagram so the peer learns of us (read_tcpip.cc:198–204).
        _ = write(sock, nil, 0)
    }

    var pfd = pollfd(fd: sock, events: Int16(POLLIN), revents: 0)
    guard poll(&pfd, 1, 1000) > 0 else { return "" }   // 1s timeout (read_tcpip.cc:207)

    var buf = [UInt8](repeating: 0, count: 8192)
    let received = recv(sock, &buf, buf.count, 0)
    guard received > 0 else { return "" }
    return String(decoding: buf[0..<received], as: UTF8.self)
}

/// `${read_tcp (host) port}` — connect over TCP and print whatever the peer sends.
/// read_tcpip.cc:220–222. Default host is "localhost".
struct ReadTCPObject: LaheyObject {
    static let name = "read_tcp"
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        guard let (host, port) = parseReadTCPIPArg(context.argument) else { return .text("") }
        return .text(socketReadTCPIP(host: host, port: port, isUDP: false))
    }
}

/// `${read_udp (host) port}` — same as read_tcp but over UDP, sending a zero-length
/// datagram first so the peer can reply. read_tcpip.cc:224–226.
struct ReadUDPObject: LaheyObject {
    static let name = "read_udp"
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        guard let (host, port) = parseReadTCPIPArg(context.argument) else { return .text("") }
        return .text(socketReadTCPIP(host: host, port: port, isUDP: true))
    }
}

/// `${tcp_ping host (port)}` — milliseconds to complete a TCP connect to host:port
/// (default port 80), or "down" if the connection fails. Faithful port of
/// `print_tcp_ping` (read_tcpip.cc:113–156): a non-blocking `connect()` that returns
/// EINPROGRESS, timed across the readiness wait with `gettimeofday`, then validated
/// with `getsockopt(SO_ERROR)`; the result is `usecdiff / 1000` (read_tcpip.cc:141).
/// conky resolves the host once at parse time via `gethostbyname`; we resolve live
/// via `getaddrinfo` (SOCK_STREAM) and fall back to "localhost" if the host won't
/// resolve, matching conky's fallback (read_tcpip.cc:97–104). The readiness wait uses
/// `poll()` (POLLOUT) as the native equivalent of conky's `select()` writefds.
struct TCPPingObject: LaheyObject {
    static let name = "tcp_ping"
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        let (host, port) = parseTCPPingArg(context.argument)
        guard let usec = tcpPingMicroseconds(host: host, port: port)
                ?? tcpPingMicroseconds(host: "localhost", port: port) else {
            return .text("down")   // TCP_PING_FAILED (read_tcpip.cc:143–144)
        }
        return .text(String(usec / 1000))   // microseconds → milliseconds (read_tcpip.cc:141)
    }
}

/// Resolve `host:port`, perform conky's non-blocking-connect timing, and return the
/// elapsed microseconds, or nil if the host won't resolve or the connect fails
/// (the "down" case). Replicates the connect/time/getsockopt sequence of
/// `print_tcp_ping` (read_tcpip.cc:117–152) for the first resolved address.
private func tcpPingMicroseconds(host: String, port: UInt16) -> Int64? {
    var hints = addrinfo()
    hints.ai_family = AF_UNSPEC
    hints.ai_socktype = SOCK_STREAM
    hints.ai_protocol = IPPROTO_TCP
    var airesult: UnsafeMutablePointer<addrinfo>? = nil
    guard getaddrinfo(host, String(port), &hints, &airesult) == 0, let info = airesult else { return nil }
    defer { freeaddrinfo(airesult) }

    let sock = socket(info.pointee.ai_family, info.pointee.ai_socktype, info.pointee.ai_protocol)
    guard sock != -1 else { return nil }
    defer { close(sock) }
    _ = fcntl(sock, F_SETFL, O_NONBLOCK | fcntl(sock, F_GETFL))   // read_tcpip.cc:122

    var tv1 = timeval(), tv2 = timeval()
    let cr = connect(sock, info.pointee.ai_addr, info.pointee.ai_addrlen)
    if cr == 0 {
        // Connect completed immediately (can happen on localhost): zero elapsed.
        gettimeofday(&tv1, nil); tv2 = tv1
    } else if errno == EINPROGRESS {   // the expected "false fail" (read_tcpip.cc:131)
        gettimeofday(&tv1, nil)
        var pfd = pollfd(fd: sock, events: Int16(POLLOUT), revents: 0)
        let rc = poll(&pfd, 1, 10_000)   // TCP_PING_TIMEOUT = 10s (read_tcpip.cc:126–128)
        gettimeofday(&tv2, nil)
        guard rc > 0 else { return nil }
    } else {
        return nil   // connect couldn't even start (read_tcpip.cc:149–150)
    }

    var soerr: Int32 = 0
    var len = socklen_t(MemoryLayout<Int32>.size)
    guard getsockopt(sock, SOL_SOCKET, SO_ERROR, &soerr, &len) == 0, soerr == 0 else {
        return nil   // getsockopt failed or SO_ERROR set → "down" (read_tcpip.cc:139–144)
    }
    let usec = (Int64(tv2.tv_sec) - Int64(tv1.tv_sec)) * 1_000_000
        + Int64(tv2.tv_usec) - Int64(tv1.tv_usec)
    return max(0, usec)
}

// MARK: - Text-file parsing helpers

/// Parse `"path lines [nextcheck]"` for `${head}` / `${tail}`.
/// Space-separated; mirrors conky's `sscanf(arg, "%s %d %d")` (tailhead.cc:88).
/// MAX_HEADTAIL_LINES=30, DEFAULT_MAX_HEADTAIL_USES=2 (tailhead.cc:42–43).
func parseHeadTailArg(_ arg: String) -> (path: String, lines: Int, nextcheck: Int) {
    let parts = arg.split(separator: " ", maxSplits: 2, omittingEmptySubsequences: true).map(String.init)
    guard parts.count >= 2, let lines = Int(parts[1]) else { return ("", 0, 2) }
    let nextcheck = parts.count >= 3 ? max(1, Int(parts[2]) ?? 2) : 2
    return (parts[0], min(30, max(1, lines)), nextcheck)
}

/// Parse a human-readable size (e.g. "2.5GiB") into a byte count string.
/// common.cc:1006–1022. Multiplier chosen by first char of unit (b/k/m/g/t, case-insensitive).
/// Returns the original string if it cannot be parsed (matching conky's sscanf-fail path).
func parseSizeToBytes(_ s: String) -> String {
    guard !s.isEmpty else { return s }
    var idx = s.startIndex
    var numStr = ""
    var sawDecimal = false

    while idx < s.endIndex && s[idx].isWhitespace { idx = s.index(after: idx) }
    while idx < s.endIndex {
        let c = s[idx]
        if c.isNumber || (c == "." && !sawDecimal) {
            if c == "." { sawDecimal = true }
            numStr.append(c)
            idx = s.index(after: idx)
        } else { break }
    }
    guard let value = Double(numStr), !numStr.isEmpty else { return s }

    var unitStr = ""
    while idx < s.endIndex && !s[idx].isWhitespace {
        unitStr.append(s[idx])
        idx = s.index(after: idx)
    }
    guard !unitStr.isEmpty else { return s }

    let multiplier: Double
    switch unitStr.first!.lowercased() {
    case "b": multiplier = 1
    case "k": multiplier = 1024
    case "m": multiplier = 1024 * 1024
    case "g": multiplier = 1024 * 1024 * 1024
    case "t": multiplier = 1024 * 1024 * 1024 * 1024
    default:  return s
    }
    return String(format: "%.0f", value * multiplier)
}

// MARK: - Scroll

/// `${scroll [left|right|wait] width [step] [wait_arg] text}` — stateful scrolling
/// text window, exactly `width` characters wide each tick.
/// For left/right scroll the template is prefixed with `width` spaces so the text
/// slides in from the edge (scroll.cc:183–190). The text portion may contain
/// `${...}` objects; they are rendered via TextTemplate each tick if `registry`
/// is injected by the Engine after construction. State (start offset) is keyed by
/// argument string so multiple independent scroll instances in one template each
/// maintain their own position. scroll.cc:parse_scroll_arg, scroll.cc:print_scroll.
final class ScrollObject: LaheyObject {
    static let name = "scroll"

    /// Injected by Engine after registration; enables `${...}` sub-template in the
    /// text portion (same pattern as IfEmptyCondition in Conditions.swift).
    weak var registry: ObjectRegistry?

    private enum Direction { case left, right, wait }

    private struct State {
        let width: Int
        let step: Int
        let waitArg: Int
        let direction: Direction
        let rawTemplate: String   // with optional leading-space padding (scroll.cc:183–190)
        var start: Int            // current character index into rendered output
        var waitCountdown: Int    // ticks remaining in current end-pause (wait direction)
    }

    private var states: [String: State] = [:]

    func evaluate(_ context: ObjectContext) -> ObjectValue {
        guard let arg = context.argument else { return .text("") }

        if states[arg] == nil {
            guard let s = makeState(from: arg) else { return .text("") }
            states[arg] = s
        }
        guard var st = states[arg] else { return .text("") }
        defer { states[arg] = st }

        let rendered: String
        if let reg = registry {
            rendered = renderPlainText(TextTemplate(source: st.rawTemplate).evaluate(registry: reg))
        } else {
            rendered = st.rawTemplate
        }

        let chars = Array(rendered)
        let len = chars.count

        // Text fits in window — pad and return without updating position
        if len <= st.width {
            return .text(rendered + String(repeating: " ", count: st.width - len))
        }

        // Clamp start if rendered text changed length (scroll.cc:232–235)
        if st.start >= len { st.start = 0 }

        // Extract visible window (scroll.cc:241–264)
        let windowEnd = min(st.start + st.width, len)
        var window = String(chars[st.start..<windowEnd])
        if window.count < st.width {
            window += String(repeating: " ", count: st.width - window.count)
        }

        // Advance scroll position (scroll.cc:289–320)
        switch st.direction {
        case .left:
            st.start += st.step
            if st.start >= len { st.start = 0 }
        case .right:
            st.start -= st.step
            if st.start < 0 { st.start = len - 1 }
        case .wait:
            let charsLeft = len - st.start
            if st.width >= charsLeft {
                if st.waitArg == 0 {
                    st.start = 0
                } else {
                    st.waitCountdown -= 1
                    if st.waitCountdown <= 0 && st.waitArg != 1 {
                        st.waitCountdown = st.waitArg
                    } else {
                        st.start = 0
                    }
                }
            } else {
                if st.waitArg == 0 || st.waitArg == 1 || st.waitCountdown <= 0 {
                    st.waitCountdown = 0
                    st.start += min(st.step, charsLeft)
                } else {
                    st.waitCountdown -= 1
                }
            }
        }

        return .text(window)
    }

    /// Parse scroll arg into initial State.
    /// Grammar: `[left|right|wait] width [step [wait_arg]] text` — faithful to
    /// parse_scroll_arg's sscanf-style greedy integer parsing (scroll.cc:132–203).
    private func makeState(from arg: String) -> State? {
        var rest = arg[arg.startIndex...]

        // Consume and return the next whitespace-delimited token, advancing `rest`.
        func take() -> Substring? {
            rest = rest.drop(while: { $0 == " " })
            guard !rest.isEmpty else { return nil }
            let end = rest.firstIndex(of: " ") ?? rest.endIndex
            defer { rest = rest[end...] }
            return rest[..<end]
        }

        // Optional direction keyword (scroll.cc:144–154)
        var direction: Direction = .left
        let checkpoint = rest
        if let tok = take() {
            switch tok.lowercased() {
            case "left", "l":  direction = .left
            case "right", "r": direction = .right
            case "wait", "w":  direction = .wait
            default:           rest = checkpoint   // not a direction — rewind
            }
        }

        // Required width
        guard let widthTok = take(), let width = Int(widthTok), width > 0 else { return nil }

        // Optional step (scroll.cc:168–171)
        var step = 1
        let beforeStep = rest
        if let tok = take(), let s = Int(tok) {
            step = max(1, s)
        } else {
            rest = beforeStep
        }

        // Optional wait_arg (scroll.cc:173–179)
        var waitArg = 0
        let beforeWait = rest
        if let tok = take(), let w = Int(tok) {
            waitArg = w
        } else {
            rest = beforeWait
        }

        // Remaining text (strip leading space after last consumed token)
        let text = String(rest.drop(while: { $0 == " " }))

        // Prepend width spaces for left/right if text is longer than width (scroll.cc:183–190)
        let rawTemplate: String
        if text.count > width && direction != .wait {
            rawTemplate = String(repeating: " ", count: width) + text
        } else {
            rawTemplate = text
        }

        return State(
            width: width, step: step, waitArg: waitArg, direction: direction,
            rawTemplate: rawTemplate, start: 0, waitCountdown: waitArg
        )
    }
}

/// Conky's `format_seconds` (common.cc:378–399), used by the `user_time*` objects.
/// `Nd Nh Nm` when days > 0, otherwise `Nh Nm Ns` (hours kept even when zero).
/// Differs from `formatUptime`, which drops leading zero units.
func formatSeconds(_ seconds: Int) -> String {
    let secs = max(0, seconds)
    let days = secs / 86_400
    let hours = (secs % 86_400) / 3_600
    let minutes = (secs % 3_600) / 60
    let remSecs = secs % 60
    if days > 0 { return "\(days)d \(hours)h \(minutes)m" }
    return "\(hours)h \(minutes)m \(remSecs)s"
}

/// Format a duration as Conky's uptime string: `1d 2h 3m 4s` (long) or `1d 2h 3m`
/// (short), dropping leading zero units but always keeping minutes.
func formatUptime(_ seconds: TimeInterval, short: Bool) -> String {
    let total = Int(seconds)
    let days = total / 86_400
    let hours = (total % 86_400) / 3_600
    let minutes = (total % 3_600) / 60
    let secs = total % 60
    if short {
        if days > 0 { return "\(days)d \(hours)h \(minutes)m" }
        if hours > 0 { return "\(hours)h \(minutes)m" }
        return "\(minutes)m"
    }
    if days > 0 { return "\(days)d \(hours)h \(minutes)m \(secs)s" }
    if hours > 0 { return "\(hours)h \(minutes)m \(secs)s" }
    return "\(minutes)m \(secs)s"
}
