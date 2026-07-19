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
    /// File-backed (page-cache) pages — `external_page_count`. The disk cache macOS
    /// keeps in RAM; reclaimable on demand. Conky's darwin.mm never reads this, which
    /// is why `${cached}` is a 0B stub — these fields back the macOS-native objects.
    private(set) var externalBytes: UInt64 = 0
    /// Purgeable (volatile, instantly-discardable) pages — `purgeable_count`.
    private(set) var purgeableBytes: UInt64 = 0
    /// Pages held by the memory compressor — `compressor_page_count`.
    private(set) var compressorBytes: UInt64 = 0
    /// Speculative read-ahead pages — `speculative_count`. File-backed pages the
    /// kernel prefetched; it counts them in BOTH `free_count` (so Conky's `${mem}`
    /// treats them as free) AND `external_page_count` (so they are also file cache).
    /// The macOS-native breakdown below reconciles that double-count.
    private(set) var speculativeBytes: UInt64 = 0
    /// macOS memory-pressure level from `kern.memorystatus_vm_pressure_level`:
    /// 1 = normal, 2 = warn, 4 = critical (the signal `memory_pressure(1)` reports).
    /// This is the honest "is the system actually short on memory" gauge — distinct
    /// from `percent`, which looks high simply because cache fills RAM.
    private(set) var pressureLevel: Int32 = 1

    /// `${mem}`/`${memperc}` (Conky-Darwin formula, darwin.mm:117): total − raw
    /// `free_count`. NOTE the kernel's `free_count` includes speculative read-ahead,
    /// so this is NOT Activity Monitor's "used incl. cache" — it excludes the
    /// speculative cache. The macOS-native objects below use `usedCachedBytes` instead.
    var usedBytes: UInt64 { totalBytes > freeBytes ? totalBytes - freeBytes : 0 }
    var percent: Double { totalBytes > 0 ? Double(usedBytes) / Double(totalBytes) * 100 : 0 }

    // ── macOS-native decomposition (Activity Monitor "App Memory" style) ──
    // Derived by `MemoryBreakdown` from the raw counts so it can be unit-tested
    // against fixtures. Additive by construction: appUsedBytes + cachedBytes ==
    // usedCachedBytes. Uses TRUE free (excluding speculative) so the file cache —
    // which itself includes speculative pages — reconciles instead of swamping the
    // total and collapsing appUsedBytes to 0.
    private var breakdown: MemoryBreakdown {
        MemoryBreakdown(total: totalBytes, freeRaw: freeBytes, speculative: speculativeBytes,
                        external: externalBytes, purgeable: purgeableBytes)
    }
    /// "Memory + Cached" (Activity Monitor's used incl. cache) = total − true free.
    var usedCachedBytes: UInt64 { breakdown.usedCached }
    /// "Cached Files" (Activity Monitor): reclaimable file-backed + purgeable pages.
    var cachedBytes: UInt64 { breakdown.cached }
    /// "Memory Used" (Activity Monitor): App + Wired + Compressed = usedCached − cache.
    var appUsedBytes: UInt64 { breakdown.appUsed }
    /// "Available" (the reclaimable estimate analogous to Linux MemAvailable /
    /// `memory_pressure` free %): true free RAM plus the reclaimable cache.
    var availableBytes: UInt64 { breakdown.available }

    var cachedPercent: Double { totalBytes > 0 ? Double(cachedBytes) / Double(totalBytes) * 100 : 0 }
    var appUsedPercent: Double { totalBytes > 0 ? Double(appUsedBytes) / Double(totalBytes) * 100 : 0 }
    var availablePercent: Double { totalBytes > 0 ? Double(availableBytes) / Double(totalBytes) * 100 : 0 }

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
        freeBytes      = UInt64(stats.free_count)            * pageSize
        wiredBytes     = UInt64(stats.wire_count)            * pageSize   // darwin.mm:534
        activeBytes    = UInt64(stats.active_count)          * pageSize
        inactiveBytes  = UInt64(stats.inactive_count)        * pageSize
        externalBytes  = UInt64(stats.external_page_count)   * pageSize
        purgeableBytes = UInt64(stats.purgeable_count)       * pageSize
        compressorBytes = UInt64(stats.compressor_page_count) * pageSize
        speculativeBytes = UInt64(stats.speculative_count)   * pageSize

        var lvl: Int32 = 0
        var lvlSize = MemoryLayout<Int32>.size
        if sysctlbyname("kern.memorystatus_vm_pressure_level", &lvl, &lvlSize, nil, 0) == 0 {
            pressureLevel = lvl
        }
    }

    private static func physicalMemory() -> UInt64 {
        var mib: [Int32] = [CTL_HW, HW_MEMSIZE]
        var size: UInt64 = 0
        var len = MemoryLayout<UInt64>.size
        sysctl(&mib, u_int(mib.count), &size, &len, nil, 0)
        return size
    }
}

/// Pure, testable derivation of the macOS-native memory split from raw
/// vm_statistics64 byte counts. Lives apart from the live `MemorySource` so the
/// reconciliation can be unit-tested against fixtures — in particular a system
/// whose speculative read-ahead cache makes `external` exceed Conky's `used`,
/// which otherwise collapses `appUsed` to 0 (the clamp absorbing the whole total).
struct MemoryBreakdown {
    let total: UInt64
    let freeRaw: UInt64      // free_count, incl. speculative (what Conky treats as free)
    let speculative: UInt64  // speculative read-ahead (file-backed, reclaimable)
    let external: UInt64     // file-backed pages (incl. speculative)
    let purgeable: UInt64

    /// vm_stat's "Pages free": raw free minus the speculative read-ahead it includes.
    var freeTrue: UInt64 { freeRaw > speculative ? freeRaw - speculative : 0 }
    /// "Memory + Cached" (Activity Monitor used incl. cache) = total − true free.
    var usedCached: UInt64 { total > freeTrue ? total - freeTrue : 0 }
    /// "Cached Files": file-backed + purgeable, floored to the used total.
    var cached: UInt64 { min(external + purgeable, usedCached) }
    /// "Memory Used": the non-cache remainder (App + Wired + Compressed).
    var appUsed: UInt64 { usedCached - cached }
    /// "Available": true free plus the reclaimable cache.
    var available: UInt64 { freeTrue + cached }
}

/// Format a byte count the way Conky's `human_readable` does — base-1024 units
/// with one decimal (e.g. `3.9GiB`), or a bare byte count below 1 KiB.
///
/// `spaced` inserts a space before the unit (`3.9 GiB`). It defaults to `false` so
/// the Conky-named objects stay byte-identical to Conky's `human_readable`; the
/// macOS-native memory objects pass `spaced: true` for a more readable widget.
func humanBytes(_ bytes: UInt64, spaced: Bool = false) -> String {
    let units = ["B", "KiB", "MiB", "GiB", "TiB", "PiB"]
    let sep = spaced ? " " : ""
    var value = Double(bytes)
    var unit = 0
    while value >= 1024, unit < units.count - 1 {
        value /= 1024
        unit += 1
    }
    return unit == 0 ? "\(bytes)\(sep)B" : String(format: "%.1f%@%@", value, sep, units[unit])
}
