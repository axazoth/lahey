// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import Foundation
import IOKit

/// Per-device disk I/O rates (bytes/sec), keyed by BSD device name.
/// The empty-string key `""` stores the aggregate of all devices.
struct DiskIOStats {
    var readRate:  Double = 0   // bytes/sec read
    var writeRate: Double = 0   // bytes/sec written
    var totalRate: Double = 0   // bytes/sec read + written
}

/// Disk I/O rates via IOKit `IOBlockStorageDriver` statistics registry entries.
/// `update_diskio()` in darwin.mm:1108–1110 is a stub; this implements from scratch.
///
/// Each service exposes a `"Statistics"` CFDictionary with cumulative counters:
///   `"Bytes (Read)"` and `"Bytes (Written)"` — both `UInt64`, reset at boot.
/// Rate = delta(bytes) / update_interval per device.
/// BSD device name ("disk0") is obtained from the whole-disk IOMedia child
/// (the IOMedia child with `"Whole" == true`).
final class DiskIOSource: DataSource {
    let id = "diskio"

    /// Per-device and aggregate (`""`) I/O stats. Populated after the second
    /// refresh() call (first call seeds the baseline counters; rates are 0 until
    /// two samples have been taken).
    private(set) var devices: [String: DiskIOStats] = [:]

    private var prevRead: [String: UInt64] = [:]
    private var prevWritten: [String: UInt64] = [:]
    private var lastRefresh: Date = Date.distantPast
    private var initialized = false

    init() { refresh() }

    func refresh() {
        let now = Date()
        let delta = now.timeIntervalSince(lastRefresh)
        lastRefresh = now
        guard delta > 0.0001 else { return }

        guard let matching = IOServiceMatching("IOBlockStorageDriver") else { return }
        var iter: io_iterator_t = IO_OBJECT_NULL
        guard IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iter) == KERN_SUCCESS else { return }
        defer { IOObjectRelease(iter) }

        var newDevices: [String: DiskIOStats] = [:]
        var newPrevRead: [String: UInt64] = [:]
        var newPrevWrit: [String: UInt64] = [:]
        var aggRead:  Double = 0
        var aggWrite: Double = 0

        var service = IOIteratorNext(iter)
        while service != IO_OBJECT_NULL {
            defer { IOObjectRelease(service) }

            // Read cumulative byte counters from the driver's Statistics dict.
            var cfProps: Unmanaged<CFMutableDictionary>? = nil
            guard IORegistryEntryCreateCFProperties(service, &cfProps, kCFAllocatorDefault, 0) == KERN_SUCCESS,
                  let propsDict = cfProps?.takeRetainedValue() as? [String: Any],
                  let statsDict = propsDict["Statistics"] as? [String: Any] else {
                service = IOIteratorNext(iter)
                continue
            }

            let bytesRead    = (statsDict["Bytes (Read)"]    as? NSNumber)?.uint64Value ?? 0
            let bytesWritten = (statsDict["Bytes (Written)"] as? NSNumber)?.uint64Value ?? 0
            let key = bsdDeviceName(for: service)

            var io = DiskIOStats()
            if initialized, let pr = prevRead[key], let pw = prevWritten[key] {
                let dr = bytesRead    >= pr ? bytesRead    - pr : 0
                let dw = bytesWritten >= pw ? bytesWritten - pw : 0
                io.readRate  = Double(dr) / delta
                io.writeRate = Double(dw) / delta
                io.totalRate = io.readRate + io.writeRate
            }
            newPrevRead[key] = bytesRead
            newPrevWrit[key] = bytesWritten

            var slot = newDevices[key] ?? DiskIOStats()
            slot.readRate  += io.readRate
            slot.writeRate += io.writeRate
            slot.totalRate += io.totalRate
            newDevices[key] = slot
            aggRead  += io.readRate
            aggWrite += io.writeRate

            service = IOIteratorNext(iter)
        }

        newDevices[""] = DiskIOStats(readRate: aggRead, writeRate: aggWrite,
                                     totalRate: aggRead + aggWrite)
        devices          = newDevices
        prevRead         = newPrevRead
        prevWritten      = newPrevWrit
        initialized      = true
    }

    /// Returns the BSD device name ("disk0") for an IOBlockStorageDriver by
    /// finding its whole-disk IOMedia child (`"Whole" == true`).
    private func bsdDeviceName(for service: io_registry_entry_t) -> String {
        var childIter: io_iterator_t = IO_OBJECT_NULL
        guard IORegistryEntryGetChildIterator(service, kIOServicePlane, &childIter) == KERN_SUCCESS else {
            return "unknown"
        }
        defer { IOObjectRelease(childIter) }

        var child = IOIteratorNext(childIter)
        while child != IO_OBJECT_NULL {
            defer { IOObjectRelease(child) }
            if let wholeRef = IORegistryEntryCreateCFProperty(child, "Whole" as CFString,
                                                               kCFAllocatorDefault, 0) {
                let whole = wholeRef.takeRetainedValue()
                if let isWhole = whole as? Bool, isWhole {
                    if let nameRef = IORegistryEntryCreateCFProperty(child, "BSD Name" as CFString,
                                                                      kCFAllocatorDefault, 0) {
                        if let name = nameRef.takeRetainedValue() as? String {
                            return name
                        }
                    }
                }
            }
            child = IOIteratorNext(childIter)
        }
        return "unknown"
    }
}
