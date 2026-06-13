// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import Foundation
import Darwin

/// Physical memory usage. Total from `sysctl(HW_MEMSIZE)`; free/wired/active/inactive
/// from `host_statistics64(HOST_VM_INFO64)`. Mirrors Conky's Darwin formula
/// (`../conky/src/data/os/darwin.mm:616` `update_meminfo`): used = total −
/// free_count×pagesize (Conky follows `top` and uses free_count rather than
/// summing categories). `wire_count` here does NOT apply the pages_stolen
/// correction from darwin.mm:534 (requires extra IOKit calls; omitted for simplicity).
final class MemorySource: DataSource {
    let id = "memory"

    private(set) var totalBytes: UInt64 = 0
    private(set) var freeBytes: UInt64 = 0
    private(set) var wiredBytes: UInt64 = 0
    private(set) var activeBytes: UInt64 = 0
    private(set) var inactiveBytes: UInt64 = 0
    var usedBytes: UInt64 { totalBytes > freeBytes ? totalBytes - freeBytes : 0 }
    var percent: Double { totalBytes > 0 ? Double(usedBytes) / Double(totalBytes) * 100 : 0 }

    private let pageSize: UInt64

    init() {
        pageSize = UInt64(getpagesize())
        totalBytes = Self.physicalMemory()
        refresh()
    }

    func refresh() {
        var stats = vm_statistics64_data_t()
        var count = mach_msg_type_number_t(
            MemoryLayout<vm_statistics64_data_t>.size / MemoryLayout<integer_t>.size)
        let kr = withUnsafeMutablePointer(to: &stats) { ptr in
            ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { intPtr in
                host_statistics64(mach_host_self(), HOST_VM_INFO64, intPtr, &count)
            }
        }
        guard kr == KERN_SUCCESS else { return }
        freeBytes     = UInt64(stats.free_count)     * pageSize
        wiredBytes    = UInt64(stats.wire_count)     * pageSize   // darwin.mm:534
        activeBytes   = UInt64(stats.active_count)   * pageSize
        inactiveBytes = UInt64(stats.inactive_count) * pageSize
    }

    private static func physicalMemory() -> UInt64 {
        var mib: [Int32] = [CTL_HW, HW_MEMSIZE]
        var size: UInt64 = 0
        var len = MemoryLayout<UInt64>.size
        sysctl(&mib, u_int(mib.count), &size, &len, nil, 0)
        return size
    }
}

/// Format a byte count the way Conky's `human_readable` does — base-1024 units
/// with one decimal (e.g. `3.9GiB`), or a bare byte count below 1 KiB.
func humanBytes(_ bytes: UInt64) -> String {
    let units = ["B", "KiB", "MiB", "GiB", "TiB", "PiB"]
    var value = Double(bytes)
    var unit = 0
    while value >= 1024, unit < units.count - 1 {
        value /= 1024
        unit += 1
    }
    return unit == 0 ? "\(bytes)B" : String(format: "%.1f%@", value, units[unit])
}
