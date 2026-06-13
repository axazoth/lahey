// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import CoreAudio

// Audio volume data source via CoreAudio HAL.
// Conky's mixer objects (mixer.cc:59–151) use OSS /dev/mixer ioctls (Linux-only;
// guarded by #if defined(__linux__) at mixer.cc:39–47). We remap to
// kAudioDevicePropertyVolumeScalar on the default output device:
// Float32 in [0.0, 1.0] × 100 → Conky's 0–100 integer scale.
//
// Parity-matrix §audio-mixer: element 0 = master, 1 = left, 2 = right.
// Named device arg (Conky "Vol") is ignored in v1 — always default output device.
// Per-channel fallback: if the device has no per-channel control (e.g. mono or
// combined master-only), leftVolume/rightVolume mirror masterVolume.

final class MixerSource: DataSource {
    let id = "mixer"

    /// Volume in 0–100 range, matching Conky's mixer.cc:94–121 output scale.
    private(set) var masterVolume: Float = 0
    private(set) var leftVolume:   Float = 0
    private(set) var rightVolume:  Float = 0

    /// True if the default output device is muted. Conky's `mixer_is_mute`
    /// (mixer.cc:103) is `!mixer_get(i)`, i.e. volume == 0 under OSS. macOS has a
    /// real mute flag independent of volume, so we read kAudioDevicePropertyMute
    /// (parity-matrix §conditionals: 0 = unmuted, 1 = muted) and fall back to
    /// Conky's volume==0 semantics when the device exposes no mute control.
    private(set) var isMuted: Bool = false

    init() { refresh() }

    func refresh() {
        guard let deviceID = defaultOutputDevice() else { return }
        let master = readVolume(deviceID, element: kAudioObjectPropertyElementMain) ?? 0
        masterVolume = master
        leftVolume   = readVolume(deviceID, element: 1) ?? master
        rightVolume  = readVolume(deviceID, element: 2) ?? master
        isMuted      = readMute(deviceID) ?? (master == 0)
    }

    private func defaultOutputDevice() -> AudioDeviceID? {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope:    kAudioObjectPropertyScopeGlobal,
            mElement:  kAudioObjectPropertyElementMain
        )
        var deviceID = AudioDeviceID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        let err = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &deviceID
        )
        guard err == noErr, deviceID != AudioDeviceID(kAudioObjectUnknown) else { return nil }
        return deviceID
    }

    /// Returns volume × 100 for `element`, or nil if the property is absent.
    private func readVolume(_ deviceID: AudioDeviceID,
                            element: AudioObjectPropertyElement) -> Float? {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyVolumeScalar,
            mScope:    kAudioDevicePropertyScopeOutput,
            mElement:  element
        )
        guard AudioObjectHasProperty(deviceID, &addr) else { return nil }
        var value = Float32(0)
        var size = UInt32(MemoryLayout<Float32>.size)
        let err = AudioObjectGetPropertyData(deviceID, &addr, 0, nil, &size, &value)
        guard err == noErr else { return nil }
        return Float(value) * 100
    }

    /// Returns true/false for the device's mute state, or nil if the device has
    /// no mute control (caller then falls back to Conky's volume==0 semantics).
    private func readMute(_ deviceID: AudioDeviceID) -> Bool? {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope:    kAudioDevicePropertyScopeOutput,
            mElement:  kAudioObjectPropertyElementMain
        )
        guard AudioObjectHasProperty(deviceID, &addr) else { return nil }
        var value = UInt32(0)
        var size = UInt32(MemoryLayout<UInt32>.size)
        let err = AudioObjectGetPropertyData(deviceID, &addr, 0, nil, &size, &value)
        guard err == noErr else { return nil }
        return value != 0
    }
}
