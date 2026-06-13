// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import Foundation

/// `${wireless_*}` objects, backed by `WirelessSource` (CoreWLAN). The Conky
/// originals are Linux-only; these are the native macOS equivalents. The `(net)`
/// argument Conky accepts is ignored — macOS exposes a single default Wi-Fi
/// interface via `CWWiFiClient`.
struct WirelessObject: LaheyObject {
    enum Field { case essid, ap, bitrate, channel, freq, mode, linkQual, linkQualMax, linkQualPerc }
    static let name = "wireless_essid"
    let source: WirelessSource
    let field: Field

    func evaluate(_ context: ObjectContext) -> ObjectValue {
        switch field {
        case .essid:        return .text(source.essid)
        case .ap:           return .text(source.bssid)
        case .bitrate:      return .text(source.bitrateMbps > 0 ? "\(Int(source.bitrateMbps)) Mb/s" : "")
        case .channel:      return .text(source.channel > 0 ? String(source.channel) : "")
        case .freq:         return .text(source.frequencyGHz > 0 ? String(format: "%.3f GHz", source.frequencyGHz) : "")
        case .mode:         return .text(source.mode)
        case .linkQual:     return .text(String(Int(source.linkQualityPercent)))
        case .linkQualMax:  return .text("100")
        case .linkQualPerc: return .text("\(Int(source.linkQualityPercent))%")
        }
    }
}

/// `${wireless_link_bar}` — link quality as a bar (0…1 of `linkQualityPercent`).
struct WirelessLinkBarObject: LaheyObject {
    static let name = "wireless_link_bar"
    let source: WirelessSource
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        .bar(fraction: source.linkQualityPercent / 100)
    }
}
