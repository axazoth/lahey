// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import Foundation
import Darwin

/// Total CPU usage via `host_processor_info(PROCESSOR_CPU_LOAD_INFO)` — the same
/// Mach call Conky's Darwin backend (`../conky/src/data/os/darwin.mm`) and XRG's
/// `XRGCPUMiner` use. `usage` is the busy percentage (0…100) over the interval
/// between the last two `refresh()` calls (busy = user+system+nice; idle = idle),
/// summed across all logical CPUs.
final class CPUSource: DataSource {
    let id = "cpu"
    private(set) var usage: Double = 0

    private var prevBusy: UInt64 = 0
    private var prevIdle: UInt64 = 0

    init() {
        // Prime the tick baseline so the first refresh() yields a real interval
        // delta rather than "everything since boot".
        _ = sampleDelta()
    }

    func refresh() {
        usage = sampleDelta()
    }

    /// Read the per-CPU load counters, difference against the previous read, and
    /// return busy% for the interval. Returns the prior `usage` on syscall error.
    private func sampleDelta() -> Double {
        var cpuCount: natural_t = 0
        var info: processor_info_array_t?
        var infoCount: mach_msg_type_number_t = 0
        let kr = host_processor_info(mach_host_self(),
                                     PROCESSOR_CPU_LOAD_INFO,
                                     &cpuCount,
                                     &info,
                                     &infoCount)
        guard kr == KERN_SUCCESS, let info else { return usage }
        defer {
            let size = vm_size_t(infoCount) * vm_size_t(MemoryLayout<integer_t>.stride)
            vm_deallocate(mach_task_self_, vm_address_t(UInt(bitPattern: info)), size)
        }
        let ticks = UnsafeBufferPointer(start: info, count: Int(infoCount))
        var busy: UInt64 = 0
        var idle: UInt64 = 0
        for cpu in 0..<Int(cpuCount) {
            let base = cpu * Int(CPU_STATE_MAX)
            busy += UInt64(ticks[base + Int(CPU_STATE_USER)])
            busy += UInt64(ticks[base + Int(CPU_STATE_SYSTEM)])
            busy += UInt64(ticks[base + Int(CPU_STATE_NICE)])
            idle += UInt64(ticks[base + Int(CPU_STATE_IDLE)])
        }
        let deltaBusy = busy &- prevBusy
        let deltaIdle = idle &- prevIdle
        prevBusy = busy
        prevIdle = idle
        let total = deltaBusy + deltaIdle
        guard total > 0 else { return 0 }
        return Double(deltaBusy) / Double(total) * 100
    }
}
