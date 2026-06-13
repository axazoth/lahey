// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import Foundation
import Darwin

/// Swap usage via `sysctl([CTL_VM, VM_SWAPUSAGE], xsw_usage)`.
/// Mirrors Conky's `swapmode()` (darwin.mm:345-363) and `update_meminfo()`
/// (darwin.mm:622-629): totalBytes = xsu_total, freeBytes = xsu_avail,
/// usedBytes = xsu_total − xsu_avail.
/// On machines with swap disabled, totalBytes == 0 and percent == 0.
final class SwapSource: DataSource {
    let id = "swap"

    private(set) var totalBytes: UInt64 = 0
    private(set) var freeBytes: UInt64 = 0
    var usedBytes: UInt64 { totalBytes > freeBytes ? totalBytes - freeBytes : 0 }
    var percent: Double { totalBytes > 0 ? Double(usedBytes) / Double(totalBytes) * 100 : 0 }

    init() { refresh() }

    func refresh() {
        var mib: [Int32] = [CTL_VM, VM_SWAPUSAGE]
        var usage = xsw_usage()
        var len = MemoryLayout<xsw_usage>.size
        guard sysctl(&mib, u_int(mib.count), &usage, &len, nil, 0) == 0 else { return }
        totalBytes = usage.xsu_total
        freeBytes = usage.xsu_avail
    }
}
