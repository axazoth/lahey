// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import Foundation
import Darwin

/// System identity strings from `uname(3)` plus macOS product version. Read once
/// at init — these values never change while the process is running.
/// Mirrors Conky's `update_uname()` in common.cc:110-132.
final class UnameSource: DataSource {
    let id = "uname"

    let sysname: String       // e.g. "Darwin"
    let nodename: String      // hostname
    let release: String       // kernel release, e.g. "24.5.0"
    let machine: String       // CPU arch, e.g. "arm64"
    let distribution: String  // "macOS X.Y.Z" — remap of Linux's distribution name

    init() {
        var u = utsname()
        uname(&u)
        sysname  = withUnsafeBytes(of: &u.sysname)  { String(cString: $0.baseAddress!.assumingMemoryBound(to: CChar.self)) }
        nodename = withUnsafeBytes(of: &u.nodename) { String(cString: $0.baseAddress!.assumingMemoryBound(to: CChar.self)) }
        release  = withUnsafeBytes(of: &u.release)  { String(cString: $0.baseAddress!.assumingMemoryBound(to: CChar.self)) }
        machine  = withUnsafeBytes(of: &u.machine)  { String(cString: $0.baseAddress!.assumingMemoryBound(to: CChar.self)) }

        // kern.osproductversion returns e.g. "15.5.0"; parity-matrix §OS/distribution.
        var verBuf = [CChar](repeating: 0, count: 64)
        var verLen = verBuf.count
        distribution = sysctlbyname("kern.osproductversion", &verBuf, &verLen, nil, 0) == 0
            ? "macOS " + String(cString: verBuf)
            : "macOS"
    }

    func refresh() {}   // static data — nothing to poll
}
