// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import Foundation
import Carbon.HIToolbox   // Text Input Sources (TIS) — keyboard layout query

/// Current keyboard layout name, the native analogue of Conky's XKB group lookup
/// (`x11.cc:1434-1449`: `XkbGetState` + `XGetAtomName(... groups[state.group])`).
///
/// macOS exposes the active input source through the Carbon Text Input Sources
/// API: `TISCopyCurrentKeyboardInputSource()` then the `kTISPropertyLocalizedName`
/// property, e.g. "U.S." or "German" (parity-matrix §keyboard_layout). The TIS
/// symbols are deprecated but still present on macOS 15. The localized name is a
/// touch shorter than XKB's group name ("U.S." vs "English (US)") — an accepted
/// semantic approximation.
///
/// The query is a cheap process-local lookup, so we just read it on each refresh
/// rather than wiring up `kTISNotifySelectedKeyboardInputSourceChanged`.
final class KeyboardSource: DataSource {
    let id = "keyboard"

    /// Localized name of the active keyboard layout, e.g. "U.S.". Empty if the
    /// input source or its name property is unavailable.
    private(set) var layout: String = ""

    init() { refresh() }

    func refresh() {
        guard let source = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue(),
              let ptr = TISGetInputSourceProperty(source, kTISPropertyLocalizedName)
        else {
            layout = ""
            return
        }
        layout = unsafeBitCast(ptr, to: CFString.self) as String
    }
}
