# Lahey

**Lahey: desktop supervisor** — the Swift-native [Conky](https://github.com/brndnmtthws/conky) port for macOS. **No XQuartz required.**

![Jim Lahey, Studio Ghibli style, watching over the park](docs/assets/lahey-ghibli.jpg)

*Conky is the puppet from Trailer Park Boys; **Lahey** is the park supervisor — the one who watches over everything. A fitting name for a system monitor.*

A **truly macOS-native port of [Conky](https://github.com/brndnmtthws/conky)** — the
beloved lightweight, infinitely-configurable desktop system monitor — rebuilt on
**Swift + AppKit** so it runs **natively on macOS with no compatibility layers**.

> **Hard constraint:** the shipped build must run locally and natively on macOS.
> **No XQuartz. No X11. No Rosetta.** Drawing is done with native AppKit /
> Core Graphics / Core Text against a desktop-level `NSWindow`.

## Why

Conky is the gold standard for an at-a-glance, scriptable desktop HUD on Linux,
but on macOS it has historically depended on X11 (XQuartz) to draw — which is
exactly the heavyweight, non-native compatibility layer we refuse to ship.
[XRG](https://gaucho.software/xrg/) shows that rich, native system monitoring on
macOS is very achievable (native sensors, draggable windows), but it lacks
Conky's defining strength: a fully **extensible, config-driven object/text
model** with 300+ built-in objects and Lua scripting.

This project aims to give macOS the best of both: **Conky's extensibility and
config compatibility, delivered as a first-class native Cocoa app.**

This is part of a broader personal effort to build accessible, high-quality
open tooling for everyone — making a genuinely powerful, customizable system
monitor available to macOS users without forcing them through legacy
compatibility layers.

## Goals (high level)

- **Feature parity with Conky** as far as practical — port the object model,
  text/bar/graph/gauge rendering, and as many of the 300+ built-in objects as
  the platform allows.
- **Config compatibility** — aim to run existing `conkyrc` (`conky.config{}` +
  `conky.text` + Lua) files, *and* offer an optional more convenient native
  config style. (Exact scope is a tracked decision — see
  `docs/decisions/0002-config-compat.md`.)
- **Stay lightweight.** Conky's reputation is built on a tiny footprint. Moving
  off C++ to Swift must not measurably regress idle CPU / memory. This is a
  **gating performance question**, not an afterthought — see
  `docs/decisions/0001-impl-strategy.md`.
- **Native window behavior** — support both Conky-style **fixed coordinates** and
  XRG-style **draggable windows**, selectable per config.
- **Native data sources** — CPU, memory, network, disk, battery, therm/sensors,
  GPU, processes via `sysctl` / `host_statistics` / IOKit / Mach / Network.framework,
  borrowing techniques from XRG's data miners.

## Status

✅ **Working build — full portable parity, plus native macOS extensions.** Lahey
natively renders real configs (including the upstream `conky.conf`). **231 objects**
are ported across **25 native data sources** (sysctl / Mach / `host_statistics` /
IOKit / CoreAudio / getifaddrs / statfs / utmpx / SCDynamicStore / private CGS /
**CoreWLAN** / **now-playing** / **embedded Lua**), with **400 tests** green. Beyond
the Conky-portable core, Lahey adds macOS-native **Wi-Fi** (`wireless_*` via
CoreWLAN), **now-playing** (`mpd_*` mapped to Music / Spotify / VLC), and **Lua
scripting** (`${lua}` / `lua_load`). The 15 remaining Conky objects are Linux-only
`/proc` fields or features with no faithful native analog (tracked in `PROGRESS.md`).
No XQuartz, X11, or Rosetta — anywhere. See `HANDOFF.md` for the live state.

![Lahey running the default config — CPU/MEM bars, graphs and gauges, memory totals, uptime, load average, and a clock](examples/screenshots/lahey.png)

*The default config (`examples/lahey.conf`) on a real macOS desktop. More configs
— draggable windows, decoration styles, Spaces/multi-display variants — are in
[`examples/`](examples/README.md), each ready to `swift run lahey examples/<name>.conf`.*

## Building & running

```sh
brew install lua        # build prerequisite for the ${lua} scripting feature
                        # (matches Conky, which also requires system Lua)
swift run lahey                         # uses ~/.laheyrc (or ~/.conkyrc), else a demo
swift run lahey examples/lahey.conf     # a specific config
swift run lahey examples/lahey.conf --print   # render one frame to the terminal
```

**Multiple widgets at once.** Lahey has no single-instance lock — run the binary
once per config and you get one window each (each remembers its own dragged
position, keyed by config path). `./scripts/lahey-menu.sh` lists every example +
variant config and opens them individually (`lahey-menu.sh <number|name>`) or all
at once (`lahey-menu.sh all`); quit them with `killall lahey`. `examples/variants/`
has ready-made configs demonstrating each `mac_spaces` and window-decoration option.

## Configuration

Lahey reads the **conkyrc grammar** — the static `lahey.config { … }` settings
table plus a `lahey.text [[ … ]]` template (the classic `conky.config` /
`conky.text` names and `~/.conkyrc` are accepted too, for drop-in use). Config
search order: `~/.laheyrc`, `~/.config/lahey/lahey.conf`, `~/.lahey/lahey.conf`,
then `~/.conkyrc`, `~/.config/conky/conky.conf`.

Native window options (beyond the standard conkyrc settings):

| Setting | Values | Effect |
|---|---|---|
| `own_window_type` | `desktop` (default), `normal`/`utility` | pinned click-through widget vs. a window you can drag |
| `window_draggable` | `true`/`false` | direct override of the above |
| `mac_window_style` | `none`, `titled`, `transparent` | borderless, a standard mac title bar, or a transparent title bar |
| `own_window_decorations` | `true`/`false` | shorthand for titled / borderless |
| `mac_traffic_lights` | `persistent`, `hover`, `none` | close/min/zoom buttons: always shown, fade in on mouse-over, or hidden (title bar still drags) |
| `mac_spaces` | `all` (default), `follow`, `pinned` | which desktops the widget appears on (see the caveat below) |
| `mac_all_displays` | `true`/`false` | mirror a fixed widget onto **every** connected display from one instance (one window per screen) |
| `mac_right_click_menu` | `true`/`false` | add a right-click menu (with Quit). On a click-through `.fixed` widget this makes it capture clicks so the menu can be received |
| `mac_dock_icon` | `true`/`false` | show a Dock icon (a normal app, with ⌘Q). Default off |
| `mac_menubar_icon` | `true`/`false` | show a menu-bar (status-bar) icon with a Quit menu. Default off |

By default Lahey runs as a **desktop agent** — no Dock icon, no menu bar — like
Conky. `mac_dock_icon` and `mac_menubar_icon` are independent, so you can enable
either, both, or neither.

> **`mac_spaces` caveat.** `pinned` (stay on the launch desktop) is reliable.
> `all` and `follow` depend on macOS honoring the window's Spaces flags — which a
> third-party window manager (yabai, Amethyst, …) or some Mission Control settings
> can override, in which case the widget behaves like `pinned`. To put a widget on
> multiple **displays**, use `mac_all_displays` instead (that always works).

See the [`examples/` gallery](examples/README.md) for every sample config with
screenshots — `examples/lahey.conf` (pinned desktop widget),
`examples/lahey-draggable.conf` (draggable titled window), and the decoration /
Spaces / multi-display variants in `examples/variants/`.

## Source material (read-only references, not vendored)

- `../conky` — the upstream Conky C++ implementation. Authoritative source for
  the object model, config grammar, and the full object list
  (`conky/doc/variables.yaml`). The reference we are porting *from*.
- `../XRG` — a native Obj-C/AppKit macOS system monitor. Reference for native
  data-source techniques (`Data Miners/`) and native rendering / draggable
  windows (`Graph Views/`, `Controllers/`).

## Layout

```
.
├── Package.swift              # SPM manifest (executable: lahey)
├── Sources/Lahey/             # app source (App/Config/Engine/DataSources/Render)
├── Tests/LaheyTests/          # tests (+ Fixtures/ real-config corpus)
├── examples/                  # sample configs (+ variants/)
│   ├── README.md              # the gallery — every config, with screenshots
│   └── screenshots/           # one image per config (named <config>.png)
├── packaging/                 # .app bundle + LaunchAgent scaffolding
├── PROGRESS.{jsonl,md}        # per-object port tracker (source of truth + view)
├── docs/
│   ├── decisions/             # ADRs — the strategic decisions (all resolved)
│   ├── parity-matrix.md       # conky object -> native macOS API mapping
│   └── references.md          # pointers into ../conky and ../XRG
├── ralph/                     # autonomous PLANNING loop (planning only; no code edits)
└── build_loop/                # autonomous BUILD loop (ports objects; operator merges)
```

## Planning loop

`ralph/` holds a "Ralph Wiggum" planning loop: a stateless agent that repeatedly
reads Conky, XRG, and this scaffolding and accumulates a verified implementation
**plan** (parity matrix, ADRs, phased roadmap) into `ralph/state/`. It is
**planning only** and write-confined to its own `state/` directory.

```bash
cd ralph
./ralph_loop.sh            # MODEL=sonnet MAX_ITERS=30 by default
tail -f logs/ralph.log
```

See `ralph/README.md`.

## Lineage & acknowledgements

A few things this project is, in one place:

- **A love letter to years on Linux with Conky.** Conky was a permanent fixture
  of those desktops — the quiet HUD in the corner that made the machine feel like
  *yours*. Lahey is an attempt to carry that feeling onto macOS rather than leave
  it behind.
- **Conky for macOS, without XQuartz.** The whole point: a native Cocoa app, drawn
  with AppKit / Core Graphics / Core Text against a desktop-level `NSWindow`. No
  X11, no Wayland, no Rosetta, no compatibility layer of any kind.
- **The "ralph loop."** `ralph/` is a stateless autonomous *planning* agent that
  repeatedly reads the upstream Conky and XRG sources and accumulates a verified
  implementation plan — write-confined to its own `state/`, never touching code. A
  sibling `build_loop/` does the same for the mechanical long-tail of object ports.
  Much of this project's breadth was mapped and built by that loop, with a human
  operator reviewing and merging. It's a small experiment in agent-assisted porting.
- **A salute to the name.** Conky takes its name from the foul-mouthed puppet in
  *Trailer Park Boys*; **Lahey** is named for Jim Lahey, the park supervisor — the
  one who watches over everything, which is exactly what a system monitor does. It's
  also a tip of the hat to the late **John Dunsworth** (1946–2017), who played Lahey
  with such gloriously shambolic gravitas. Rest easy, Mr. Lahey.

## License

**GPL-3.0-only** (see `LICENSE`). Copyleft is a deliberate choice — it keeps this
tool free and un-enclosable: any distributed derivative must also stay open, so it
can't be forked into a proprietary product. GPLv3 (not v2) for Apache-2.0
compatibility in the Swift ecosystem; it also matches Conky's own license.

Contributions require agreement to the `CLA.md` (a license grant that preserves
the project's ability to offer dual/commercial licensing later). Rationale:
`docs/decisions/0003-project-name.md`.
