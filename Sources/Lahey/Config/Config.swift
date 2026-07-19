// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import Foundation

/// The parsed, typed configuration that drives a running instance — the native
/// analog of Conky's `conky.config` table plus the `conky.text` template.
///
/// SCAFFOLD: a minimal shape. The full set of Conky settings is large; see
/// `../conky/doc/config_settings.yaml` for the authoritative list. Fields are
/// added as objects/settings are ported (Phase 2+).
///
/// Source format(s) are an open decision — `docs/decisions/0002-config-compat.md`
/// (drop-in conkyrc/Lua vs a native style vs both). This model is the common
/// target that any parser front-end produces.
struct Config {
    /// Seconds between update ticks (Conky `update_interval`).
    var updateInterval: TimeInterval = 1.0

    /// Window placement / behavior.
    var placement: Placement = .fixed(alignment: .topRight, gap: .init(x: 20, y: 20))

    /// The raw `conky.text` template, evaluated each tick by `TextTemplate`.
    var text: String = ""

    /// Default text color (Conky `default_color`); `${color}` with no arg resets here.
    var defaultColor: Color = Color(1, 1, 1)

    /// Palette slots for `${color0}`…`${color9}` (Conky `colorN`); nil = unset.
    var colors: [Color?] = Array(repeating: nil, count: 10)

    /// Reusable text templates `${template0}`…`${template9}` (Conky `templateN`):
    /// each body may contain `\1`…`\9` placeholders filled by the invocation's
    /// arguments. Empty = unset. See `../conky/src/content/template.cc`.
    var templates: [String] = Array(repeating: "", count: 10)

    /// Font palette `${font0}`…`${font9}` (Conky `font_templateN`): each is a
    /// font spec string applied by the matching `${fontN}` object. Empty = unset
    /// (the object then resets to the default font, matching an empty template).
    var fontTemplates: [String] = Array(repeating: "", count: 10)

    /// Window background (Conky `own_window_colour` + `own_window_argb_value` /
    /// `own_window_transparent`). `nil` = fully transparent (glyphs only, the
    /// default desktop-widget look). Otherwise a color whose alpha is the ARGB value.
    var windowBackground: Color?

    /// Mac-native window decoration. `.none` is the Conky-native borderless widget;
    /// the others add a real title bar so the window can be moved/managed like an
    /// app window. Only meaningful with `.draggable` placement — a `.fixed` desktop
    /// widget is always borderless and click-through.
    var decoration: Decoration = .none

    /// Which desktops (Mission Control Spaces) the widget appears on. `.all` shows
    /// it on every desktop simultaneously (Conky's "sticky" hint; the default);
    /// `.followActive` keeps it on exactly one Space, hopping to whichever becomes
    /// active; `.pinned` leaves it on the desktop where it was launched. Set via
    /// `mac_spaces` (`all` / `follow` / `pinned`); `own_window_hints` containing
    /// `sticky` also selects `.all` for conkyrc compatibility.
    var spaces: SpacesBehavior = .all

    /// Traffic-light (close/min/zoom) behavior on a decorated draggable window.
    /// `.persistent` always shows them; `.hover` fades them in only on mouse-over
    /// (a cleaner minimal widget); `.hidden` removes them (the title bar still
    /// provides a drag handle). Ignored for a borderless (`.none` decoration)
    /// window, which has no buttons but is still draggable by its background.
    var trafficLights: TrafficLights = .persistent

    /// Show a Dock icon (a normal app presence, with an app menu / ⌘Q). Default
    /// `false` — Lahey runs as a desktop agent. Set via `mac_dock_icon`.
    var showDockIcon = false

    /// Show a menu-bar (status-bar) icon with a Quit menu. Default `false`.
    /// Independent of the Dock icon — enable either, both, or neither. Set via
    /// `mac_menubar_icon`.
    var showMenuBarIcon = false

    /// Lua scripts to load at startup (Conky `lua_load`), space-separated paths.
    /// Each may define `conky_<name>` functions called by `${lua name …}`.
    var luaLoad: [String] = []

    /// Mirror the widget onto every connected display (one window per screen),
    /// from a single instance. Set via `mac_all_displays`. Only applies to fixed
    /// placement — a draggable widget is a single user-positioned window.
    var allDisplays = false

    /// Add a right-click context menu (with Quit) to the widget. Set via
    /// `mac_right_click_menu`. Note: on an otherwise click-through `.fixed` widget,
    /// enabling this makes the widget capture mouse clicks (so the right-click is
    /// received) — it's no longer transparent to clicks behind it.
    var rightClickMenu = false

    // Re-exported so callers don't reach into AppKit types for plain config.
    enum Alignment { case topLeft, topRight, bottomLeft, bottomRight, center }
    struct Gap { var x: Double; var y: Double }
    enum Placement {
        /// Conky-native: pinned to `alignment` + `gap`, non-interactive.
        case fixed(alignment: Alignment, gap: Gap)
        /// User-draggable: positioned by the user (XRG-style); `gap` is the initial
        /// top-left inset before the user drags it (or a saved position is restored).
        case draggable(gap: Gap)
    }
    /// Native window-chrome styles exposed to the conkyrc.
    enum Decoration: Equatable {
        case none                 // borderless (Conky-native)
        case titled               // standard mac title bar
        case transparentTitlebar  // titled, content flows under a transparent bar
    }
    /// Traffic-light button behavior on a decorated window.
    enum TrafficLights: Equatable {
        case persistent  // always visible (standard)
        case hover       // fade in on mouse-over, transparent otherwise
        case hidden      // removed (title bar still drags)
    }
    /// Desktop (Spaces) presence for the widget.
    enum SpacesBehavior: Equatable {
        case all           // visible on every desktop (sticky)
        case followActive  // one Space at a time, follows the active desktop
        case pinned        // stays on the desktop it was launched on
    }
}

extension Config {
    /// SLICE 1–3 demo: a live CPU / memory / uptime / load / clock widget.
    /// Replaced by real config loading later (ADR-0002).
    static var demo: Config {
        var config = Config()
        config.updateInterval = 1.0
        config.placement = .fixed(alignment: .topRight, gap: .init(x: 20, y: 20))
        config.spaces = .pinned   // stay on the launch desktop; don't overlay full-screen apps
        config.text = """
        ${color #88ccff}Lahey${color}${alignr}${color #667788}macOS native${color}
        CPU ${color orange}${cpu}%${color} ${cpubar} ${cpugraph} ${cpugauge}
        MEM ${color #44ddaa}${memperc}%${color} ${membar} ${memgraph} ${memgauge}
           ${color #8899aa}TOTAL${color}  ${memusedcached} / ${memtotal}
           ${color #8899aa}USED${color}   ${memused}
           ${color #8899aa}CACHE${color}  ${memcached}
        up ${uptime_short}   load ${loadavg}
        ${color #99aabb}${time %a %b %e  %H:%M:%S}${color}
        """
        return config
    }
}
