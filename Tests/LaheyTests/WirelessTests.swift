// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import XCTest
import CoreWLAN
@testable import Lahey

/// `${wireless_*}` — CoreWLAN-backed. The hardware-independent mappings are tested
/// directly; live values depend on the machine's Wi-Fi state.
final class WirelessTests: XCTestCase {

    func testFrequencyFromChannel() {
        // 2.4 GHz: ch1 = 2.412, ch6 = 2.437, ch14 = 2.484 (special).
        XCTAssertEqual(WirelessSource.frequencyGHz(channel: 1, band: "2.4 GHz"), 2.412, accuracy: 0.0005)
        XCTAssertEqual(WirelessSource.frequencyGHz(channel: 6, band: "2.4 GHz"), 2.437, accuracy: 0.0005)
        XCTAssertEqual(WirelessSource.frequencyGHz(channel: 14, band: "2.4 GHz"), 2.484, accuracy: 0.0005)
        // 5 GHz: ch161 = 5.805 (5000 + 161*5).
        XCTAssertEqual(WirelessSource.frequencyGHz(channel: 161, band: "5 GHz"), 5.805, accuracy: 0.0005)
        XCTAssertEqual(WirelessSource.frequencyGHz(channel: 0, band: "5 GHz"), 0)
    }

    func testModeNames() {
        XCTAssertEqual(WirelessSource.modeName(.station), "Managed")
        XCTAssertEqual(WirelessSource.modeName(.IBSS), "Ad-Hoc")
        XCTAssertEqual(WirelessSource.modeName(.hostAP), "Master")
        XCTAssertEqual(WirelessSource.modeName(.none), "")
    }

    func testBandNames() {
        XCTAssertEqual(WirelessSource.bandName(.band2GHz), "2.4 GHz")
        XCTAssertEqual(WirelessSource.bandName(.band5GHz), "5 GHz")
    }

    /// link_qual_max is the fixed denominator; link_qual / _perc track RSSI.
    func testObjectsRegisteredAndStable() {
        var config = Config()
        config.text = "${wireless_link_qual_max}|${wireless_mode}|${wireless_essid}"
        let out = renderPlainText(Engine(config: config).tick())
        let parts = out.split(separator: "|", omittingEmptySubsequences: false)
        XCTAssertEqual(parts.first, "100")   // link_qual_max is always 100
    }

    /// refresh() must never crash regardless of Wi-Fi state (off / absent / no perm).
    func testRefreshDoesNotCrash() {
        let src = WirelessSource()
        src.refresh()
        XCTAssertGreaterThanOrEqual(src.linkQualityPercent, 0)
        XCTAssertLessThanOrEqual(src.linkQualityPercent, 100)
    }
}
