// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import Foundation
import Darwin

/// Factory CPU frequency via `sysctl`. On Intel, reads `CTL_HW / HW_CPU_FREQ`
/// (darwin.mm:1087–1091, `get_freq`). On Apple Silicon `HW_CPU_FREQ` returns 0;
/// falls back to `sysctlbyname("hw.perflevel0.maxfreq")` for the P-core cluster max.
/// darwin.mm:1078: "We get the factory cpu frequency, not current cpu frequency."
/// On macOS 15+ Apple Silicon, both paths return 0 (no public frequency sysctl
/// exposed); `hz` will be 0 and objects emit "0", matching darwin.mm:1099–1101.
final class CPUFreqSource: DataSource {
    let id = "cpufreq"
    let hz: UInt64

    init() { hz = Self.readHz() }

    func refresh() {}   // factory frequency is static; one read at init suffices

    var mhz: Double { Double(hz) / 1_000_000 }
    var ghz: Double { Double(hz) / 1_000_000_000 }

    private static func readHz() -> UInt64 {
        // darwin.mm:1087–1091: CTL_HW / HW_CPU_FREQ (Intel path; returns 0 on Apple Silicon)
        var mib: [Int32] = [CTL_HW, HW_CPU_FREQ]
        var freq: UInt32 = 0
        var len = MemoryLayout<UInt32>.size
        if sysctl(&mib, 2, &freq, &len, nil, 0) == 0, freq > 0 {
            return UInt64(freq)
        }
        // Apple Silicon fallback: hw.perflevel0.maxfreq (P-core cluster max, in Hz)
        var freqAS: UInt64 = 0
        var lenAS = MemoryLayout<UInt64>.size
        if sysctlbyname("hw.perflevel0.maxfreq", &freqAS, &lenAS, nil, 0) == 0, freqAS > 0 {
            return freqAS
        }
        return 0
    }
}
