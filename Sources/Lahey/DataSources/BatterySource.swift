// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import Foundation
import IOKit
import IOKit.ps

// Battery status using the public IOPowerSources API.
// darwin.mm battery functions (darwin.mm:1012–1028, 1113–1115) are all stubs.
// XRGBatteryMiner.m (IOServiceMatching "IOPMPowerSource") is the reference for
// status logic; we use the public IOPSCopyPowerSourcesInfo() path per parity-matrix.

// Status for one battery, derived from kIOPSIsChargingKey + kIOPSPowerSourceStateKey.
// Status logic (parity-matrix §battery): IsCharging→charging; onAC+!charging→charged;
// !onAC→discharging; no present source→notPresent.
enum BatteryStatus {
    case charging(Int)    // percent
    case discharging(Int) // percent; 0 maps to short-code "E"
    case charged          // on AC, not charging; fraction = 1.0
    case notPresent

    var longString: String {
        switch self {
        case .charging(let p):    return "charging \(p)%"
        case .discharging(let p): return "discharging \(p)%"
        case .charged:            return "charged"
        case .notPresent:         return "not present"
        }
    }

    // Single-char code per common.cc:818–821: C/D/F/N/E.
    var shortCode: String {
        switch self {
        case .charging:           return "C"
        case .discharging(let p): return p == 0 ? "E" : "D"
        case .charged:            return "F"
        case .notPresent:         return "N"
        }
    }

    // Canonical status word per common.cc:823–841 (print_battery_status normalizes
    // to exactly these strings). "empty" = discharging at 0% (parity-matrix §battery_status).
    var canonicalStatus: String {
        switch self {
        case .charging:           return "charging"
        case .discharging(let p): return p == 0 ? "empty" : "discharging"
        case .charged:            return "charged"
        case .notPresent:         return "not present"
        }
    }

    var percent: Int {
        switch self {
        case .charging(let p):    return p
        case .discharging(let p): return p
        case .charged:            return 100
        case .notPresent:         return 0
        }
    }

    var fraction: Double { Double(percent) / 100 }
}

/// Battery data source via `IOPSCopyPowerSourcesInfo()`.
/// Collects one entry per *present* power source (kIOPSIsPresentKey == true).
/// Indexed like Conky: "BAT0" → sources[0], "BAT1" → sources[1], "all" → first.
/// On desktops with no battery, `statuses` is empty and every query returns .notPresent.
final class BatterySource: DataSource {
    let id = "battery"

    private(set) var statuses: [BatteryStatus] = []
    // Minutes of charge time remaining, parallel to `statuses`; −1 = calculating/unknown.
    private(set) var times: [Int] = []
    // Unsigned instantaneous power draw in watts, one per IOPMPowerSource service.
    private(set) var watts: [Double] = []
    /// System-wide power source via `IOPSGetProvidingPowerSourceType`: "AC" / "Battery"
    /// / "UPS". Works on desktops (always "AC") as well as laptops.
    private(set) var providingPower: String = "AC"
    /// Battery condition from the `AppleSmartBattery` IORegistry node; both nil when no
    /// battery is present (desktops). `healthPercent` = AppleRawMaxCapacity ÷ DesignCapacity.
    private(set) var cycleCount: Int? = nil
    private(set) var healthPercent: Int? = nil

    init() { refresh() }

    func refresh() {
        refreshStatus()
        refreshPowerDraw()
        refreshHealth()
    }

    private func refreshStatus() {
        guard let rawInfo = IOPSCopyPowerSourcesInfo() else { statuses = []; times = []; return }
        let snapshot = rawInfo.takeRetainedValue()
        // IOPSGetProvidingPowerSourceType returns one of the stable kIOPS*PowerValue
        // strings ("AC Power" / "Battery Power" / "UPS Power"); map to a short word.
        if let typeRef = IOPSGetProvidingPowerSourceType(snapshot) {
            switch typeRef.takeUnretainedValue() as String {
            case "AC Power":      providingPower = "AC"
            case "Battery Power": providingPower = "Battery"
            case "UPS Power":     providingPower = "UPS"
            case let other:       providingPower = other
            }
        }

        guard let rawList = IOPSCopyPowerSourcesList(snapshot) else { statuses = []; times = []; return }
        let list = rawList.takeRetainedValue() as NSArray

        let entries: [(BatteryStatus, Int)] = list.compactMap { element in
            let source = element as CFTypeRef
            guard let rawDesc = IOPSGetPowerSourceDescription(snapshot, source) else { return nil }
            let desc = rawDesc.takeUnretainedValue() as NSDictionary
            guard (desc[kIOPSIsPresentKey] as? Bool) == true else { return nil }

            let percent   = desc[kIOPSCurrentCapacityKey] as? Int ?? 0
            let charging  = desc[kIOPSIsChargingKey] as? Bool ?? false
            let onAC      = (desc[kIOPSPowerSourceStateKey] as? String) == kIOPSACPowerValue

            let status: BatteryStatus
            if charging        { status = .charging(percent) }
            else if onAC       { status = .charged }
            else               { status = .discharging(percent) }

            // Time remaining: minutes-to-full when charging, minutes-to-empty when
            // discharging; both −1 if calculating/unknown (parity-matrix §battery_time,
            // kIOPSTimeToFullChargeKey / kIOPSTimeToEmptyKey).
            let timeKey = charging ? kIOPSTimeToFullChargeKey : kIOPSTimeToEmptyKey
            let minutes = desc[timeKey] as? Int ?? -1
            return (status, minutes)
        }
        statuses = entries.map(\.0)
        times = entries.map(\.1)
    }

    // Watts are absent from the public IOPS API, so read the IOKit registry's
    // IOPMPowerSource service for signed Amperage (mA) and Voltage (mV), exactly as
    // XRGBatteryMiner.m:74–108 does. watts = |amperage_mA| × voltage_mV / 1e6; report
    // unsigned magnitude regardless of charge/discharge direction (parity-matrix §battery,
    // "Watts accuracy"). Linux formats power_now (µW) × 1e-6 (linux.cc:2417); we match the
    // µW→W scale here so the object can emit "%.1f".
    private func refreshPowerDraw() {
        watts = []
        guard let matching = IOServiceMatching("IOPMPowerSource") else { return }
        var iter: io_iterator_t = IO_OBJECT_NULL
        guard IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iter) == KERN_SUCCESS else { return }
        defer { IOObjectRelease(iter) }

        var service = IOIteratorNext(iter)
        while service != IO_OBJECT_NULL {
            defer { IOObjectRelease(service) }
            var cfProps: Unmanaged<CFMutableDictionary>? = nil
            if IORegistryEntryCreateCFProperties(service, &cfProps, kCFAllocatorDefault, 0) == KERN_SUCCESS,
               let props = cfProps?.takeRetainedValue() as? [String: Any] {
                let amperageMilli = (props["Amperage"] as? NSNumber)?.doubleValue ?? 0  // signed mA
                let voltageMilli  = (props["Voltage"]  as? NSNumber)?.doubleValue ?? 0  // mV
                watts.append(abs(amperageMilli) * voltageMilli / 1_000_000)
            }
            service = IOIteratorNext(iter)
        }
    }

    // Battery health + cycle count from the AppleSmartBattery IORegistry node (the
    // public IOPS API omits them). healthPercent = AppleRawMaxCapacity / DesignCapacity
    // × 100 — matches Settings ▸ Battery ▸ "Maximum Capacity". Both stay nil when no
    // battery is present (desktops), so the objects render empty there.
    private func refreshHealth() {
        cycleCount = nil; healthPercent = nil
        guard let matching = IOServiceMatching("AppleSmartBattery") else { return }
        var iter: io_iterator_t = IO_OBJECT_NULL
        guard IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iter) == KERN_SUCCESS else { return }
        defer { IOObjectRelease(iter) }
        let service = IOIteratorNext(iter)
        guard service != IO_OBJECT_NULL else { return }
        defer { IOObjectRelease(service) }
        var cfProps: Unmanaged<CFMutableDictionary>? = nil
        guard IORegistryEntryCreateCFProperties(service, &cfProps, kCFAllocatorDefault, 0) == KERN_SUCCESS,
              let props = cfProps?.takeRetainedValue() as? [String: Any] else { return }
        if let cc = (props["CycleCount"] as? NSNumber)?.intValue, cc >= 0 { cycleCount = cc }
        let design = (props["DesignCapacity"] as? NSNumber)?.doubleValue ?? 0
        let rawMax = (props["AppleRawMaxCapacity"] as? NSNumber)?.doubleValue ?? 0
        if design > 0, rawMax > 0 { healthPercent = Int((rawMax / design * 100).rounded()) }
    }

    /// Unsigned instantaneous power draw in watts for the named battery; 0 if no battery
    /// present or the registry omitted Amperage/Voltage.
    func powerDraw(for arg: String?) -> Double {
        guard !watts.isEmpty else { return 0 }
        let idx = index(for: arg)
        guard idx < watts.count else { return 0 }
        return watts[idx]
    }

    func status(for arg: String?) -> BatteryStatus {
        guard !statuses.isEmpty else { return .notPresent }
        let idx = index(for: arg)
        guard idx < statuses.count else { return .notPresent }
        return statuses[idx]
    }

    /// Minutes of charge time remaining for the named battery; −1 if calculating,
    /// unknown, or no battery present.
    func timeRemaining(for arg: String?) -> Int {
        guard !times.isEmpty else { return -1 }
        let idx = index(for: arg)
        guard idx < times.count else { return -1 }
        return times[idx]
    }

    private func index(for arg: String?) -> Int {
        let name = (arg ?? "BAT0").trimmingCharacters(in: .whitespaces).uppercased()
        if name == "ALL" { return 0 }
        return parseBatteryIndex(name) ?? 0
    }

    private func parseBatteryIndex(_ name: String) -> Int? {
        guard name.hasPrefix("BAT"), let n = Int(name.dropFirst(3)) else { return nil }
        return n
    }
}
