// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import Foundation
import Darwin

/// Statistics snapshot for one mounted filesystem.
struct DiskStats {
    var sizeBytes: UInt64 = 0     // f_blocks * f_bsize  (total capacity)
    var usedBytes: UInt64 = 0     // (f_blocks − f_bfree) * f_bsize
    var availBytes: UInt64 = 0    // f_bavail * f_bsize  (non-root free, shown as ${fs_free})
    var usedFraction: Double = 0  // (f_blocks − f_bfree) / f_blocks  (${fs_used_perc} / ${fs_bar})
    var availFraction: Double = 0 // f_bavail / f_blocks               (${fs_free_perc})
    var fsType: String = ""       // f_fstypename
}

/// Filesystem statistics via `getmntinfo(3)`.
/// Conky formulas from fs.cc `update_fs_stat()` (fs.cc:149–158, macOS `statfs` branch):
///   size  = f_blocks * f_bsize
///   avail = f_bavail * f_bsize   — non-root available; displayed by ${fs_free}
///   free  = f_bfree  * f_bsize   — root-reserved baseline; used to compute ${fs_used}
///   used  = size − free
///   type  = f_fstypename         — macOS branch (fs.cc:169–179)
/// All mounts are collected in one `getmntinfo` call per tick; objects look up by path.
final class DiskSource: DataSource {
    let id = "disk"
    private(set) var mounts: [String: DiskStats] = [:]

    init() { refresh() }

    func refresh() {
        var mntbufp: UnsafeMutablePointer<statfs>? = nil
        let count = getmntinfo(&mntbufp, MNT_NOWAIT)
        guard count > 0, let buf = mntbufp else { return }

        var result: [String: DiskStats] = [:]
        for i in 0..<Int(count) {
            var s = buf[i]
            let bsize = UInt64(s.f_bsize)
            guard bsize > 0, s.f_blocks > 0 else { continue }

            let mountPath = withUnsafeBytes(of: &s.f_mntonname) { rawBuffer -> String in
                let ptr = rawBuffer.baseAddress!.assumingMemoryBound(to: CChar.self)
                return String(cString: ptr)
            }
            let fsType = withUnsafeBytes(of: &s.f_fstypename) { rawBuffer -> String in
                let ptr = rawBuffer.baseAddress!.assumingMemoryBound(to: CChar.self)
                return String(cString: ptr)
            }

            let size  = s.f_blocks &* bsize
            let avail = s.f_bavail &* bsize
            let used  = s.f_blocks >= s.f_bfree ? (s.f_blocks - s.f_bfree) &* bsize : 0
            let usedFraction  = s.f_blocks > 0 ? Double(s.f_blocks - min(s.f_bfree, s.f_blocks)) / Double(s.f_blocks) : 0
            let availFraction = s.f_blocks > 0 ? Double(min(s.f_bavail, s.f_blocks)) / Double(s.f_blocks) : 0

            result[mountPath] = DiskStats(
                sizeBytes: size,
                usedBytes: used,
                availBytes: avail,
                usedFraction: usedFraction,
                availFraction: availFraction,
                fsType: fsType
            )
        }
        mounts = result
    }
}
