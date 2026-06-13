// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import Foundation
import CoreGraphics   // CGEventSource — combined keyboard modifier state

/// Caps Lock LED state, the native analogue of Conky's X11 keyboard-LED query
/// (`x11.cc:1411-1420`: `XGetKeyboardControl` then `led_mask & 1`).
///
/// macOS has no `XKeyboardState`, but CoreGraphics exposes the live combined
/// modifier state of the session without injecting or waiting for an event:
/// `CGEventSource.flagsState(.combinedSessionState)` returns a `CGEventFlags`
/// bitmask; Caps Lock is `.maskAlphaShift` (0x10000) (parity-matrix
/// §key_caps_lock). `combinedSessionState` aggregates across all input devices
/// and needs no entitlement or Accessibility permission.
final class CapsLockSource: DataSource {
    let id = "caps_lock"

    /// True when the Caps Lock LED is on.
    private(set) var on: Bool = false

    init() { refresh() }

    func refresh() {
        let flags = CGEventSource.flagsState(.combinedSessionState)
        on = flags.contains(.maskAlphaShift)
    }
}
