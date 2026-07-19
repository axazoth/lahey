# HANDOFF — current state & next steps

Last updated: 2026-06-12. The single place to re-orient a new session (any model) on
where the project stands. Complements `README.md`, `ARCHITECTURE.md`, `ROADMAP.md`,
`docs/`, `PROGRESS.md`, `ralph/`, and `build_loop/`.

## What this project is

A **truly macOS-native port of Conky** (the lightweight, config-driven desktop
system monitor), on **Swift + AppKit**, **no compatibility layers** (no
XQuartz/X11/Rosetta). Named **Lahey** (the *Trailer Park Boys* park supervisor —
Conky is the puppet; Lahey watches the park). SPM module/product is `Lahey`/`lahey`.

- Owner Steven Berstler `<axazoth@gmail.com>`. Identity/mission framing stays in
  docs/CLAUDE-facing surfaces only, never in source/commits (public-release hygiene).
- License **GPL-3.0-only + CLA** (`LICENSE`, `CLA.md`, ADR-0003).
- Read-only references (siblings, not vendored): `../conky` (port *from*;
  `doc/variables.yaml` = object list, `src/data/os/darwin.mm` = macOS formulas) and
  `../XRG` (native data-source/window techniques).

## Decisions — all resolved

- **ADR-0001** ✅ fresh Swift/AppKit (perf benchmark passed; `bench/RESULTS.md`).
- **ADR-0003** ✅ name **Lahey**, license **GPL-3.0-only + CLA**.
- **ADR-0002** ✅ config compat — **v1 and v2 both shipped**: the no-VM conkyrc
  subset parser (`ConfigParser`, preferring `lahey.*` table names) **and** embedded
  Lua (`${lua}`/`lua_load`, system liblua via pkg-config). Draw hooks out of scope.

## Phase: EXTEND — 231 objects, 25 sources, 400 tests; parity + native macOS features

**Native extensions beyond the Conky-portable core (2026-06-12):**
- **Wi-Fi** — `wireless_*` (essid/ap/bitrate/channel/freq/mode/link-quality+bar)
  via **CoreWLAN**. `ssid`/`bssid` are Location-permission-gated on Sonoma+.
- **Now-playing** — Conky's `mpd_*` family mapped to the macOS system now-playing
  track via Apple Events: **Music → Spotify → VLC** (queried only if running, never
  launched; one-time Automation permission). foobar2000 has no AppleScript dict, and
  MediaRemote is Apple-restricted on 15.4+, so both are out.
- **Lua scripting** — `${lua}` / `${lua_parse}` / `${lua_bar}` / `${lua_gauge}` /
  `${lua_graph}` + `lua_load`, on an embedded interpreter (`CLua` systemLibrary →
  system `liblua` via pkg-config; **`brew install lua` is a build dep**, exactly as
  Conky requires). `LuaState` wraps the C API; a C shim wraps `luaL_openlibs` (a
  macro in Lua 5.5). Draw hooks (`lua_draw_hook_*`, Cairo/X11) are out of scope.
  `build-app.sh` bundles `liblua.dylib` into `Contents/Frameworks` and rewrites the
  load path to `@executable_path`, so the packaged `.app` is **self-contained**
  (verified: runs `${lua}` with no Homebrew reference). Only the *build* needs
  `brew install lua`. The pkg-config name is the generic `lua`, so 5.4/5.5 both work.

## Phase: POLISH — full portable parity + UX

**Parity (2026-06-11): every portable conky object is ported** (197 done); the
deferred set is down to **15**, each genuinely blocked:
- **Linux-only** `/proc` fields: `pid_vm{peak,hwm,data,stk,exe,lck,lib,pte}`,
  `pid_chroot` (no macOS equivalent).
- **Defunct / no faithful native read**: `version` (DragonFly), `mouse_speed`
  (X11-only accel curve), `freq2` (no per-core freq), `desktop_name` (Spaces unnamed).
- **Parser infra**: `iconv_start`/`iconv_stop` (stateful region like `if/endif`).
Resolved this round: `stock` (→ modern keyless Yahoo v8 JSON), `tcp_portmon`
(sysctl pcblist64), `desktop`/`desktop_number` (private CGS Spaces), `pid_fsuid`/
`pid_fsgid` (→ effective uid/gid remap). The ~200 other unported names are music/
mail/Linux-only backends we intentionally drop/stub (see `PROGRESS.md`).

**Polish shipped this round:**
- **Window UX (conkyrc)**: `own_window_type`/`window_draggable` choose fixed
  (Conky-native pinned, click-through) vs. user-draggable; `mac_window_style`
  (`none`/`titled`/`transparent`) + `own_window_decorations` select mac-native
  chrome. `DesktopWindow` builds the styleMask/level/interactivity accordingly.
- **Config naming**: prefers `~/.laheyrc` / `lahey.conf` and the `lahey.config` /
  `lahey.text` table names; still accepts `~/.conkyrc` and `conky.*` for compat.
- **Fixture corpus**: `Tests/LaheyTests/Fixtures/*.conf` + a guarded render of the
  upstream `conky.conf` (ADR-0002 definition-of-done).
- **Branding**: GPL copyright on every file; core symbols renamed to Lahey identity
  (`LaheyObject`/`LaheyCondition`/`ConfigParser`), keeping upstream citations and
  `conky.*` compat surface intact.

### Earlier phase note

`lahey [path/to/conkyrc] [--print]` parses and renders a **real conky config**:
```
lahey ../conky/data/conky.conf --print   → live uptime/mem/swap/cpu/processes/…
```
Pipeline: `Config` (from `ConkyrcParser` or `Config.demo`) → `TextTemplate`
(parse) → object eval → `RenderView` (Core Text + Core Graphics) → `UpdateLoop` →
auto-fit `DesktopWindow`. Per-object tracker: `PROGRESS.md` (**124 done**; ~110
portable conky objects remain toward full parity, dominated by the `pid_*` family).

**Sub-template seam** (`Engine/TextTransform.swift`): objects whose argument is
itself conky.text — `${lowercase}/${uppercase}/${startcase}/${rstrip}` (ASCII
transforms, `misc.cc`), `${eval}` (double-evaluate, `common.cc`), `${catp}`,
`${combine}` (column merge, `combine.cc`), and `${execp}/${execpi}` (parse a
command's stdout as a template) — all render their input via a `renderSubtemplate`
helper using a registry back-ref injected by `Engine` (the `ScrollObject` pattern).

- **Engine** (`Sources/Lahey/Engine/`): `Engine`, `ObjectRegistry` (+ `ConkyCondition`),
  `TextTemplate` (object subst — `${name args}` **and** bare `$name` and `$$`;
  **conditionals** `${if_*}/${else}/${endif}` with nesting + brace-matched args),
  objects across `Objects.swift`/`Color.swift`/`Font.swift`/`Align.swift`/`Conditions.swift`.
- **Config loading**: `Config/ConkyrcParser.swift` (subset parser) + `main.swift`
  CLI loading. `AppDelegate(config:)`.
- **Data sources** (`DataSources/`, all native — sysctl/Mach/host_statistics/
  getifaddrs/statfs/IOKit/CoreAudio/utmpx/SCDynamicStore, no shelling out): CPU,
  CPUFreq, Memory, Swap, Network, Disk, DiskIO, Battery, Process, Top, Uname,
  Mixer, UserSession, Gateway, Nameserver.
- **Render** (`Render/Renderer.swift`): styled runs, `${color}/${colorN}`,
  `${font}` (variable line height), `${alignr}/${alignc}` (two-pass), bars,
  history graphs, ring gauges. Console mode → ASCII bars / sparklines / percent.
- **224 tests** green.

## The two-prong build cadence (proven — use it)

Two tracks in parallel, isolated by a **git worktree** so they never race (the
loop runs `git add -A`, which would otherwise sweep up foreground edits):

1. **Background — `build_loop/`**: ports the mechanical 🟢 long-tail objects from
   `PROGRESS.jsonl`, faithful to conky's `darwin.mm`, with tests, building green,
   **committing locally** (a guard blocks push/network/sudo/escape). Operator
   reviews + merges + pushes.
2. **Foreground — supervised (me)**: the architectural pieces (done: conditionals,
   `${font}`, alignment, the conkyrc parser).

**Recipe for a parallel run:**
```bash
# 1. seed PROGRESS.jsonl with the next batch (todo objects), regen + commit + push:
python3 scripts/regen_progress.py && git add -A && git commit && git push
# 2. isolate the loop in a worktree off main and run it:
git worktree add ../lahey-loop -b loop/<name>
cd ../lahey-loop/build_loop && MAX_ITERS=10 ./build_loop.sh    # background
# 3. foreground work on main meanwhile — keep it in loop-untouched files
#    (TextTemplate / Renderer / Config / new files / standard()) to minimize conflicts
# 4. when the loop finishes: review, merge, clean up:
git merge --no-ff loop/<name> ; swift test ; git push
git worktree remove ../lahey-loop --force ; git branch -d loop/<name>
```
Conflicts have been trivial-to-none (combine both sides). If the loop commits a
stray `build_loop/state/STOP`, `git rm --cached` it after merge (it's gitignored).

## Open threads / next actions

- **Foreground depth — DONE:** positioning, `${exec}/${execi}`, conditionals
  (`if_running`/`if_up`/`if_mounted`/`if_match`), window appearance from conkyrc
  (own_window_* bg/alpha), `.app` packaging (`packaging/`, `dist/Lahey.app`), the
  **sub-template seam** (`${lowercase}/uppercase/startcase/rstrip/eval/catp/combine/
  execp/execpi}`), `${tab}` + `${stippled_hr}` (renderer directives), **`${templateN}`**
  (conkyrc templates + `\N` args), and the **styling group** `${fontN}` (font palette)
  + `${outlinecolor}`/`${shadecolor}` (NSAttributedString stroke + NSShadow).
  **Shipped since:** `${image}` (NSImage absolute-position overlay pass), `${blink}`,
  `${updates}`/`${no_update}` (engine tick counter), ADR-0002 v2 (embedded Lua —
  `${lua}`/`lua_load`), and `${curl}`/`${stock}` (URLSession). **Still open:**
  per-core `${cpu cpuN}` (CPU source is total-only today; needs the per-core slice).
- **Loop breadth — COMPLETE** (batches 7–10 all merged). The mechanical native
  long-tail is exhausted; remaining objects are the operator-decision deferrals
  listed above, not loop fodder. Future loop batches would only make sense for a
  *new* surface (e.g. music via MediaRemote, if that scope is adopted).
- **Next real work is no longer breadth but polish/decisions:** resolve the 15
  remaining deferrals (build the iconv parser region? widen `stock`/`tcp_portmon`
  scope?), per-core `${cpu cpuN}`, a broader real-`.conkyrc` fixture corpus, and
  GUI fidelity passes (the styling/image features need on-screen verification,
  which unit tests can't cover).
- **Definition of done for ADR-0002**: a corpus of real `.conkyrc` files that must
  render correctly, as a fixture test suite.
- **Window/Spaces layering of the default widget** (`BACKLOG.md`, B1/B2): the
  `.fixed`+`.all` widget asserted its back-order only once at launch and never
  re-asserted it, so it (B1) showed over full-screen apps and (B2) re-layered above
  other windows after a Space round-trip. **B1 mitigated** (our defaults →
  `pinned`); **B2 fixed in code** (`activeSpaceChanged` re-sinks `.all`, unit-tested)
  — pending on-screen verification. B1's real fix (hide on full-screen Spaces for
  explicit `.all`) is still deferred. **Resume:** verify B2 with
  `examples/variants/spaces-all.conf` (the new `pinned` default won't reproduce it);
  `dist/Lahey.app` is **stale** — rebuild via `./packaging/build-app.sh` before
  testing the `.app`. Also new: **B3** — no global `font` config key (base font is
  hardcoded; override needs `${font0}` + `font_template0`).

The `ralph/` planning loop is a separate, completed artifact (its plan is in `docs/`).
