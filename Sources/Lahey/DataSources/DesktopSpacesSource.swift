// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import Foundation

/// Mission Control Spaces, the native analogue of Conky's X11 virtual-desktop
/// query.
///
/// Conky's `${desktop}` is the 1-based index of the current X11 virtual desktop
/// and `${desktop_number}` the total count (`core.cc:1277-1278`;
/// `x11.cc:1086-1106`, EWMH `_NET_CURRENT_DESKTOP` / `_NET_NUMBER_OF_DESKTOPS`).
/// macOS has no public Spaces API, so we adopt the private SkyLight (CGS)
/// connection — an operator decision recorded in `PROGRESS.jsonl` (the parity
/// matrix originally flagged this row "drop"). These symbols are native (no
/// XQuartz/Rosetta), stable since the Spaces redesign (10.9), and read-only;
/// they require no entitlement. The trade-off is App-Store ineligibility, which
/// is acceptable for a GPL desktop binary.
///
/// We resolve the symbols at runtime via `dlsym` rather than link-time, so a
/// missing window server (headless host, no GUI session) degrades gracefully to
/// a single-desktop fallback instead of failing to launch.
///
/// `CGSCopyManagedDisplaySpaces` returns one dictionary per display, each with a
/// "Spaces" array and a "Current Space" dictionary keyed by "ManagedSpaceID". We
/// use the first (main) display's space list — consistent with `DisplaySource`
/// reporting `NSScreen.main` — which keeps `index` and `count` drawn from the
/// same list and matches Conky's single global-desktop model. The current
/// space's id is always present in that same list, so the index lookup never
/// misses (including macOS fullscreen-app spaces, which Mission Control also
/// surfaces as desktops).
final class DesktopSpacesSource: DataSource {
    let id = "desktop_spaces"

    /// 1-based index of the current Space within the main display's list.
    private(set) var index: Int = 1

    /// Total number of Spaces on the main display (>= 1).
    private(set) var count: Int = 1

    private typealias MainConnectionFn = @convention(c) () -> Int32
    private typealias CopySpacesFn = @convention(c) (Int32) -> Unmanaged<CFArray>?

    private let mainConnection: MainConnectionFn?
    private let copySpaces: CopySpacesFn?

    init() {
        // SkyLight re-exports the legacy CoreGraphics CGS symbols; RTLD_DEFAULT
        // finds them once either framework is loaded in-process.
        let main = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGSMainConnectionID")
        let copy = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGSCopyManagedDisplaySpaces")
        mainConnection = main.map { unsafeBitCast($0, to: MainConnectionFn.self) }
        copySpaces = copy.map { unsafeBitCast($0, to: CopySpacesFn.self) }
        refresh()
    }

    func refresh() {
        guard let mainConnection, let copySpaces else { return }   // symbols absent → keep fallback
        let conn = mainConnection()
        guard conn != 0, let raw = copySpaces(conn)?.takeRetainedValue() as? [[String: Any]],
              let display = raw.first,
              let spaces = display["Spaces"] as? [[String: Any]], !spaces.isEmpty else {
            return                                                  // no GUI session → keep fallback
        }
        count = spaces.count
        if let current = display["Current Space"] as? [String: Any],
           let currentID = current["ManagedSpaceID"] as? Int,
           let pos = spaces.firstIndex(where: { ($0["ManagedSpaceID"] as? Int) == currentID }) {
            index = pos + 1
        } else {
            index = 1
        }
    }
}
