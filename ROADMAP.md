# Roadmap

Phases 0–4 are **complete** and the build works end-to-end (full portable parity
plus native macOS extensions — 231 objects, 25 sources, 400 tests). Phase 5 is
the remaining polish/release work. `HANDOFF.md` is the live, detailed state; this
file is the high-level arc. Treat phase boundaries as gates, not deadlines.

## Phase 0 — Decisions & spike ✅
- [x] **ADR-0001** Implementation strategy — **fresh Swift/AppKit** chosen; idle
      benchmark passed (`bench/RESULTS.md`).
- [x] **ADR-0002** Config-compatibility scope — **both** shipped: no-VM conkyrc
      subset parser **and** embedded Lua (`${lua}`/`lua_load`).
- [x] **ADR-0003** Name **Lahey** + license **GPL-3.0-only + CLA**. (Only the
      `rename_me` directory rename remains as a mechanical follow-up.)
- [x] Conky→native **parity matrix** from `../conky/doc/variables.yaml`
      (`docs/parity-matrix.md`; grouped overview in `docs/port-map.md`).

## Phase 1 — Walking skeleton ✅
- [x] Desktop-level borderless `NSWindow`, fixed + draggable placement modes.
- [x] `UpdateLoop` on `update_interval`; render `conky.text`, auto-fit window.
- [x] End-to-end objects parsed → evaluated → drawn → ticking live.

## Phase 2 — Core object model + config ✅
- [x] `ObjectRegistry` + `TextTemplate` (`${var args}`, bare `$name`, `$$`,
      conditionals `${if_*}/${else}/${endif}`, `${color}/${colorN}`, `${font}`).
- [x] conkyrc parse path (`ConfigParser`) per ADR-0002.
- [x] Core data sources: CPU, memory, swap, uptime, load, disk/fs, network, …
      (`lahey --print` renders the config to stdout for verification.)

## Phase 3 — Rich rendering ✅
- [x] Bars, graphs, ring gauges (inline graphics + ASCII bar / Unicode sparkline /
      percent console fallbacks). Core visual vocabulary complete.
- [x] Colors (`${color}/${colorN}` styled runs), fonts (`${fontN}`), alignment
      (`${alignr}/${alignc}`), `${voffset}/${goto}/${offset}/${tab}`, outline/shade.

## Phase 4 — Breadth (the long tail of objects) ✅
- [x] Battery, thermal/sensors, top/process stats, mixer/audio.
- [x] Time/date, exec/execi/execp, filesystem, conditionals, templates.
- [x] Lua scripting (`${lua}`/`${lua_parse}`/`${lua_bar|gauge|graph}`, `lua_load`).
- [x] Native macOS extensions beyond the Conky-portable core: Wi-Fi (`wireless_*`
      via CoreWLAN) and now-playing (`mpd_*` → Music/Spotify/VLC).

## Phase 5 — Polish & release *(current)*
- [x] `.app` packaging (self-contained — bundled `liblua`), agent/Dock/menu-bar
      presence options, multi-display (`mac_all_displays`) + Spaces (`mac_spaces`).
- [x] Performance pass against the Phase-0 budget (ADR-0001 benchmark).
- [x] Public-release hygiene pass (no personal/machine identifiers in source).
- [ ] Resolve the 15 remaining deferrals; per-core `${cpu cpuN}`; broaden the
      real-`.conkyrc` fixture corpus; GUI fidelity passes; rename the repo dir.
- [ ] Window/Spaces layering of the default `.fixed`+`.all` widget — see
      `BACKLOG.md` (B1: appears over full-screen apps; B2: re-asserts above other
      windows after a Space round-trip). Both are GUI-fidelity (on-screen) fixes.
- [ ] Refined app icon via macOS icon infrastructure. Today the icon is a single
      flat raster — the Ghibli Lahey head lifted off its background with Vision
      (`make-icon.swift` → `icon-1024.png` → `.icns` via `sips`/`iconutil`).
      Upgrade to a **layered `.icon`** built in **Icon Composer** (Xcode 26+):
      keep the extracted head as the **foreground layer** over a tinted background
      plate, and let the system composite Liquid-Glass depth / specular / blur /
      shadow and auto-generate the **Light / Dark / Tinted / Clear** appearance
      variants — instead of one static image. The layered source is also
      **modular** (re-theme by swapping a layer). Ship `.icon` for macOS 26+ with
      the existing `.icns` as the fallback for older systems; the Vision pipeline
      stays the foreground-layer source.
- [ ] Distribution via Homebrew. Two routes: a **cask** shipping the notarized
      `.app` from GitHub Releases (`brew install --cask lahey`, for end users)
      and/or a **formula** that builds the `lahey` CLI from source via SwiftPM
      (`depends_on "lua"`). Start with a personal tap (`brew tap <org>/lahey`,
      zero gatekeeping); submit to homebrew-core/-cask later once the project is
      notable, stable, and Developer-ID **signed + notarized** (the real gate for
      a launchable macOS GUI app — without it Gatekeeper blocks it).

## Tracking

- Strategic decisions: `docs/decisions/`.
- Deferred behavior issues / unscheduled enhancements: `BACKLOG.md`.
- **Detailed plan: `docs/PLAN.md`** (consolidated implementation plan, promoted
  from the loop). **Full parity matrix: `docs/parity-matrix.md`.**
- Parity progress: `docs/port-map.md` (grouped overview; detail in `docs/parity-matrix.md`).
- Live planning detail: `ralph/state/PLAN.md`.
