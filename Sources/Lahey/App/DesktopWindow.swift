// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import AppKit

/// The window that hosts the rendered output.
///
/// This is the native replacement for Conky's X11 "override-redirect, pinned to
/// the desktop" window — the layer that previously forced XQuartz on macOS.
///
/// Two placement modes:
///   - `.fixed`      — Conky-style absolute alignment + gap; always a borderless,
///                     click-through desktop widget (decoration is ignored).
///   - `.draggable`  — user-movable; honors the mac-native `Decoration` (borderless,
///                     a standard title bar, or a transparent title bar).
final class DesktopWindow: NSWindow {

    enum Alignment { case topLeft, topRight, bottomLeft, bottomRight, center }
    struct Gap { var x: CGFloat; var y: CGFloat }

    /// Mac-native window-chrome styles (mirrors `Config.Decoration`).
    enum Decoration { case none, titled, transparentTitlebar }

    enum Placement {
        /// Conky-style: pinned to an edge with a gap; ignores mouse events.
        case fixed(alignment: Alignment, gap: Gap)
        /// XRG-style: user can drag it; frame persists across launches. The gap is
        /// the initial top-left inset (from `gap_x`/`gap_y`) before any drag.
        case draggable(gap: Gap)
    }

    /// Traffic-light (close/min/zoom) behavior (mirrors `Config.TrafficLights`).
    enum TrafficLights { case persistent, hover, hidden }

    /// Desktop (Spaces) presence (mirrors `Config.SpacesBehavior`).
    enum Spaces { case all, followActive, pinned }

    private let placement: Placement
    private let decoration: Decoration
    private let trafficLights: TrafficLights
    private let spaces: Spaces
    private let persistenceKey: String
    private let acceptsClicks: Bool   // a right-click menu needs the widget to receive clicks
    private let placementScreen: NSScreen?   // screen to pin a fixed widget to (nil = main)
    private let background: NSColor

    init(placement: Placement, decoration: Decoration = .none,
         trafficLights: TrafficLights = .persistent, spaces: Spaces = .all,
         persistenceKey: String = "default", acceptsClicks: Bool = false,
         screen: NSScreen? = nil, background: NSColor = .clear) {
        self.placement = placement
        self.decoration = decoration
        self.trafficLights = trafficLights
        self.spaces = spaces
        self.persistenceKey = persistenceKey
        self.acceptsClicks = acceptsClicks
        self.placementScreen = screen
        self.background = background
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 320, height: 200),
            styleMask: Self.styleMask(placement: placement, decoration: decoration),
            backing: .buffered,
            defer: false
        )
        configureForDesktop()
        applyTrafficLights()
    }

    /// The three standard window buttons, if this window has them.
    private var trafficLightButtons: [NSButton] {
        [.closeButton, .miniaturizeButton, .zoomButton].compactMap { standardWindowButton($0) }
    }

    /// Apply the configured traffic-light behavior. Only decorated windows have
    /// buttons; for a borderless widget this is a no-op.
    private func applyTrafficLights() {
        guard isDecorated else { return }
        switch trafficLights {
        case .persistent:
            break
        case .hidden:
            trafficLightButtons.forEach { $0.isHidden = true }
        case .hover:
            // Start hidden (transparent); a tracking area added once the content
            // view exists (orderFrontDesktop) fades them in on mouse-over.
            trafficLightButtons.forEach { $0.alphaValue = 0 }
        }
    }

    /// Track the mouse over the whole window so `.hover` traffic lights can fade
    /// in/out. `.inVisibleRect` keeps the area sized to the (per-tick-resized) view.
    private func setupHoverTrackingIfNeeded() {
        guard isDecorated, trafficLights == .hover, let view = contentView else { return }
        for area in view.trackingAreas where area.owner === self { view.removeTrackingArea(area) }
        view.addTrackingArea(NSTrackingArea(
            rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self, userInfo: nil))
    }

    private func fadeTrafficLights(toVisible visible: Bool) {
        guard trafficLights == .hover else { return }
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.15
            trafficLightButtons.forEach { $0.animator().alphaValue = visible ? 1 : 0 }
        }
    }

    override func mouseEntered(with event: NSEvent) { fadeTrafficLights(toVisible: true) }
    override func mouseExited(with event: NSEvent) { fadeTrafficLights(toVisible: false) }

    /// Under `.fullSizeContentView` (the transparent-titlebar style) the content
    /// view can sit *above* the titlebar container, burying the traffic-light
    /// buttons so they're invisible and unclickable. Re-sink the content view to
    /// the bottom of the theme-frame subview order so the buttons stay reachable.
    /// `sortSubviews` reorders in place (no remove/re-add → the content view and
    /// its constraints survive). See the technical-library note
    /// `programming/appkit-window-chrome-gotchas` (Gotcha 1). Only the transparent
    /// style spans the titlebar, so this is a no-op for every other window.
    private func sinkContentBelowTitlebar() {
        guard case .transparentTitlebar = decoration,
              let content = contentView, let themeFrame = content.superview else { return }
        let contentPtr = Unmanaged.passUnretained(content).toOpaque()
        themeFrame.sortSubviews({ a, b, ctx in
            guard let ctx else { return .orderedSame }
            let content = Unmanaged<NSView>.fromOpaque(ctx).takeUnretainedValue()
            if a === content { return .orderedAscending }   // content first = bottom
            if b === content { return .orderedDescending }
            return .orderedSame
        }, context: contentPtr)
    }

    /// A `.fixed` desktop widget is always borderless; a `.draggable` window honors
    /// the requested decoration.
    private static func styleMask(placement: Placement, decoration: Decoration) -> NSWindow.StyleMask {
        if case .fixed = placement { return [.borderless] }
        switch decoration {
        case .none:                return [.borderless]
        case .titled:              return [.titled, .closable, .miniaturizable]
        case .transparentTitlebar: return [.titled, .closable, .miniaturizable, .fullSizeContentView]
        }
    }

    /// True when the active chrome includes a real title bar.
    private var isDecorated: Bool { styleMask.contains(.titled) }

    /// Make this behave like a desktop widget (or, when decorated and draggable, a
    /// lightweight floating window): translucent background, present on every Space.
    private func configureForDesktop() {
        isOpaque = false
        backgroundColor = background
        hasShadow = isDecorated                     // bare widgets cast no shadow

        if case .transparentTitlebar = decoration, !isFixed {
            titlebarAppearsTransparent = true
            titleVisibility = .hidden
        } else if isDecorated {
            title = "Lahey"
        }

        switch placement {
        case .fixed:
            // Window level interacts with Spaces. The wallpaper level
            // (`kCGDesktopWindowLevel`) is composited onto the active Space and
            // ignores `collectionBehavior` (so everything follows + clicks go to
            // Finder). But *below-normal* levels are also treated as "auxiliary" and
            // float to the active Space. Per-Space membership is only honored for
            // "managed" windows at normal level. So: `.all` sits just below normal
            // (on every Space via canJoinAllSpaces, behind your apps); `follow`/
            // `pinned` sit at normal level (managed → their Space membership sticks),
            // sent to the back so they still start behind other windows.
            // Normal level for all modes: Spaces membership (incl. canJoinAllSpaces)
            // is only honored for "managed" windows at normal level — below that they
            // become auxiliary and the flags are ignored.
            level = .normal
            collectionBehavior = spacesBehavior.union(.ignoresCycle)
            // Click-through by default; a right-click menu requires catching clicks.
            ignoresMouseEvents = !acceptsClicks
            isMovableByWindowBackground = false
        case .draggable:
            // Reachable floating widget; a bare window drags by its body, a titled
            // one by its bar.
            level = isDecorated ? .normal : .floating
            collectionBehavior = spacesBehavior
            ignoresMouseEvents = false
            isMovableByWindowBackground = !isDecorated
            // Remember where the user drags it (origin persisted across launches).
            NotificationCenter.default.addObserver(
                self, selector: #selector(windowDidMove(_:)),
                name: NSWindow.didMoveNotification, object: self)
        }

        // Re-assert placement when the active Space changes. `.followActive` needs
        // a nudge (.moveToActiveSpace only takes effect on (re-)order, so hop on
        // every switch); a fixed `.all` widget needs re-sinking, because returning
        // to a Space re-raises a canJoinAllSpaces window above the windows that
        // were above it. See `observesActiveSpaceChanges` / `activeSpaceChanged`.
        if observesActiveSpaceChanges {
            NSWorkspace.shared.notificationCenter.addObserver(
                self, selector: #selector(activeSpaceChanged(_:)),
                name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
        }
    }

    /// Collection behavior per desktop presence (only honored off the desktop
    /// window level — see the `.fixed` level note). `.all` joins every Space;
    /// `.followActive` moves to the active Space (plus a manual re-order on Space
    /// change); `.pinned` gets no Spaces flag, so it stays where it was created.
    /// `.stationary` is intentionally NOT used: combined with anything other than a
    /// genuinely all-Spaces window it reads as "follow the active desktop".
    private var spacesBehavior: NSWindow.CollectionBehavior {
        switch spaces {
        case .all:          return [.canJoinAllSpaces]   // no .stationary — it pins to one Space
        case .followActive: return [.moveToActiveSpace]
        case .pinned:       return []
        }
    }

    /// Emit the resolved Spaces/level config to stderr when `LAHEY_DEBUG` is set,
    /// so the behavior actually applied to the window can be confirmed.
    private func debugLogSpaces() {
        guard ProcessInfo.processInfo.environment["LAHEY_DEBUG"] != nil else { return }
        let msg = "lahey[\(persistenceKey)]: spaces=\(spaces) level=\(level.rawValue) "
            + "collectionBehavior=\(collectionBehavior.rawValue) canBecomeKey=\(canBecomeKey)\n"
        FileHandle.standardError.write(Data(msg.utf8))
    }

    /// Re-assert placement on a Space change. `.followActive`: pull the managed
    /// window onto the now-active Space (`orderFrontRegardless` relocates it without
    /// activating the app), then sink a fixed widget back behind the user's windows.
    /// `.all`: the window is already on every Space, so just re-sink a fixed widget —
    /// returning to a Space otherwise re-raises a canJoinAllSpaces window above what
    /// was above it. No `orderFrontRegardless` for `.all`: it would needlessly raise
    /// (then lower) the widget, a visible flicker.
    @objc private func activeSpaceChanged(_ note: Notification) {
        switch spaces {
        case .followActive:
            orderFrontRegardless()
            if isFixed { orderBack(nil) }
        case .all:
            if isFixed { orderBack(nil) }
        case .pinned:
            break
        }
    }

    private var isFixed: Bool { if case .fixed = placement { return true }; return false }

    /// Whether the window must re-assert its placement when the active Space
    /// changes. `.followActive` (any placement) relocates onto the new Space; a
    /// fixed `.all` widget re-sinks to the back — without this, a canJoinAllSpaces
    /// widget creeps above other windows after a Space round-trip. A draggable
    /// window is user-facing and is never sunk. Driven by `configureForDesktop`;
    /// asserted in `DesktopWindowTests`.
    var observesActiveSpaceChanges: Bool {
        spaces == .followActive || (isFixed && spaces == .all)
    }

    /// Place per the configured mode and show without stealing focus. A fixed
    /// widget is ordered behind everything (Conky-native); a draggable one is
    /// ordered front so the user can actually reach and move it.
    func orderFrontDesktop() {
        applyPlacement()
        setupHoverTrackingIfNeeded()   // contentView exists by now
        sinkContentBelowTitlebar()     // keep traffic lights clickable (transparent style)
        debugLogSpaces()
        switch placement {
        case .fixed:     orderBack(nil)
        case .draggable: orderFront(nil)
        }
    }

    /// Resize to fit the rendered content and re-pin to the configured edge.
    /// In fixed mode the window grows from its anchor (Conky behavior); in
    /// draggable mode it keeps the user's origin and only changes size.
    private var lastContentSize: NSSize?

    func fitContent(_ size: NSSize) {
        // Only touch the window when the rendered size actually changes. Most ticks
        // it doesn't (e.g. a clock re-renders at the same width), and manipulating a
        // window's frame yanks it onto the *active* Space if it currently lives on
        // another one — which made every widget appear to follow the desktop. Leaving
        // an unchanged window alone keeps it on its Space (and is lighter per tick).
        guard size != lastContentSize else { return }
        lastContentSize = size
        switch placement {
        case .fixed:
            setContentSize(size)
            applyPlacement()
        case .draggable:
            let origin = frame.origin
            setContentSize(size)
            setFrameOrigin(origin)
        }
        sinkContentBelowTitlebar()   // resizing can re-raise the content view
    }

    private func applyPlacement() {
        guard let screen = placementScreen ?? NSScreen.main else { return }
        let area = screen.visibleFrame
        switch placement {
        case let .fixed(alignment, gap):
            let size = frame.size
            var origin = NSPoint(x: area.minX + gap.x, y: area.minY + gap.y)
            switch alignment {
            case .topLeft:     origin = NSPoint(x: area.minX + gap.x, y: area.maxY - size.height - gap.y)
            case .topRight:    origin = NSPoint(x: area.maxX - size.width - gap.x, y: area.maxY - size.height - gap.y)
            case .bottomLeft:  origin = NSPoint(x: area.minX + gap.x, y: area.minY + gap.y)
            case .bottomRight: origin = NSPoint(x: area.maxX - size.width - gap.x, y: area.minY + gap.y)
            case .center:      origin = NSPoint(x: area.midX - size.width / 2, y: area.midY - size.height / 2)
            }
            setFrameOrigin(origin)
        case let .draggable(gap):
            // Restore the user's last position (so a dragged window stays put across
            // launches); else start at the configured gap inset from the top-left.
            // Only the origin is set — size is driven by content via fitContent().
            if let saved = savedOrigin(), area.contains(saved) {
                setFrameOrigin(saved)
            } else {
                setFrameOrigin(NSPoint(x: area.minX + gap.x, y: area.maxY - frame.height - gap.y))
            }
        }
    }

    // MARK: Draggable-frame persistence

    /// Scoped to the config's identity so one-instance-per-config widgets each
    /// remember their own position instead of clobbering a single shared key.
    private var originDefaultsKey: String { "lahey.windowOrigin.\(persistenceKey)" }

    private func savedOrigin() -> NSPoint? {
        guard let s = UserDefaults.standard.string(forKey: originDefaultsKey) else { return nil }
        let p = NSPointFromString(s)
        return p == .zero ? nil : p
    }

    /// Persist the current origin after the user drags the window.
    @objc private func windowDidMove(_ note: Notification) {
        UserDefaults.standard.set(NSStringFromPoint(frame.origin), forKey: originDefaultsKey)
    }

    // Must be able to become key/main, otherwise macOS treats the window as an
    // *auxiliary* window (like a tooltip/panel) and floats it onto the active Space,
    // ignoring collectionBehavior — which broke `mac_spaces` entirely. Being key-
    // *capable* doesn't steal focus on its own: a fixed widget is only ever
    // `orderBack`'d (never `makeKey`'d) and the app is an agent, so launch never
    // activates it; focus only moves if the user actually clicks an interactive
    // (right-click-menu) widget.
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}
