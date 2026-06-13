// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import Foundation
import IOKit
import IOKit.hid

/// Num Lock / Scroll Lock LED state, the native analogue of Conky's X11 keyboard
/// LED query (`output/x11.cc:1411-1431`: `XGetKeyboardControl` then `led_mask & 2`
/// for Num Lock and `led_mask & 4` for Scroll Lock).
///
/// macOS has no `XKeyboardState`. Caps Lock state is exposed through CoreGraphics
/// modifier flags (see `CapsLockSource`), but Num Lock and Scroll Lock are not in
/// `CGEventFlags`, so we read the LED elements from the HID device tree: an
/// `IOHIDManager` matching keyboards, then each device's elements on usage page
/// `kHIDPage_LEDs` with usage `kHIDUsage_LED_NumLock` / `kHIDUsage_LED_ScrollLock`.
///
/// **Privacy (the reason everything here is lazy):** opening an `IOHIDManager`
/// that matches keyboard devices triggers macOS's **Input Monitoring** TCC prompt
/// (10.15+), even for a read-only LED query like this one. So the manager is NOT
/// created at init or on the refresh tick — only on the first actual read, which
/// only happens when a config really uses `${key_num_lock}`/`${key_scroll_lock}`.
/// A config without them never prompts. If the user denies the permission, reads
/// fail closed and both indicators report "Off".
///
/// Apple keyboards have neither key, so on most Macs both read "Off" — the
/// faithful answer, not a stub. External keyboards that expose the LED report
/// their live state.
final class KeyboardLEDSource: DataSource {
    let id = "keyboard_led"

    /// True when a connected keyboard reports the LED lit. Computed on demand so
    /// the Input Monitoring prompt is tied to actual use (see the privacy note).
    var numLockOn: Bool { ledLit(usage: UInt32(kHIDUsage_LED_NumLock)) }
    var scrollLockOn: Bool { ledLit(usage: UInt32(kHIDUsage_LED_ScrollLock)) }

    /// Demand-driven — nothing to poll eagerly (and polling would trigger TCC).
    func refresh() {}

    private var manager: IOHIDManager?

    /// Create + open the HID manager on first use only.
    private func hidManager() -> IOHIDManager {
        if let manager { return manager }
        let m = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        let matching: [String: Any] = [
            kIOHIDDeviceUsagePageKey as String: kHIDPage_GenericDesktop,
            kIOHIDDeviceUsageKey as String: kHIDUsage_GD_Keyboard,
        ]
        IOHIDManagerSetDeviceMatching(m, matching as CFDictionary)
        IOHIDManagerOpen(m, IOOptionBits(kIOHIDOptionsTypeNone))   // ← TCC prompt happens here
        manager = m
        return m
    }

    /// True if any matched keyboard has the given `kHIDPage_LEDs` element set.
    private func ledLit(usage: UInt32) -> Bool {
        guard let devices = IOHIDManagerCopyDevices(hidManager()) as? Set<IOHIDDevice> else {
            return false
        }
        let elementMatch: [String: Any] = [
            kIOHIDElementUsagePageKey as String: kHIDPage_LEDs,
            kIOHIDElementUsageKey as String: usage,
        ]
        for device in devices {
            guard let elements = IOHIDDeviceCopyMatchingElements(
                device, elementMatch as CFDictionary, IOOptionBits(kIOHIDOptionsTypeNone)
            ) as? [IOHIDElement] else { continue }
            let valuePtr = UnsafeMutablePointer<Unmanaged<IOHIDValue>>.allocate(capacity: 1)
            defer { valuePtr.deallocate() }
            for element in elements {
                if IOHIDDeviceGetValue(device, element, valuePtr) == kIOReturnSuccess,
                   IOHIDValueGetIntegerValue(valuePtr.pointee.takeUnretainedValue()) != 0 {
                    return true
                }
            }
        }
        return false
    }
}
