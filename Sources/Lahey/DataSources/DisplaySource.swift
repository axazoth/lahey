// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import Foundation
import AppKit   // NSScreen — the native display server; macOS has no Xinerama

/// Connected-display geometry, the native analogue of Conky's X11 screen query.
///
/// Conky's `${monitor}` reports the 0-based Xinerama screen index Conky runs on
/// (`x11.cc:1065-1075`, `XDefaultScreen`) and `${monitor_number}` the total
/// screen count (`x11.cc:1075-1084`, `XScreenCount`); outside X11 it prints
/// "Not running in X". On macOS the window server is always present and *is* the
/// display server, so there is no "not running" state — `NSScreen` answers both
/// directly (parity-matrix §monitor, §monitor_number).
///
/// `NSScreen.screens` is ordered to match the active display arrangement and is
/// kept current by AppKit as displays are connected/disconnected, so no interval
/// polling is needed; we simply re-read on the tick.
final class DisplaySource: DataSource {
    let id = "display"

    /// Number of connected displays (`XScreenCount` analogue).
    private(set) var count: Int = 0

    /// 0-based index of the display Lahey's window is on. The `DesktopWindow`
    /// places itself on `NSScreen.main` (`DesktopWindow.applyPlacement`), so the
    /// index of `NSScreen.main` within `NSScreen.screens` is the screen we are
    /// "running on". Falls back to 0 when no main screen is reported (e.g. a
    /// headless host), matching the parity-matrix fallback.
    private(set) var index: Int = 0

    init() { refresh() }

    func refresh() {
        let screens = NSScreen.screens
        count = screens.count
        if let main = NSScreen.main, let i = screens.firstIndex(of: main) {
            index = i
        } else {
            index = 0
        }
    }
}
