// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import Foundation
import Darwin

/// Total and running process/thread counts. The process list comes from
/// `sysctl([CTL_KERN, KERN_PROC, KERN_PROC_ALL])` (conky's `helper_get_proc_list`,
/// darwin.mm:291-321); the total thread count from `processor_set_statistics(
/// PROCESSOR_SET_LOAD_INFO)` (darwin.mm:175-200). Running counts are derived from
/// `proc_pidinfo(PROC_PIDTASKINFO).pti_numrunning` rather than `p_stat == SRUN` —
/// macOS reports SRUN for every process, so conky's SRUN approach (darwin.mm:872-892,
/// flagged `XXX needs to be fixed`) overcounts; see `refresh()`.
/// `processNames` mirrors `is_process_running` / `get_process_by_name` (top.cc:131-146):
/// all p_comm names from the full proc list for `${if_running}`.
final class ProcessSource: DataSource {
    let id = "process"
    private(set) var total: Int = 0
    private(set) var running: Int = 0
    private(set) var runningThreads: Int = 0
    private(set) var threadCount: Int = 0
    private(set) var processNames: Set<String> = []

    // Cached Mach objects; processor_set_default is cheap but called once.
    private var processorSet: processor_set_name_port_t = 0
    private var psInitialized = false

    func refresh() {
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_ALL]
        var length = 0
        guard sysctl(&mib, u_int(mib.count), nil, &length, nil, 0) == 0, length > 0 else { return }
        let count = length / MemoryLayout<kinfo_proc>.stride
        var buf = [kinfo_proc](repeating: kinfo_proc(), count: count)
        var actual = length
        guard sysctl(&mib, u_int(mib.count), &buf, &actual, nil, 0) == 0 else { return }
        let n = actual / MemoryLayout<kinfo_proc>.stride
        total = n

        // Collect all p_comm names for if_running (top.cc:131-146: get_process_by_name scans p->name/basename)
        processNames = Set(buf.prefix(n).compactMap { kp -> String? in
            guard kp.kp_proc.p_comm.0 != 0 else { return nil }
            return withUnsafeBytes(of: kp.kp_proc.p_comm) { raw in
                String(cString: raw.baseAddress!.assumingMemoryBound(to: CChar.self))
            }
        })

        // running_processes / running_threads.
        //
        // macOS reports `kp_proc.p_stat == SRUN` for *every* process (it doesn't
        // distinguish runnable from sleeping), so counting SRUN — which is what
        // conky's darwin.mm:872-892 does, with its own `XXX this check needs to be
        // fixed` — yields running == total, a useless value. We instead derive the
        // real count from `proc_pidinfo(PROC_PIDTASKINFO)`: `pti_numrunning` is the
        // kernel's count of threads currently on-CPU for the task (needs no task
        // port, works for every process). A process is "running" when it has ≥1
        // such thread. This is one libproc call per process — cheaper than the
        // previous per-thread enumeration and correct.
        var runProcs = 0
        var runThreads = 0
        let ptiSize = Int32(MemoryLayout<proc_taskinfo>.size)
        for p in buf.prefix(n) {
            var pti = proc_taskinfo()
            guard proc_pidinfo(p.kp_proc.p_pid, PROC_PIDTASKINFO, 0, &pti, ptiSize) == ptiSize,
                  pti.pti_numrunning > 0 else { continue }
            runProcs += 1
            runThreads += Int(pti.pti_numrunning)
        }
        running = runProcs
        runningThreads = runThreads

        // Thread count via processor_set_statistics (darwin.mm:191-199).
        // PROCESSOR_SET_LOAD_INFO_COUNT = sizeof(processor_set_load_info_t)/sizeof(natural_t) = 4
        if !psInitialized {
            processor_set_default(mach_host_self(), &processorSet)
            psInitialized = true
        }
        var loadInfo = processor_set_load_info()
        var infoCount: mach_msg_type_number_t = 4
        let kr = processor_set_statistics(processorSet, PROCESSOR_SET_LOAD_INFO,
            withUnsafeMutablePointer(to: &loadInfo) {
                UnsafeMutableRawPointer($0).assumingMemoryBound(to: Int32.self)
            },
            &infoCount)
        if kr == KERN_SUCCESS {
            threadCount = Int(loadInfo.thread_count)
        }
    }
}
