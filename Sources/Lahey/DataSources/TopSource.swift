// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import Darwin
import Foundation

/// Per-process snapshot used by `top`, `top_mem`, `top_time`, and `top_io`.
struct TopEntry {
    let pid: Int32
    let name: String      // p_comm basename
    let uid: UInt32
    let rss: UInt64       // resident set bytes (pti_resident_size)
    let vsize: UInt64     // virtual bytes (pti_virtual_size)
    let cpuPercent: Float // 0–100, fraction of total CPU capacity (top_cpu_separate=false default)
    let totalCentis: UInt64 // cumulative CPU time in centiseconds
    // I/O fields populated only when `ioEnabled` (a top_io / io_* object is present).
    let ioReadRate: UInt64  // delta storage bytes read over the interval ÷ interval (bytes/s)
    let ioWriteRate: UInt64 // delta storage bytes written over the interval ÷ interval (bytes/s)
    var ioPerc: Float       // 100·(Δread+Δwrite) ÷ Σ over all procs (linux.cc:2958-2968)
}

/// Samples the process table via `sysctl(KERN_PROC_ALL)` + `proc_pidinfo(PROC_PIDTASKINFO)`
/// and exposes three sorted slices (by CPU, RSS, CPU time) of up to 10 entries each.
///
/// Matches conky's `get_top_info_for_kinfo_proc()` (darwin.mm:1211–1264) and
/// `get_top_info()` (darwin.mm:1266–1295). CPU% is normalized to total system CPU
/// capacity across all cores (conky default: `top_cpu_separate=false`, darwin.mm:113).
final class TopSource: DataSource {
    let id = "top"
    private(set) var byCPU:  [TopEntry] = []
    private(set) var byMem:  [TopEntry] = []
    private(set) var byTime: [TopEntry] = []
    private(set) var byIO:   [TopEntry] = []

    /// Gate for the per-process disk-I/O collection. Set by a `top_io` (or `io_*`
    /// field) object on first evaluation, mirroring conky's `top_io` flag — it
    /// only runs `get_top_info()`'s I/O path when such an object exists
    /// (top.cc:373-375). Keeps the extra `proc_pid_rusage` syscall per process
    /// off the idle path until something actually displays I/O.
    var ioEnabled = false
    private var prevDiskIO: [Int32: (read: UInt64, write: UInt64)] = [:]

    // Also expose total RAM in bytes (read once) for top_mem percent calculation.
    // print_top_mem uses `rss / info.memmax / 10` where memmax is in kB (darwin.mm:583).
    private(set) var totalRAMBytes: UInt64 = 0

    private var timebase = mach_timebase_info_data_t()
    private var prevMachTicks: [Int32: UInt64] = [:]
    private var prevWallNs: UInt64 = 0
    private let nCores: Double

    // P_SYSTEM = 0x00000040 (sys/proc.h) — not bridged to Swift as a constant.
    private let pSystemFlag: Int32 = 0x00000040

    init() {
        mach_timebase_info(&timebase)
        nCores = Double(max(1, ProcessInfo.processInfo.processorCount))

        var memsize: UInt64 = 0
        var len = MemoryLayout<UInt64>.size
        sysctlbyname("hw.memsize", &memsize, &len, nil, 0)
        totalRAMBytes = memsize

        prevWallNs = machAbsNs()
    }

    func refresh() {
        let wallNs = machAbsNs()
        let elapsedNs = wallNs > prevWallNs ? wallNs - prevWallNs : 1
        prevWallNs = wallNs

        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_ALL]
        var length = 0
        guard sysctl(&mib, u_int(mib.count), nil, &length, nil, 0) == 0, length > 0 else { return }
        let count = length / MemoryLayout<kinfo_proc>.stride
        var buf = [kinfo_proc](repeating: kinfo_proc(), count: count)
        var actual = length
        guard sysctl(&mib, u_int(mib.count), &buf, &actual, nil, 0) == 0 else { return }
        let n = actual / MemoryLayout<kinfo_proc>.stride

        let elapsedSec = Double(elapsedNs) / 1_000_000_000.0

        var entries: [TopEntry] = []
        var nextTicks: [Int32: UInt64] = [:]
        var nextDiskIO: [Int32: (read: UInt64, write: UInt64)] = [:]
        var ioDeltas: [Double] = []   // per-entry (Δread+Δwrite), parallel to `entries`
        var ioDeltaSum = 0.0          // Σ(Δread+Δwrite) across all procs, io_perc denominator

        for i in 0..<n {
            let kp = buf[i]
            // Skip kernel/system processes and unnamed entries; darwin.mm:1282-1285
            guard (kp.kp_proc.p_flag & pSystemFlag) == 0,
                  kp.kp_proc.p_comm.0 != 0 else { continue }
            let pid = kp.kp_proc.p_pid

            var pti = proc_taskinfo()
            let sz = Int32(MemoryLayout<proc_taskinfo>.size)
            guard proc_pidinfo(pid, PROC_PIDTASKINFO, 0, &pti, sz) == sz else { continue }

            // Cumulative CPU time in centiseconds via mach timebase;
            // mirrors mach_ticks_to_centis_system (darwin_top_helpers.cc:70-79):
            // centis = ticks * numer / denom / 10_000_000
            let machTicks = pti.pti_total_user + pti.pti_total_system
            nextTicks[pid] = machTicks
            let totalNs = machTicks * UInt64(timebase.numer) / UInt64(timebase.denom)
            let totalCentis = totalNs / 10_000_000

            // CPU% = process mach tick delta / (wall time × nCores) × 100;
            // normalised to total CPU capacity (top_cpu_separate=false, darwin.mm:1130-1144).
            let cpuPercent: Float
            if let prev = prevMachTicks[pid], machTicks >= prev {
                let deltaTicks = machTicks - prev
                let deltaNs = deltaTicks * UInt64(timebase.numer) / UInt64(timebase.denom)
                cpuPercent = min(100.0, Float(Double(deltaNs) / (Double(elapsedNs) * nCores) * 100.0))
            } else {
                cpuPercent = 0.0
            }

            let name = withUnsafeBytes(of: kp.kp_proc.p_comm) { raw in
                String(cString: raw.baseAddress!.assumingMemoryBound(to: CChar.self))
            }

            // Per-process storage I/O: cumulative bytes via proc_pid_rusage
            // (RUSAGE_INFO_V4 ri_diskio_*), differenced across intervals like
            // conky's /proc/<pid>/io read_bytes/write_bytes deltas (linux.cc:3176-3185).
            var ioReadRate: UInt64 = 0
            var ioWriteRate: UInt64 = 0
            var ioDelta = 0.0
            if ioEnabled, let cur = pidDiskIO(pid) {
                nextDiskIO[pid] = cur
                if let prev = prevDiskIO[pid] {
                    let dRead  = cur.read  >= prev.read  ? cur.read  - prev.read  : 0
                    let dWrite = cur.write >= prev.write ? cur.write - prev.write : 0
                    ioDelta = Double(dRead) + Double(dWrite)
                    ioDeltaSum += ioDelta
                    if elapsedSec > 0 {
                        ioReadRate  = UInt64(Double(dRead)  / elapsedSec)
                        ioWriteRate = UInt64(Double(dWrite) / elapsedSec)
                    }
                }
            }
            ioDeltas.append(ioDelta)

            entries.append(TopEntry(
                pid: pid,
                name: name,
                uid: kp.kp_eproc.e_pcred.p_ruid,
                rss: pti.pti_resident_size,
                vsize: pti.pti_virtual_size,
                cpuPercent: cpuPercent,
                totalCentis: totalCentis,
                ioReadRate: ioReadRate,
                ioWriteRate: ioWriteRate,
                ioPerc: 0
            ))
        }

        prevMachTicks = nextTicks
        byCPU  = Array(entries.sorted { $0.cpuPercent  > $1.cpuPercent  }.prefix(10))
        byMem  = Array(entries.sorted { $0.rss         > $1.rss         }.prefix(10))
        byTime = Array(entries.sorted { $0.totalCentis > $1.totalCentis }.prefix(10))

        if ioEnabled {
            prevDiskIO = nextDiskIO
            // io_perc = 100·(Δread+Δwrite)/Σ; Σ→1 if no I/O occurred (linux.cc:2965).
            let denom = ioDeltaSum == 0 ? 1.0 : ioDeltaSum
            for i in entries.indices {
                entries[i].ioPerc = Float(100.0 * ioDeltas[i] / denom)
            }
            byIO = Array(entries.sorted { $0.ioPerc > $1.ioPerc }.prefix(10))
        } else {
            byIO = []
        }
    }

    /// Cumulative storage read/write byte counters for `pid` via
    /// `proc_pid_rusage(RUSAGE_INFO_V4)` (ri_diskio_*, macOS 10.9+), or nil if the
    /// process is gone / inaccessible. Same call as `pid_read`/`pid_write`.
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

    private func machAbsNs() -> UInt64 {
        mach_absolute_time() * UInt64(timebase.numer) / UInt64(timebase.denom)
    }
}

/// Format cumulative CPU time (centiseconds) as conky's `format_time()` (top.cc:417-451).
/// Primary: `M:SS.cc`; fallback cascade for very large values.
func formatTopTime(_ centiseconds: UInt64) -> String {
    let cc = centiseconds % 100
    var nt = centiseconds / 100   // total seconds
    let ss = nt % 60              // seconds past minute
    nt /= 60                      // total minutes
    let primary = String(format: "%lu:%02lu.%02lu", nt, ss, cc)
    if primary.count <= 9 { return primary }
    // fallback: H,MM
    let mm = nt % 60
    nt /= 60
    let hm = String(format: "%lu,%02lu", nt, mm)
    if hm.count <= 9 { return hm }
    // further fallbacks
    if nt < 1000 { return String(format: "%luh", nt) }
    let days = nt / 24
    if days < 1000 { return String(format: "%lud", days) }
    return String(format: "%luw", days / 7)
}
