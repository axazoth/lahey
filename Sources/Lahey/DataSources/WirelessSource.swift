// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import Foundation
import CoreWLAN

/// Wi-Fi status via the native **CoreWLAN** framework (`CWWiFiClient`) — the macOS
/// analog of Conky's Linux-only `wireless_*` objects (which read `/proc/net/wireless`
/// + the wireless-extensions ioctls). Backs `${wireless_essid}`, `${wireless_ap}`,
/// `${wireless_bitrate}`, `${wireless_channel}`, `${wireless_freq}`,
/// `${wireless_mode}`, and the link-quality family.
///
/// NOTE (macOS privacy): on Sonoma (14)+ `ssid()` / `bssid()` return `nil` unless
/// the app has **Location Services** authorization, so `wireless_essid` /
/// `wireless_ap` may be empty until the user grants it. Signal/rate/channel do not
/// require it. With Wi-Fi off or absent, everything reads empty/zero.
final class WirelessSource: DataSource {
    let id = "wireless"

    private(set) var available = false
    private(set) var essid = ""
    private(set) var bssid = ""
    private(set) var bitrateMbps = 0.0
    private(set) var rssi = 0            // dBm (negative; 0 = no signal)
    private(set) var noise = 0           // dBm
    private(set) var channel = 0
    private(set) var band = ""           // "2.4 GHz" / "5 GHz" / "6 GHz"
    private(set) var mode = ""           // Managed / Ad-Hoc / Master

    private let client = CWWiFiClient.shared()

    func refresh() {
        guard let iface = client.interface(), iface.powerOn() else {
            available = false
            essid = ""; bssid = ""; bitrateMbps = 0; rssi = 0; noise = 0; channel = 0; band = ""; mode = ""
            return
        }
        available = true
        essid = iface.ssid() ?? ""
        bssid = iface.bssid() ?? ""
        bitrateMbps = iface.transmitRate()
        rssi = iface.rssiValue()
        noise = iface.noiseMeasurement()
        mode = Self.modeName(iface.interfaceMode())
        if let ch = iface.wlanChannel() {
            channel = ch.channelNumber
            band = Self.bandName(ch.channelBand)
        } else {
            channel = 0; band = ""
        }
    }

    /// Link quality as a percentage, derived from RSSI. There is no native
    /// "quality" metric on macOS, so we use the widely-used linear mapping
    /// −100 dBm → 0 %, −50 dBm → 100 % (clamped). `0` when there's no signal.
    var linkQualityPercent: Double {
        guard available, rssi != 0 else { return 0 }
        return min(100, max(0, Double(2 * (rssi + 100))))
    }

    /// Center frequency (GHz) for the current channel, or 0 when unknown.
    var frequencyGHz: Double { Self.frequencyGHz(channel: channel, band: band) }

    // MARK: - Pure mappings (testable without hardware)

    static func modeName(_ mode: CWInterfaceMode) -> String {
        switch mode {
        case .station: return "Managed"
        case .IBSS:    return "Ad-Hoc"
        case .hostAP:  return "Master"
        case .none:    return ""
        @unknown default: return ""
        }
    }

    static func bandName(_ band: CWChannelBand) -> String {
        switch band {
        case .band2GHz: return "2.4 GHz"
        case .band5GHz: return "5 GHz"
        default:
            if #available(macOS 13.0, *), band == .band6GHz { return "6 GHz" }
            return ""
        }
    }

    /// Channel-center frequency in GHz. 2.4 GHz: ch1=2412 MHz, +5 MHz/ch (ch14=2484).
    /// 5/6 GHz: 5000 + ch×5 MHz. Returns 0 for channel 0/unknown.
    static func frequencyGHz(channel: Int, band: String) -> Double {
        guard channel > 0 else { return 0 }
        let mhz: Int
        if band.hasPrefix("2.4") {
            mhz = channel == 14 ? 2484 : 2407 + channel * 5
        } else {
            mhz = 5000 + channel * 5
        }
        return Double(mhz) / 1000
    }
}
