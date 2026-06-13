// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import AppKit

/// Owns the application lifecycle and wires the engine together: a `Config`
/// drives an `ObjectRegistry` + `TextTemplate`, an `UpdateLoop` ticks at the
/// configured interval, and each tick evaluates the template into render
/// fragments and draws them in the desktop window, which auto-fits the content.
///
/// The config is supplied at init (parsed from a conkyrc, or the built-in demo).
final class AppDelegate: NSObject, NSApplicationDelegate {
    // One window+view per display when mac_all_displays is on; otherwise a single
    // pair. One shared Engine feeds the same rendered content to every view.
    private var windows: [DesktopWindow] = []
    private var renderViews: [RenderView] = []
    private var updateLoop: UpdateLoop?
    private var engine: Engine?
    private var statusItem: NSStatusItem?
    private let config: Config
    private let identity: String   // per-config key for persisted state (window position)

    init(config: Config, identity: String = "default") {
        self.config = config
        self.identity = identity
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        engine = Engine(config: config)

        // App presence (independent of the desktop widget itself).
        if config.showDockIcon { installAppMenu() }      // ⌘Q etc. for the Dock app
        if config.showMenuBarIcon { installStatusItem() }

        let background = config.windowBackground.map(nsColor) ?? .clear
        // mac_all_displays mirrors a fixed widget onto every screen; otherwise a
        // single window on the main screen (a draggable widget is always single).
        let isFixed: Bool = { if case .fixed = config.placement { return true }; return false }()
        let screens: [NSScreen?] = (config.allDisplays && isFixed && !NSScreen.screens.isEmpty)
            ? NSScreen.screens : [nil]

        for (index, screen) in screens.enumerated() {
            let view = RenderView()
            view.defaultColor = nsColor(config.defaultColor)
            if config.rightClickMenu { view.menu = contextMenu() }
            let window = DesktopWindow(placement: Self.placement(from: config.placement),
                                       decoration: Self.decoration(from: config.decoration),
                                       trafficLights: Self.trafficLights(from: config.trafficLights),
                                       spaces: Self.spaces(from: config.spaces),
                                       persistenceKey: screens.count > 1 ? "\(identity)#\(index)" : identity,
                                       acceptsClicks: config.rightClickMenu,
                                       screen: screen,
                                       background: background)
            window.contentView = view
            renderViews.append(view)
            windows.append(window)
        }

        tick()                              // render once so the windows size before showing
        windows.forEach { $0.orderFrontDesktop() }

        let loop = UpdateLoop(interval: config.updateInterval) { [weak self] in self?.tick() }
        loop.start()
        updateLoop = loop
    }

    /// Right-click context menu for the widget: a header plus Quit.
    private func contextMenu() -> NSMenu {
        let menu = NSMenu()
        let header = NSMenuItem(title: "Lahey \(LaheyVersion)", action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Lahey", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")
        return menu
    }

    /// A menu-bar (status-bar) item with a gauge glyph and a Quit menu.
    private func installStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.image = NSImage(systemSymbolName: "gauge.medium", accessibilityDescription: "Lahey")
        item.button?.image?.isTemplate = true
        if item.button?.image == nil { item.button?.title = "Lahey" }   // glyph fallback
        let menu = NSMenu()
        let header = NSMenuItem(title: "Lahey \(LaheyVersion)", action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Lahey", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        item.menu = menu
        statusItem = item
    }

    /// A minimal main menu so a Dock-present app has a working ⌘Q / app menu.
    private func installAppMenu() {
        let mainMenu = NSMenu()
        let appItem = NSMenuItem()
        mainMenu.addItem(appItem)
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "About Lahey", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quit Lahey", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        NSApp.mainMenu = mainMenu
    }

    /// One update: refresh data sources + evaluate the template once, then draw the
    /// same content into every display's view and fit each window.
    private func tick() {
        guard let engine else { return }
        let fragments = engine.tick()
        for (view, window) in zip(renderViews, windows) {
            view.fragments = fragments
            window.fitContent(view.contentSize())
        }
    }

    /// Map the config's placement onto the window's placement type.
    private static func placement(from config: Config.Placement) -> DesktopWindow.Placement {
        switch config {
        case let .fixed(alignment, gap):
            let mapped: DesktopWindow.Alignment
            switch alignment {
            case .topLeft: mapped = .topLeft
            case .topRight: mapped = .topRight
            case .bottomLeft: mapped = .bottomLeft
            case .bottomRight: mapped = .bottomRight
            case .center: mapped = .center
            }
            return .fixed(alignment: mapped, gap: .init(x: CGFloat(gap.x), y: CGFloat(gap.y)))
        case let .draggable(gap):
            return .draggable(gap: .init(x: CGFloat(gap.x), y: CGFloat(gap.y)))
        }
    }

    /// Map the config's decoration onto the window's decoration type.
    private static func decoration(from config: Config.Decoration) -> DesktopWindow.Decoration {
        switch config {
        case .none:                return .none
        case .titled:              return .titled
        case .transparentTitlebar: return .transparentTitlebar
        }
    }

    /// Map the config's traffic-light behavior onto the window's.
    private static func trafficLights(from config: Config.TrafficLights) -> DesktopWindow.TrafficLights {
        switch config {
        case .persistent: return .persistent
        case .hover:      return .hover
        case .hidden:     return .hidden
        }
    }

    /// Map the config's desktop (Spaces) presence onto the window's.
    private static func spaces(from config: Config.SpacesBehavior) -> DesktopWindow.Spaces {
        switch config {
        case .all:          return .all
        case .followActive: return .followActive
        case .pinned:       return .pinned
        }
    }
}
