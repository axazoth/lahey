# Decision evidence & recommendations (open ADRs)

The loop accumulates evidence + a recommendation for each open ADR here. An
operator promotes a settled recommendation into `../../docs/decisions/`. The loop
never edits the ADRs themselves (read-only).

## ADR-0001 — fresh Swift vs hybrid (perf-gated)
- Recommendation: **Proceed with Option 1 (fresh Swift), subject to passing the benchmark spike below.** The hybrid path carries meaningful build complexity and maintenance burden (C++/Obj-C++ bridging, CMake dependency, coupling to Conky internals) that is only worth paying if Swift's idle cost is genuinely unacceptable in absolute terms. Evidence gathered so far (see §Evidence) suggests the Swift overhead is primarily from AppKit framework load (one-time RSS cost) and RunLoop scheduling overhead, both of which can be minimized with the right timer API. The perf spike must be run before committing to either path.
- Recommendation status: **CONDITIONAL** — evidence supports Option 1 as the default; pass criteria must be verified by operator.

### Evidence gathered

**Conky's idle cadence:**
- Default `update_interval` = 3.0 s (`../conky/src/conky.cc:220–221`): `range_config_setting<double> update_interval("update_interval", 0.0, ..., 3.0, true)`
- Configurable as low as sub-second; 1 s is common in real configs.
- Non-GUI idle mechanism: `nanosleep()` for the full interval (`../conky/src/conky.cc:1936–1942`). X11 backend: `select()` on the X11 socket fd with timeout (`../conky/src/output/display-x11.cc:273`). Wayland: `epoll_wait()` (`../conky/src/output/display-wayland.cc:636`). The non-GUI path has essentially zero idle wakeups beyond the `nanosleep` expiry — one wakeup per interval.
- CPU data source: Conky Darwin calls `host_processor_info(host, PROCESSOR_CPU_LOAD_INFO, ...)` (`../conky/src/data/os/darwin.mm:226–231`) — same Mach call as XRG.

**XRG's timer approach (native reference):**
- Uses `NSTimer` at `graphRefresh` interval — default **1.0 s** (`../XRG/Controllers/XRGGraphWindow.m:141,488`).
- Additional timers: fastUpdate 0.125 s, min5Update 300 s, min30Update 1800 s (`../XRG/Controllers/XRGGraphWindow.m:481–498`).
- XRG runs `NSTimer` directly on the main RunLoop. `NSTimer` without explicit `.tolerance` may produce uncoalesced wakeups; this is a known XRG energy limitation.

**Swift energy-efficiency lever:**
- `DispatchSource.makeTimerSource` with a nonzero `leeway` (tolerance) allows GCD to coalesce the 1 Hz wakeup with other RunLoop activity, reducing energy impact. This is the key difference between a well-tuned and a naive Swift timer. See: Apple "Energy Efficiency Guide for Mac Apps" — Timer section.
- Without tolerance: Swift NSTimer fire ≈ exact cadence → 1 wakeup/s guaranteed.
- With tolerance (e.g. 100 ms leeway on a 1 s period): GCD may reduce wakeups measurably on Apple Silicon's efficient-core scheduler.

**One-time AppKit RSS cost:**
- Linking AppKit unavoidably loads several Obj-C/CoreFoundation frameworks (~20–40 MB RSS typical for a minimal Cocoa app with no windows open; rises to ~50–80 MB with a live NSWindow). This is a static cost unrelated to idle CPU — it is not a regression versus Conky (which has no GUI on macOS today without XQuartz). The pass criteria accounts for this.

### Benchmark spike spec (⚠️ REQUIRES OPERATOR ACTION — see PLAN §5)

**Goal**: Measure idle footprint of the minimal Swift/AppKit app vs. the minimal Conky C++ app on the same machine, to decide Option 1 vs Option 2.

**Artifact A — Conky text-console baseline (C++ footprint, no GUI overhead)**

Build Conky for macOS without X11/Wayland; this gives the pure C++ idle cost:
```
cd ../conky && mkdir build-mac && cd build-mac
cmake .. -DBUILD_X11=OFF -DBUILD_WAYLAND=OFF -DBUILD_NCURSES=OFF \
         -DBUILD_CURL=OFF -DBUILD_RSS=OFF -DBUILD_WEATHER_METAR=OFF \
         -DCMAKE_BUILD_TYPE=Release
make -j$(sysctl -n hw.ncpu) conky
```
Config file (`/tmp/conky-baseline.conf`):
```lua
conky.config = {
    update_interval = 1,
    total_run_times = 0,
    out_to_console = true,
    out_to_x = false,
}
conky.text = [[ CPU: ${cpu cpu0}% ]]
```
Run: `./conky -c /tmp/conky-baseline.conf > /dev/null`

This exercises: one `host_processor_info()` Mach call per second, string formatting, one `nanosleep()` per interval. Represents the C++ idle floor.

**Artifact B — Swift/AppKit spike (minimum native GUI app)**

Build a minimal Xcode project (or `swift build` with a Package.swift targeting macOS 13+) with exactly:
- `NSApp.setActivationPolicy(.accessory)` — no Dock icon
- One `NSWindow`:
  - `styleMask: .borderless`, `level: NSWindow.Level(rawValue: Int(CGWindowLevelKey.desktopWindow.rawValue) + 1)`
  - `ignoresMouseEvents = true`
  - `collectionBehavior: [.canJoinAllSpaces, .stationary]`
  - Size: 200×50 pts
- One `DispatchSourceTimer` (NOT `NSTimer`) on `.main` queue, period 1 s, **leeway 100 ms**:
  ```swift
  let t = DispatchSource.makeTimerSource(flags: [], queue: .main)
  t.schedule(deadline: .now() + 1, repeating: 1.0, leeway: .milliseconds(100))
  t.setEventHandler { /* fetch cpu, redraw */ }
  t.resume()
  ```
- One data source: `host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, ...)` (same Mach call as XRG `../XRG/Data Miners/XRGCPUMiner.m:175`)
- Rendering: a single `NSAttributedString.draw(at:)` call in `NSView.draw(_:)` (Core Text path), triggered by `setNeedsDisplay()` in the timer handler
- Linked frameworks: Foundation, AppKit only (+ bridging header for `<mach/mach_host.h>`)

**Measurement procedure**

Run each artifact alone (no other heavy processes) for ≥3 minutes to reach steady state, then sample:

```bash
# In a separate terminal while the artifact is running:
sudo powermetrics --samplers cpu_power,tasks \
    --show-process-wakeups \
    --show-process-energy \
    -i 5000 -n 12 \
    > /tmp/powermetrics-<artifact>.txt
```

Also snapshot RSS at steady state:
```bash
ps -o pid,rss,comm -p <pid>
```

**Metrics to record** (one row per artifact):

| Metric | Conky baseline | Swift spike | Pass? |
|--------|---------------|-------------|-------|
| Idle CPU% (avg over 60 s) | — | — | Swift ≤ 2× Conky AND < 0.5% absolute |
| Wakeups/s | — | — | Swift ≤ 3 wakeups/s |
| Energy impact (powermetrics score) | — | — | Swift ≤ 2× Conky |
| RSS at steady state | — | — | Swift < 100 MB (AppKit framework load is unavoidable) |

**Pass criteria** (all four must be met for Option 1 to proceed):
1. Swift spike idle CPU% ≤ 2× Conky baseline's idle CPU%, **and** < 0.5% in absolute terms on M-series hardware.
2. Swift spike wakeups/s ≤ 3 (1 Hz timer + RunLoop maintenance). If `DispatchSourceTimer` with 100 ms leeway shows > 3 wakeups/s, try `NSTimer` with `.tolerance = 0.1` as a comparison.
3. Swift spike energy impact score ≤ 2× Conky baseline's score.
4. Swift spike RSS < 100 MB (framework loading is a one-time static cost; it does not scale with data sources or render complexity).

**Fail path**: If any criterion fails, re-run with a wider leeway (500 ms) to confirm whether the timer is the source. If still failing, document the exact numbers and proceed with Option 2 (hybrid). Do not proceed with Option 1 if wakeups are > 5/s or idle CPU% is > 1% on M-series hardware at 1 Hz with a single data source.

**What this spike does NOT measure** (declare explicitly and plan follow-on if Option 1 passes):
- Multiple concurrent data sources (memory, network, disk, sensor polling) — each adds one Mach/sysctl call per interval; cost scales linearly and should be re-measured at Phase 2.
- Complex rendering (bar graphs, ring gauges, scrolling history) — additional `CGContext` draw calls add per-frame CPU, not idle wakeups; measure during Phase 3.
- App startup time — not a lightweight concern, not measured here.

**Environment note**: Run on Apple Silicon (M-series) as the primary target. If results differ substantially on Intel, note it but do not let Intel results override the M-series pass/fail.

---

## ADR-0002 — config-compatibility scope

### Recommendation

**Proceed with Option 3 (both conkyrc compat and a native format), sequenced as two phases:**

- **v1**: Build against a clean native config format (TOML or Swift struct). Add a conkyrc shim that parses the *static subset* of `.conkyrc` files (Lua table literal + long string literal) with a lightweight recursive-descent parser — **no Lua VM required**. Covers ~80-90% of real configs. Unsupported: configs using `lua_load`, `lua_*` hooks, `${lua}` template vars, or computed config keys — document clearly and error gracefully.
- **v2**: Embed vanilla **Lua 5.4** as a SwiftPM C target (vendor source in-repo) to execute `.conkyrc` files fully, enabling `lua_load`, all `lua_*` hooks, and `${lua}`/`${lua_read}`/`${lua_bar}`/`${lua_gauge}`/`${lua_graph}`/`${lua_parse}` template variables. **Do not use LuaJIT**: ARM64 Apple Silicon support is experimental/unofficial in LuaJIT 2.1 beta.

**Recommendation status**: SUPPORTED by evidence — pending corpus verification (see ⚠️ block below).

---

### Evidence gathered

**Config file format is Lua — always:**
- Every `.conkyrc` is a Lua script executed at startup. The two keys `conky.config` and `conky.text` are Lua global assignments (`../conky/src/lua/lua-config.cc:31–43`). The parser calls `lua_pcall` to execute the file, then reads these globals. There is no non-Lua parser in Conky's codebase — a Lua VM is always required in the original implementation.
- `../conky/src/lua/setting.cc:1–80` shows the `settings_map` is populated by C++ `config_setting_base` objects registered at compile time, then the Lua setter calls `lua_setter()` for each key found in `conky.config`.

**Shipped sample configs — all use static patterns:**
- `../conky/data/conky.conf` (lines 17-54): `conky.config = { alignment = 'top_left', font = 'DejaVu Sans Mono:size=12', ... }` — pure table literal, no metaprogramming. `conky.text = [[ ... ]]` — Lua long string literal. No `lua_load`.
- `../conky/data/conky_no_x11.conf` (lines 17-47): Same pattern; `out_to_console`-focused. No `lua_load`.
- `../conky/data/conky-dfly-smp.conf` (lines 17-50): Same pattern; DragonFly BSD SMP config, no `lua_load`.
- `../conky/data/conky_mouse_events.conf` (lines 30-55): Uses `lua_load = './mouse_events.lua'` and `lua_mouse_hook = 'conky_on_mouse_event'` — this is the only shipped config using Lua hooks. It is explicitly an advanced example.

**Conclusion**: Static-pattern configs (table literal + long string) are the norm in shipped configs. The Lua-subset parser approach is viable.

**Lua integration has four distinct layers (by complexity and prevalence):**

| Layer | Mechanism | Config keys / template vars | Prevalence |
|---|---|---|---|
| 1 — Config parsing | Config file executed as Lua | (always) | 100% of configs |
| 2 — Config-time hooks | Startup/shutdown callbacks | `lua_load`, `lua_startup_hook`, `lua_shutdown_hook` | Advanced users |
| 3 — Render-time hooks | Per-frame drawing callbacks | `lua_draw_hook_pre`, `lua_draw_hook_post`, `lua_mouse_hook` | Custom graphics/theming |
| 4 — Template variables | Lua functions in `conky.text` | `${lua}`, `${lua_read}`, `${lua_bar}`, `${lua_gauge}`, `${lua_graph}`, `${lua_parse}` (`../conky/doc/variables.yaml:1205–1271`) | Advanced data sources |

Layer 1 cannot be avoided for full compat; Layers 2–4 are opt-in features used by a subset of the community.

**Lua 5.4 embedding cost (for ADR-0001 budget):**
- Lua 5.4 source: ~350 KB. Compiled static library: ~250–300 KB binary size.
- Lua VM initialization RSS: typically 3–5 MB (one-time). This is inside the ADR-0001 RSS budget (< 100 MB total) — not a blocker.
- LuaJIT: **excluded** — ARM64 Apple Silicon support is experimental in LuaJIT 2.1 beta (not production-ready as of 2026).
- SwiftPM can build Lua 5.4 C sources directly as a `.target(type: .library, sources: ["lua-5.4/src/..."])` with no external package manager.

**Config settings taxonomy for native format (v1 scope):**

*Core macOS settings — implement in v1 (P0/P1):*
- Window: `alignment` (9-position grid + `none`), `gap_x`, `gap_y`, `minimum_height`, `minimum_width`, `maximum_width`, `own_window_colour` (bg alpha via NSWindow `backgroundColor`), `own_window_title`
- Timer: `update_interval`, `update_interval_on_battery`, `detect_battery`
- Typography: `font` (Core Text font descriptor), `fontN` (0–9), `default_color`, `colorN` (0–9)
- Sampling: `cpu_avg_samples`, `net_avg_samples`, `diskio_avg_samples`
- Rendering: `draw_borders`, `draw_graph_borders`, `border_width`, `border_inner_margin`, `border_outer_margin`, `draw_outline`, `draw_shades`, `default_outline_color`, `default_shade_color`
- Widget dimensions: `default_bar_height/width`, `default_gauge_height/width`, `default_graph_height/width`, `show_graph_range`, `show_graph_scale`, `graph_gradient_mode` (`../conky/doc/config_settings.yaml:87–119`)
- Value formatting: `format_human_readable`, `short_units`, `units_spacer`, `temperature_unit`, `pad_percents`, `times_in_seconds`, `uppercase`, `lowercase`, `use_spacer`
- Process table: `top_cpu_separate`, `top_name_verbose`, `top_name_width`
- Text engine: `text_buffer_size`, `max_user_text`, `max_text_width`, `total_run_times`, `disable_auto_reload`
- Templates: `templateN` (0–9) — text macro substitution, no Lua required
- Memory: `no_buffers`

*X11-specific — drop (not applicable on macOS native):*
- `display`, `xinerama_head` (replaced by `NSScreen.screens`)
- `use_xft`, `xftalpha` (replaced by Core Text)
- `double_buffer` (macOS NSView is implicitly double-buffered via layer-backing)
- `out_to_x`, `out_to_wayland`, `out_to_ncurses` (irrelevant output targets)
- `own_window_class`, `own_window_hints`, `own_window_type` (X11 WM hints → remap to NSWindow `level` + `collectionBehavior`)
- `override_utf8_locale` (Core Text is always UTF-8)
- `stippled_borders` (CGContext line-dash API differs)
- `forced_redraw` (workspace events handled via `NSWorkspace.didActivateApplicationNotification`)
- `nvidia_display` (no NVIDIA GPU on contemporary macOS)

*Defer to v2 or later:*
- Network/service: `imap`, `pop3`, `mail_spool`, `mpd_*`, `mysql_*`, `github_token`, `http_*`, `hddtemp_*`, `imlib_cache_*`, `max_port_monitor_connections`
- Lua hooks: `lua_load`, `lua_startup_hook`, `lua_shutdown_hook`, `lua_draw_hook_pre/post`, `lua_mouse_hook`
- Output targets: `out_to_http`, `append_file`, `overwrite_file`, `out_to_stderr`, `out_to_console`, `extra_newline` (these are low-pri for a GUI-first macOS app)

### ⚠️ REQUIRES OPERATOR ACTION — corpus survey

**What**: Survey a corpus of community `.conkyrc` files to estimate what fraction use Lua hooks (`lua_load`, `lua_*` hooks) vs. only static `conky.config` + `conky.text`. This validates whether the Lua-subset parser covers enough of the ecosystem.

**How**: GitHub code search for files named `*.conkyrc` or containing `conky.config` — sample 50–100 files; tally: (a) static-only, (b) uses `lua_load` but no hooks, (c) uses render-time hooks (`lua_draw_hook_pre/post`), (d) uses `${lua}` template variables. The operator can run: `gh search code "conky.config" --language lua --limit 100 --json path,url` for a quick sample.

**Expected result**: If ≥80% are static-only, the Lua-subset parser approach is validated for v1. If the split is closer to 50/50, the v1 scope for the shim should be narrowed and v2 Lua embedding prioritized.

**Why the loop can't do it**: Requires a network call (GitHub API / web search).

## ADR-0003 — name & license

### Recommendation

**License**: If ADR-0001 Option 1 (fresh Swift) passes its spike, use **MIT**. If Option 2 (hybrid/link Conky) is forced, use **GPL-3.0** (required by Conky linkage).

**Name**: Recommend **Vigil** as the product name. Top alternatives: **Argus**, **Sentinel**. Do NOT embed "Conky" in the product name; use it only as a description modifier (e.g. "Vigil — a Conky-compatible desktop monitor for macOS").

**Recommendation status**: SUPPORTED by evidence. Name availability requires operator spot-check (GitHub org search + Homebrew formula search). License is logically settled pending ADR-0001.

---

### Evidence gathered

#### License chain

**Conky current license: GPL-3.0 (full project)**
- `../conky/COPYING` line 1: *"Any original torsmo code is licensed under the BSD license (see LICENSE.BSD for a copy). All code written since the fork of torsmo is licensed under the GPL (see LICENSE for a copy)"*
- `../conky/LICENSE.md`: Full text of GNU GPL version 3. The project has migrated entirely to GPL-3.0; the BSD-licensed Torsmo core is identified in `COPYING` but the overall project license is GPL-3.0.
- `../conky/LICENSE.BSD`: Historical BSD-3-Clause notice for the original 2004 Torsmo code (Hannu Saransaari and Lauri Hakkarainen). The *NOTICE* header reads: "This file exists for historical reasons because the original Torsmo and early Conky code was licensed under the BSD license. Conky is now licensed under GPLv3."
- **Implication**: A "fresh Swift rewrite" (ADR-0001 Option 1) that does not copy any Conky source is NOT a derivative work — its license is unconstrained by Conky's GPL-3.0. A "hybrid" (Option 2) that links the Conky static library is a derivative work and must be GPL-3.0 (or later).

**XRG current license: GPL-2.0**
- `../XRG/LICENSE`: Full text of GNU GPL version 2. XRG uses the same copyleft model.
- **Implication**: The same fresh-vs-hybrid analysis applies to XRG techniques. We study XRG as a reference (API patterns, technique selection) but do not copy its source into the project. So XRG's GPL-2.0 does not bind the port — no XRG source is planned to be vendored.

**License options for a fresh Swift project (Option 1):**

| License | Downstream copyleft | Patent grant | Homebrew formula | Notes |
|---------|--------------------|--------------|--------------------|-------|
| MIT | None | None (implicit) | ✓ preferred | Simplest; standard for Swift tooling |
| Apache 2.0 | None | Explicit | ✓ preferred | Swift itself uses Apache 2.0 |
| GPL-3.0 | Yes (share-alike) | Yes (§11) | ✓ allowed | Philosophically aligned with Conky |
| GPL-3.0 OR MIT | Recipient chooses | — | ✓ | Dual-license hedge; adds complexity |

**Why MIT (not GPL-3.0) for Option 1:**
- This is a fresh rewrite, not a fork — no ethical obligation to carry GPL-3.0.
- MIT keeps the project embeddable in other tools, scripts, and system-monitor suites without copyleft friction.
- Homebrew casks and formulae strongly prefer permissive licenses; GPL-3.0 is allowed but adds a "Cask Review" friction step for GUI apps.
- Apache 2.0 is equally acceptable and adds an explicit patent grant — slightly preferred over plain MIT for an app with proprietary macOS API calls.
- The project is open-source regardless: both MIT and Apache 2.0 guarantee source availability and user freedom.

**If Option 2 is forced (hybrid):** GPL-3.0 is mandatory. No negotiation — Conky's GPL-3.0 propagates.

#### Name analysis

**Current state**: codename `Lahey`; module name centralized in `Package.swift` for mechanical rename.

**Constraints documented in ADR file** (`docs/decisions/0003-project-name.md`):
1. Should not infringe the "Conky" trademark/identity — "…for Mac" or "Conky-compatible" framing safer than embedding "Conky" in the product name.
2. macOS-flavored, memorable, available as Homebrew formula / GitHub org.
3. No local machine/account identifiers (public-release hygiene per project CLAUDE.md).

**"Conky" as a trademark**: Conky is an open-source project name, not a formally registered trademark (no evidence of USPTO/EUIPO registration in publicly available info). However, embedding "Conky" in a different product risks confusion and makes clear project independence harder to assert. The safer and cleaner choice is a distinct name with "Conky-compatible" in the subtitle.

**Candidate evaluation:**

| Name | Chars | Monitoring semantics | macOS feel | Likely availability | Notes |
|------|-------|---------------------|------------|---------------------|-------|
| **Vigil** | 5 | ★★★ (vigilant watching) | ★★★ (clean, Latin root) | ★★★ | Short, no prior Mac app in common knowledge |
| **Argus** | 5 | ★★★ (100-eyed mythological guardian) | ★★★ | ★★ | Perfect semantic fit; common word, higher collision risk |
| **Sentinel** | 8 | ★★★ (guard/watcher) | ★★ | ★★ | Strong connotation, longer |
| **Canopy** | 6 | ★★ (overhead layer) | ★★ | ★★ | Desktop overlay metaphor; less "monitoring" |
| **Nimbus** | 6 | ★ (cloud/aura) | ★★ | ★★ | Too cloud-associated in 2026 |
| **Cascade** | 7 | ★ (data flow) | ★★ (macOS region) | ★ | macOS naming is mountains/regions; "Cascade" is common |

**Recommendation: Vigil**
- Short (5 chars), memorable, directly connotes "vigilant system monitoring."
- No existing prominent macOS app uses "Vigil" for a system monitor (loop cannot verify — ⚠️ requires operator spot-check).
- Homebrew formula: `vigil` or `vigil-monitor` depending on formula namespace collision.
- GitHub org/repo: `vigil-monitor/vigil` or similar.
- Display string in About box: *"Vigil — a Conky-compatible desktop monitor for macOS"* — preserves discoverability for the Conky community without embedding "Conky" in the product name.

**Alternative: Argus**
- Mythologically perfect (Argus Panoptes: 100-eyed guardian who watches everything, exactly what a system monitor does).
- Risk: "Argus" is used in several unrelated software tools; operator should check GitHub org availability.

### ⚠️ REQUIRES OPERATOR ACTION — availability spot-check

1. **GitHub org availability**: Search `github.com/<name>` for `vigil`, `argus`, `sentinel` — check if the org or a prominent macOS app repo is already taken.
2. **Homebrew formula check**: `brew info vigil` — if a formula exists for an unrelated tool, pick a prefixed name (`vigil-monitor`, `vigil-hud`).
3. **Mac App Store check**: Search the MAS for each candidate — App Store distribution requires a name not already in use.
4. **License file**: Once ADR-0001 spike result is known, the operator adds a `LICENSE` file (MIT text or GPL-3.0 text) to the repo root and sets the SPDX identifier in `Package.swift`.

These are all external checks the loop cannot perform (network calls or App Store access).
