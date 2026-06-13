// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import XCTest
@testable import Lahey

/// Window-appearance settings parsed from conkyrc `own_window_*` keys.
final class WindowConfigTests: XCTestCase {
    func testBackgroundFromColourAndArgb() {
        let config = ConfigParser.parse(
            "conky.config = { own_window_colour = '#102030', own_window_argb_value = 200 }")
        guard let bg = config.windowBackground else { return XCTFail("expected a window background") }
        XCTAssertEqual(bg.red, Double(0x10) / 255, accuracy: 0.01)
        XCTAssertEqual(bg.green, Double(0x20) / 255, accuracy: 0.01)
        XCTAssertEqual(bg.blue, Double(0x30) / 255, accuracy: 0.01)
        XCTAssertEqual(bg.alpha, 200.0 / 255, accuracy: 0.01)
    }

    func testTransparentWins() {
        let config = ConfigParser.parse(
            "conky.config = { own_window_transparent = true, own_window_colour = 'black' }")
        XCTAssertNil(config.windowBackground)   // transparent overrides a colour
    }

    func testColourWithoutArgbIsOpaque() {
        let config = ConfigParser.parse("conky.config = { own_window_colour = 'white' }")
        XCTAssertEqual(config.windowBackground?.alpha, 1)
    }

    func testNoWindowSettingsLeavesNil() {
        XCTAssertNil(ConfigParser.parse("conky.config = { update_interval = 1 }").windowBackground)
    }

    // MARK: placement (fixed vs draggable)

    private func isDraggable(_ p: Config.Placement) -> Bool {
        if case .draggable = p { return true }; return false
    }

    func testDefaultPlacementIsFixed() {
        XCTAssertFalse(isDraggable(ConfigParser.parse("conky.config = { gap_x = 10 }").placement))
    }

    func testOwnWindowTypeNormalIsDraggable() {
        XCTAssertTrue(isDraggable(ConfigParser.parse(
            "conky.config = { own_window_type = 'normal' }").placement))
        XCTAssertTrue(isDraggable(ConfigParser.parse(
            "conky.config = { own_window_type = 'utility' }").placement))
    }

    func testOwnWindowTypeDesktopIsFixed() {
        XCTAssertFalse(isDraggable(ConfigParser.parse(
            "conky.config = { own_window_type = 'desktop' }").placement))
    }

    func testWindowDraggableOverride() {
        XCTAssertTrue(isDraggable(ConfigParser.parse(
            "conky.config = { window_draggable = true }").placement))
    }

    // MARK: decoration (mac-native window chrome)

    func testDefaultDecorationIsNone() {
        XCTAssertEqual(ConfigParser.parse("conky.config = { gap_x = 1 }").decoration, .none)
    }

    func testMacWindowStyle() {
        XCTAssertEqual(ConfigParser.parse("conky.config = { mac_window_style = 'titled' }").decoration, .titled)
        XCTAssertEqual(ConfigParser.parse("conky.config = { mac_window_style = 'transparent' }").decoration,
                       .transparentTitlebar)
        XCTAssertEqual(ConfigParser.parse("conky.config = { mac_window_style = 'borderless' }").decoration, .none)
    }

    func testOwnWindowDecorationsBool() {
        XCTAssertEqual(ConfigParser.parse("conky.config = { own_window_decorations = true }").decoration, .titled)
        XCTAssertEqual(ConfigParser.parse("conky.config = { own_window_decorations = false }").decoration, .none)
    }

    func testHintsUndecorated() {
        XCTAssertEqual(ConfigParser.parse(
            "conky.config = { own_window_hints = 'undecorated,below' }").decoration, .none)
    }

    func testMacStyleWinsOverDecorationsBool() {
        // mac_window_style has the highest precedence.
        XCTAssertEqual(ConfigParser.parse(
            "conky.config = { own_window_decorations = false, mac_window_style = 'titled' }").decoration, .titled)
    }

    // MARK: traffic lights (close/min/zoom buttons)

    func testTrafficLightsDefaultPersistent() {
        XCTAssertEqual(ConfigParser.parse("conky.config = { gap_x = 1 }").trafficLights, .persistent)
    }

    func testTrafficLightsValues() {
        XCTAssertEqual(ConfigParser.parse("conky.config = { mac_traffic_lights = 'hover' }").trafficLights, .hover)
        XCTAssertEqual(ConfigParser.parse("conky.config = { mac_traffic_lights = 'none' }").trafficLights, .hidden)
        XCTAssertEqual(ConfigParser.parse("conky.config = { mac_traffic_lights = 'persistent' }").trafficLights, .persistent)
        // synonyms
        XCTAssertEqual(ConfigParser.parse("conky.config = { mac_traffic_lights = 'auto' }").trafficLights, .hover)
        XCTAssertEqual(ConfigParser.parse("conky.config = { mac_traffic_lights = 'hide' }").trafficLights, .hidden)
    }

    // MARK: desktops / Spaces presence

    func testSpacesDefaultIsAll() {
        XCTAssertEqual(ConfigParser.parse("conky.config = { gap_x = 1 }").spaces, .all)
    }

    func testSpacesValues() {
        XCTAssertEqual(ConfigParser.parse("conky.config = { mac_spaces = 'all' }").spaces, .all)
        XCTAssertEqual(ConfigParser.parse("conky.config = { mac_spaces = 'follow' }").spaces, .followActive)
        XCTAssertEqual(ConfigParser.parse("conky.config = { mac_spaces = 'pinned' }").spaces, .pinned)
        // synonyms
        XCTAssertEqual(ConfigParser.parse("conky.config = { mac_spaces = 'sticky' }").spaces, .all)
        XCTAssertEqual(ConfigParser.parse("conky.config = { mac_spaces = 'active' }").spaces, .followActive)
        XCTAssertEqual(ConfigParser.parse("conky.config = { mac_spaces = 'current' }").spaces, .pinned)
        // unknown value leaves the default
        XCTAssertEqual(ConfigParser.parse("conky.config = { mac_spaces = 'bogus' }").spaces, .all)
    }

    // MARK: app presence (Dock icon / menu-bar icon)

    func testPresenceDefaultsToNeither() {
        let config = ConfigParser.parse("conky.config = { update_interval = 1 }")
        XCTAssertFalse(config.showDockIcon)
        XCTAssertFalse(config.showMenuBarIcon)
    }

    func testRightClickMenu() {
        XCTAssertFalse(ConfigParser.parse("conky.config = { gap_x = 1 }").rightClickMenu)
        XCTAssertTrue(ConfigParser.parse("conky.config = { mac_right_click_menu = true }").rightClickMenu)
    }

    func testAllDisplays() {
        XCTAssertFalse(ConfigParser.parse("conky.config = { gap_x = 1 }").allDisplays)
        XCTAssertTrue(ConfigParser.parse("conky.config = { mac_all_displays = true }").allDisplays)
    }

    func testDockAndMenuBarIconsAreIndependent() {
        let dock = ConfigParser.parse("conky.config = { mac_dock_icon = true }")
        XCTAssertTrue(dock.showDockIcon)
        XCTAssertFalse(dock.showMenuBarIcon)

        let menubar = ConfigParser.parse("conky.config = { mac_menubar_icon = true }")
        XCTAssertFalse(menubar.showDockIcon)
        XCTAssertTrue(menubar.showMenuBarIcon)

        let both = ConfigParser.parse("conky.config = { mac_dock_icon = true, mac_menubar_icon = true }")
        XCTAssertTrue(both.showDockIcon)
        XCTAssertTrue(both.showMenuBarIcon)
    }
}
