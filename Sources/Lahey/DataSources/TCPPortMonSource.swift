// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import Foundation
import Darwin

/// One established TCP connection, the native analogue of conky's
/// `tcp_connection_t` (`libtcp-portmon.cc:48-56`). Ports are host byte order.
struct TCPConnection {
    let localPort: UInt16
    let remotePort: UInt16
    let localIP: String     // numeric, e.g. "192.168.1.5" or "fe80::1"
    let remoteIP: String
    let family: Int32       // AF_INET or AF_INET6
}

/// Established TCP connections, the native analogue of conky's port monitor.
///
/// Conky's `${tcp_portmon}` reads `/proc/net/tcp{,6}` and keeps only
/// connections in `TCP_ESTABLISHED` state (`libtcp-portmon.cc:317-345`,
/// `state != 1` is skipped), then per-object filters by local-port range and
/// reports `count` / remote+local ip/host/port/service (`peek_tcp_port_monitor`,
/// `libtcp-portmon.cc:367-446`).
///
/// macOS has no `/proc`; the native equivalent is the kernel's exported PCB
/// list via `sysctl net.inet.tcp.pcblist64`, the same source `netstat` reads.
/// The buffer is a leading `struct xinpgen` header followed by length-prefixed
/// `struct xtcpcb64` records (each begins with a `u_int32_t` length, aliasing
/// `xig_len`), terminated by a trailing `xinpgen`. Each record carries the
/// connection state (`t_state`) and an embedded `struct xinpcb64` with ports,
/// address family (`inp_vflag`), and v4/v6 addresses. We keep the ESTABLISHED
/// ones (`TCPS_ESTABLISHED == 4`, `tcp_fsm.h:80`); per-object range filtering
/// happens in `TCPPortMonObject`.
///
/// One sysctl per tick covers every `${tcp_portmon}` on screen regardless of
/// how many port ranges are referenced — conky shares a monitor per range; we
/// share a single snapshot across all of them.
final class TCPPortMonSource: DataSource {
    let id = "tcp_portmon"

    /// Established connections from the most recent `refresh()`, in kernel
    /// (PCB-list) order. Objects filter this by local-port range.
    private(set) var connections: [TCPConnection] = []

    init() { refresh() }

    /// Test seam: inject a fixed connection list (no sysctl).
    init(connections: [TCPConnection]) { self.connections = connections }

    func refresh() {
        connections = Self.readEstablished()
    }

    /// Walk `net.inet.tcp.pcblist64` and return every ESTABLISHED connection.
    private static func readEstablished() -> [TCPConnection] {
        let name = "net.inet.tcp.pcblist64"
        var len = 0
        guard sysctlbyname(name, nil, &len, nil, 0) == 0, len > 0 else { return [] }
        var buf = [UInt8](repeating: 0, count: len)
        guard sysctlbyname(name, &buf, &len, nil, 0) == 0 else { return [] }

        var result: [TCPConnection] = []
        let xinpgenSize = MemoryLayout<xinpgen>.size
        buf.withUnsafeBytes { raw in
            guard let base = raw.baseAddress, len >= xinpgenSize else { return }
            // Skip the leading generic header, then walk length-prefixed records.
            var off = Int(base.load(as: xinpgen.self).xig_len)
            while off + xinpgenSize <= len {
                let xig = base.advanced(by: off).load(as: xinpgen.self)
                let recLen = Int(xig.xig_len)
                // A record longer than the bare header is a real PCB; the
                // trailing header (recLen <= xinpgenSize) ends the walk.
                if recLen <= xinpgenSize || off + recLen > len { break }
                let tcp = base.advanced(by: off).loadUnaligned(as: xtcpcb64.self)
                if tcp.t_state == TCPS_ESTABLISHED,
                   let conn = Self.connection(from: tcp.xt_inpcb) {
                    result.append(conn)
                }
                off += recLen
            }
        }
        return result
    }

    /// Extract ports, family, and numeric addresses from a kernel `xinpcb64`.
    private static func connection(from inp: xinpcb64) -> TCPConnection? {
        let lport = UInt16(bigEndian: inp.inp_lport)
        let rport = UInt16(bigEndian: inp.inp_fport)
        var local = inp.inp_dependladdr
        var foreign = inp.inp_dependfaddr

        if inp.inp_vflag & UInt8(INP_IPV4) != 0 {
            let lip = ntop(AF_INET, &local.inp46_local.ia46_addr4)
            let rip = ntop(AF_INET, &foreign.inp46_foreign.ia46_addr4)
            return TCPConnection(localPort: lport, remotePort: rport,
                                 localIP: lip, remoteIP: rip, family: AF_INET)
        } else if inp.inp_vflag & UInt8(INP_IPV6) != 0 {
            let lip = ntop(AF_INET6, &local.inp6_local)
            let rip = ntop(AF_INET6, &foreign.inp6_foreign)
            return TCPConnection(localPort: lport, remotePort: rport,
                                 localIP: lip, remoteIP: rip, family: AF_INET6)
        }
        return nil
    }

    /// `inet_ntop` wrapper returning the numeric address string.
    private static func ntop(_ family: Int32, _ addr: UnsafeRawPointer) -> String {
        var out = [CChar](repeating: 0, count: Int(INET6_ADDRSTRLEN))
        guard inet_ntop(family, addr, &out, socklen_t(INET6_ADDRSTRLEN)) != nil else { return "" }
        return String(cString: out)
    }
}
