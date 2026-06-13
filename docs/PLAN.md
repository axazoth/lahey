# Implementation plan — native macOS Conky port

> **⚠️ Historical planning snapshot — not the current state.** This is the
> consolidated plan the `ralph/` planning loop produced *before* implementation.
> It records the reasoning that led to the build; it is **not** updated as code
> ships. Where it conflicts with reality, the resolved ADRs and the live state
> docs win — read those instead for current truth:
> - **Decisions:** `docs/decisions/` (ADR-0001 fresh Swift ✅, ADR-0002 conkyrc
>   subset + embedded Lua ✅, ADR-0003 name **Lahey** + GPL-3.0-only ✅). In
>   particular, §1 below predates ADR-0003 and still floats *Vigil*/*MIT* as
>   recommendations — both superseded: the project is **Lahey**, **GPL-3.0-only + CLA**.
> - **Live state:** `HANDOFF.md` (231 objects · 25 sources · 400 tests).
>
> **Provenance.** Promoted from `ralph/state/PLAN.md`; the full per-object parity
> detail lives in `docs/parity-matrix.md`.

## How this file is organized
- **§1 Decisions** — recommendations for the open ADRs (mirrors `decisions.md`).
- **§2 Architecture & subsystem specs** — window, config, engine, render.
- **§3 Parity** — summary; detail lives in `parity-matrix.md`.
- **§4 Roadmap detail** — per-phase task breakdown.
- **§5 ⚠️ REQUIRES OPERATOR ACTION** — things needing a build/benchmark/network
  step the loop cannot perform (e.g. the ADR-0001 performance spike).

## §1 Decisions

### ADR-0001 — Implementation strategy (fresh Swift vs hybrid)

**Recommendation**: Proceed with **Option 1 (fresh Swift/AppKit)**, conditional on passing the idle benchmark spike.

**Rationale**: The hybrid path (Conky core as a static C++ lib) carries significant build complexity (CMake + C++/Obj-C++ bridging), couples the project to Conky's internal APIs, and creates a maintenance burden whenever upstream Conky changes. These costs are worth paying only if Swift's idle overhead is genuinely unacceptable. The evidence gathered (see `decisions.md`) shows that the key knob — `DispatchSourceTimer` with leeway — can bring wakeup count to ~1–2/s at 1 Hz, competitive with Conky's `nanosleep()` approach. The one-time AppKit RSS cost (~50–80 MB) is a static framework overhead irrelevant to the lightweight concern (which is about idle CPU and wakeups, not RSS).

**Blocking experiment**: Before committing to Option 1, the operator must build and run the two spike artifacts and record the four metrics. Full spec: `decisions.md § ADR-0001 § Benchmark spike spec`. Short version: one Conky text-console build + one minimal Swift/AppKit app, both measured with `powermetrics` at 1 Hz update rate, with pass criteria (idle CPU < 0.5% absolute, wakeups ≤ 3/s, energy impact ≤ 2× Conky, RSS < 100 MB).

**Status**: CONDITIONAL — spike not yet run.

### ADR-0002 — Config-compatibility scope

**Recommendation**: **Option 3 (both conkyrc compat and a native format), sequenced over two phases.**

**v1 approach — Lua-subset parser (no VM):**
- Internal `Config` + `TextTemplate` model is the contract (frontend-agnostic).
- Native format: TOML (or a simple Swift struct initializer) is the primary v1 config format — easiest to implement and validate.
- conkyrc shim: A lightweight recursive-descent parser handles the static `conky.config = { ... }` table literal + `conky.text = [[ ... ]]` long-string pattern — no Lua VM required. All four shipped sample configs (`../conky/data/conky.conf`, `conky_no_x11.conf`, `conky-dfly-smp.conf`) fit this pattern. The one config using `lua_load` (`conky_mouse_events.conf`) is an advanced example; v1 shim should error gracefully on it.
- `${lua}`, `${lua_read}`, `${lua_bar/gauge/graph/parse}` template vars and all `lua_*` hooks: **unsupported in v1** — document and fail with a clear error.

**v2 approach — embed Lua 5.4:**
- Vendor Lua 5.4 source as a SwiftPM C target (`~250–300 KB binary`). Lua 5.4 initialization RSS: ~3–5 MB (inside ADR-0001 budget).
- **Do not use LuaJIT** — ARM64 Apple Silicon support is experimental/unofficial.
- Enables: `lua_load`, `lua_startup_hook`, `lua_shutdown_hook`, `lua_draw_hook_pre/post`, `lua_mouse_hook`, and the full `${lua*}` template variable family.
- "Compatible" definition: a curated corpus of real `.conkyrc` files that render correctly becomes the test fixture set.

**Blocking survey**: Operator should verify community config usage patterns before finalizing v1 scope. See `decisions.md § ADR-0002 § ⚠️ REQUIRES OPERATOR ACTION` for the GitHub corpus query.

**Status**: SUPPORTED by evidence — corpus verification pending.

### ADR-0003 — Project name & license

**License recommendation**: **MIT** if ADR-0001 Option 1 (fresh Swift) passes its spike. **GPL-3.0** if Option 2 (hybrid/link Conky) is forced.

**Rationale**:
- Conky is GPL-3.0 (`../conky/LICENSE.md`; `../conky/COPYING` confirms "all code written since the Torsmo fork is licensed under the GPL"). XRG is GPL-2.0 (`../XRG/LICENSE`). A fresh Swift rewrite that copies no source code is not a derivative work of either — its license is unconstrained.
- MIT is preferred over GPL-3.0 for the fresh rewrite: it keeps the project embeddable, minimizes Homebrew friction, and is standard in the Swift tooling ecosystem. Apache 2.0 is equally acceptable and adds an explicit patent grant.
- The hybrid path (Option 2) requires GPL-3.0 by obligation — Conky's GPL-3.0 propagates to any linked derivative.

**Name recommendation**: **Vigil**

- Short (5 chars), directly connotes vigilant system monitoring.
- Do NOT embed "Conky" in the product name — use as a subtitle: *"Vigil — a Conky-compatible desktop monitor for macOS"*.
- Alternative: **Argus** (mythological 100-eyed guardian — semantically perfect, slightly higher collision risk).
- Alternative: **Sentinel** (strong monitoring connotation, 8 chars).

**Blocking operator checks** (loop cannot perform network calls):
1. GitHub org search for `vigil`, `argus`, `sentinel`.
2. `brew info vigil` — check Homebrew formula namespace collision.
3. Mac App Store search for each candidate.
4. Add `LICENSE` file + SPDX identifier in `Package.swift` once ADR-0001 is settled.

**Status**: RECOMMENDATION READY — name availability requires operator spot-check; license is logically settled pending ADR-0001.

## §2 Architecture & subsystem specs

### 2.1 TextTemplate engine — evaluation pipeline and RenderContext

**Area**: engine · **Type**: spec · **Priority**: P0

#### Overview

Conky's text engine works in four phases that the Swift port must replicate. The key
complication is that `alignr` and `alignc` require a per-line **lookahead** measurement
of remaining text before drawing — so a single-pass naive render is insufficient.

#### Phase 1 — Parse (extract_variable_text_internal equivalent)

Conky parses `conky.text` into a doubly-linked list of `text_object` nodes
(`../conky/src/content/text_object.h:111–129`). Each node holds:
- `callbacks.print` — produces text output into the shared buffer
- `callbacks.iftest` — evaluates a boolean condition (IFBLOCK/ELSE/ENDIF)
- `callbacks.barval`, `gaugeval`, `graphval`, `percentage` — numeric value for a graphical element
- `ifblock_next` — jump-target pointer for false branches (`../conky/src/conky.cc:602–618`)

Template objects (`${template0}–${template9}`) are expanded at parse time
(`../conky/src/content/template.cc:164–243`, `find_and_replace_templates`):
the substitution (`\N` arg-references, `\\`, `\ `, `\n`) happens before the object
list is built. Nesting is legal (no depth limit in Conky, but we impose max 10
recursions to prevent runaway).

**Swift equivalent — `TemplateNode` value tree (no linked list):**

```swift
// Pseudo-Swift — operator for planning only, not final code
enum TemplateNode {
    case text(String)
    case dataObject(ConkyObject)          // CPU%, mem, etc. — evaluated at update time
    case special(SpecialDirective)        // layout/style side-effect with no text output
    case conditional(test: AnyConkyConditional,
                     thenBranch: [TemplateNode],
                     elseBranch: [TemplateNode])
    case templateExpansion([TemplateNode]) // pre-expanded at parse time
}
```

#### Phase 2 — Evaluate (generate_text_internal equivalent)

Conky iterates the object list and calls each callback, accumulating a flat `char` buffer
with `SPECIAL_CHAR` ('\x01') inline markers that index into a sidecar `special_node`
linked list (`../conky/src/content/specials.h:43,75–96`). The special types are:
`ALIGNR`, `ALIGNC`, `GOTO`, `TAB`, `OFFSET`, `VOFFSET`, `FONT`, `FG`, `BG`,
`OUTLINE`, `HORIZONTAL_LINE`, `STIPPLED_HR`, `BAR`, `GAUGE`, `GRAPH`
(`../conky/src/content/specials.h:52–70`).

Conky calls `generate_text_internal()` → `conky.cc:620–672` on each update cycle.
Conditional blocks use `ifblock_next` pointer-jumping to skip false branches
(`../conky/src/conky.cc:637–643`).

**Swift equivalent — `RenderFragment` list:**

Instead of a char buffer + sidecar list, Swift evaluate() produces `[RenderFragment]`:

```swift
// Pseudo-Swift — operator for planning only, not final code
enum RenderFragment {
    case text(String, attrs: RenderContext)      // snapshot of context at emit time
    case layoutDirective(LayoutDirective)
    case graphicalElement(GraphicalElement)
    case lineBreak                               // '\n' extracted from text runs
}

enum LayoutDirective {
    case alignR(gap: Int)      // pixels from right edge; ../conky/src/conky.cc:1504–1514
    case alignC(gap: Int)      // offset from center;     ../conky/src/conky.cc:1518–1531
    case goto_(x: Int)         // absolute x;             ../conky/src/conky.cc:1534–1542
    case tab(start: Int, step: Int)  // tab stop;         ../conky/src/conky.cc:1492–1498
    case offset(x: Int)        // relative x;             ../conky/src/conky.cc:1476–1478
    case voffset(y: Int)       // relative y;             ../conky/src/conky.cc:1480–1482
    case font(NSFont)          // font switch
    case color(NSColor)        // foreground color switch (FG mode)
    case outlineColor(NSColor) // outline color switch (OUTLINE mode)
    case shadeColor(NSColor)   // background/shade switch (BG mode)
}

enum GraphicalElement {
    case bar(value: Double, scale: Double, width: Int, height: Int)
    case gauge(value: Double, scale: Double, width: Int, height: Int)
    case graph(values: [Double], scale: Double, width: Int, height: Int, /* gradient colors */ )
    case horizontalLine(height: Int, width: Int)  // 0 width = full line
    case stippledHR(height: Int, width: Int, step: Char)
}
```

The `RenderContext` snapshot in `.text` captures style at emission time, avoiding a
separate style-tracking re-walk at draw time.

#### RenderContext struct

All six fields confirmed from source:

| field | source | macOS equivalent |
|---|---|---|
| `cursorX` | `static int cur_x` (`../conky/src/conky.cc:929`) | `CGFloat cursorX` |
| `cursorY` | `static int cur_y` (`../conky/src/conky.cc:929`) | `CGFloat cursorY` (baseline) |
| `currentFont` | `selected_font` + font stack (`../conky/src/conky.cc:975–980`) | `NSFont` |
| `currentColor` | `static Colour current_color` (`../conky/src/conky.cc:935`) | `NSColor` |
| `currentOutlineColor` | drawn in `OUTLINE` draw mode (`../conky/src/conky.cc:1470–1473`) | `NSColor` |
| `currentShadeColor` | drawn in `BG` draw mode (`../conky/src/conky.cc:1464–1468`) | `NSColor` |

```swift
// Pseudo-Swift — operator for planning only, not final code
struct RenderContext {
    var cursorX: CGFloat
    var cursorY: CGFloat
    var currentFont: NSFont
    var currentColor: NSColor
    var currentOutlineColor: NSColor
    var currentShadeColor: NSColor
    // derived; not stored in Conky but needed for line-height tracking
    var lineHeight: CGFloat  // tallest element on this line (matches cur_y_add; ../conky/src/conky.cc:1151,1257)
    var lineAscent: CGFloat  // font_ascent() for current font
}
```

#### Phase 3 — Measure (text_size_updater equivalent)

Conky runs `text_size_updater()` (`../conky/src/conky.cc:937–998`) before drawing:
it walks the flat text + specials to compute `text_size` (the bounding box). This is
needed by ALIGNR, which computes:
```
cur_x = text_start.x + text_size.x - get_string_width_special(remaining_s) - arg
```
(`../conky/src/conky.cc:1504–1514`)

And ALIGNC computes:
```
pos_x = text_size.x/2 - get_string_width_special(remaining_s)/2 - (cur_x - text_start.x)
```
(`../conky/src/conky.cc:1518–1531`)

**Swift equivalent — split by line first, then measure each segment before drawing:**

Since `text_size.x` in Conky is the full content width (already measured), the Swift
renderer knows the content area width from the `DesktopWindow` spec (determined
by `own_window_width` or right-edge placement). The per-line lookahead needed for
ALIGNR/ALIGNC is:

```
remainingLineWidth(from: alignrFragment) = sum of CTLine widths for all text
    fragments on this line after the ALIGNR/ALIGNC directive
```

**Two-pass per-line algorithm:**

1. Split `[RenderFragment]` into lines at `.lineBreak`.
2. For each line, scan for `.layoutDirective(.alignR)` / `.layoutDirective(.alignC)`.
3. If found: measure the width of all subsequent text fragments on this line via
   `CTLineGetTypographicBounds` (or `NSAttributedString.size()`), store as
   `remainingWidth`.
4. Compute `cursorX = contentWidth - remainingWidth - gap` (alignR) or
   `cursorX = contentWidth/2 - remainingWidth/2 - gap` (alignC).
5. Draw the line left-to-right using the computed cursor.

This replaces Conky's `get_string_width_special()` call at render time with a
pre-measured lookahead. `CTLineGetTypographicBounds` is the correct macOS API
(CoreText; available macOS 10.5+).

#### Phase 4 — Draw (draw_each_line_inner equivalent)

Conky's `draw_each_line_inner()` (`../conky/src/conky.cc:1144–1549`) processes one
text line, maintaining `cur_x`/`cur_y` and dispatching on `text_node_t`.

**Swift equivalent — `LineRenderer`:**

```swift
// Pseudo-Swift — planning sketch only, not final code
func drawLine(_ fragments: [RenderFragment], context: inout RenderContext, in rect: CGRect) {
    // Step 1: pre-scan for alignR/alignC and store cursor adjustments
    // Step 2: iterate fragments left-to-right:
    //   .text → draw NSAttributedString at (cursorX, cursorY); advance cursorX
    //   .layoutDirective(.alignR(gap)) → set cursorX (from pre-scan)
    //   .layoutDirective(.alignC(gap)) → set cursorX (from pre-scan)
    //   .layoutDirective(.goto_(x)) → set cursorX = x  (absolute)
    //   .layoutDirective(.tab(start, step)) → advance to next tab stop
    //   .layoutDirective(.offset(x)) → cursorX += x
    //   .layoutDirective(.voffset(y)) → cursorY += y
    //   .layoutDirective(.font/color/etc.) → update context (no draw)
    //   .graphicalElement → draw bar/gauge/graph/hr at (cursorX, cursorY); advance cursorX
    //   .lineBreak → cursorY += lineHeight; reset cursorX
}
```

#### Object dispatch protocol

```swift
// Pseudo-Swift — planning sketch only, not final code
protocol ConkyObject {
    // Called once per update cycle; returns fragments to insert in the output stream.
    func evaluate(data: DataContext, context: RenderContext) -> [RenderFragment]
}

protocol ConkyConditional {
    // Returns true if the THEN branch should be rendered.
    func test(data: DataContext) -> Bool
}
```

`DataContext` holds all live sensor readings (CPU%, mem, uptime, etc.) and is
distinct from `RenderContext` (which carries drawing state). DataContext is
populated by the DataSource layer on each update cycle.

#### Subsystem boundaries

```
Config ──→ Parser ──→ [TemplateNode] ──→ stored at startup
                                              │
update timer fires                            │
     │                                        ▼
DataSources ──collect──→ DataContext ──→ TextTemplate.evaluate()
                                              │
                                              ▼
                                      [RenderFragment]
                                              │
                                    split into lines
                                              │
                                    per-line measure pass
                                    (for alignr/alignc)
                                              │
                                              ▼
                                         LineRenderer
                                         (CoreGraphics / CoreText)
                                              │
                                              ▼
                                        NSView.draw()
```

#### Open questions / risks

- **Font metrics**: `font_ascent()` and `font_height()` in Conky are X11/Fontconfig
  concepts. The macOS equivalents on `NSFont` are `.ascender`, `.descender`,
  `.capHeight`, `.xHeight`. Exact mapping (for `voffset`, `tab`, `hr` vertical
  centering) needs one empirical check per font. ⚠️ Low risk — well-documented
  AppKit API.
- **`blink` sub-interval timer**: `blink` objects (`../conky/doc/variables.yaml:
  blink`) need a separate `DispatchSourceTimer` with < 1 Hz frequency (e.g. 0.5 Hz
  = 500 ms), distinct from the main update timer. The `RenderContext` approach
  handles this by toggling a `blinkVisible: Bool` flag on each blink-timer fire and
  triggering a redraw. No DataSource involvement needed. 🟡 Medium complexity.
- **`scroll` object**: scrolling text within a fixed-width column requires a
  separate per-object state (character offset). This state lives outside
  `RenderContext` and `DataContext` — it needs an `ObjectState` dictionary keyed by
  stable object identity. Not blocking v1 if `scroll` is deferred.
- **Graphical elements in NSAttributedString**: Conky embeds bar/gauge/graph
  inline in text flow. In Swift, the cleanest approach is to draw these in
  `draw(_:)` directly (not as NSTextAttachment) so CoreText layout does not need
  to know their intrinsic size. The `RenderFragment.graphicalElement` case makes
  this explicit — they are drawn at the current cursor position and advance
  `cursorX` by their `width`.

### 2.2 DesktopWindow — native macOS window placement

**Area**: window · **Type**: spec · **Priority**: P0

#### Overview

Conky's window model on X11 has five axes: alignment (9-position grid), gap (pixel
offset from aligned edge), size (min/max width/height), window type (desktop/dock/
panel/normal/override), and window hints (sticky/below/skip-pager etc.). On macOS,
XRG demonstrates a working native equivalent using `NSWindow` with `NSBorderlessMask`,
transparent background, and `NSWindowLevel` control. This spec maps every axis to the
concrete macOS API.

#### Alignment computation

The 9 canonical positions (source: `../conky/src/output/gui.cc:106–133`):

```
top_left (tl)     top_middle (tm)     top_right (tr)
middle_left (ml)  middle_middle (mm)  middle_right (mr)
bottom_left (bl)  bottom_middle (bm)  bottom_right (br)
none   (→ WM/user managed)
```

Conky computes `xy` using the **workarea** (not screen frame), then offsets by
`gap_x`/`gap_y` (`../conky/src/conky.cc:883–907`):
- `START` axis (top/left): `workarea.origin + gap`
- `END` axis (bottom/right): `workarea.end - textSize - gap`
- `MIDDLE` axis: `workarea.origin + workarea.size/2 - textSize/2 - gap`

**macOS equivalent**: `NSScreen.visibleFrame` is the workarea (excludes menu bar and
Dock); `NSScreen.frame` is the full screen (equivalent to "do not use for alignment").
The coordinate system in AppKit is bottom-left origin, so `top_*` positions must
add `visibleFrame.maxY - windowHeight` as the Y origin.

**Multi-monitor**: Use the screen containing the user-specified `monitor` index
(config setting, default 0) from `NSScreen.screens`. Fall back to `NSScreen.main`
if index is out of range.

**Defaults** (from `conky.cc:328–329`): `gap_x = 5`, `gap_y = 60`, `alignment = top_left`.

#### Window frame computation (Swift pseudocode)

```
func computeOrigin(screen: NSScreen, alignment: Alignment, 
                   gap: CGPoint, windowSize: CGSize) -> CGPoint {
    let vf = screen.visibleFrame  // AppKit bottom-left origin
    let x: CGFloat
    let y: CGFloat
    switch alignment.horizontal {
    case .left:   x = vf.minX + gap.x
    case .right:  x = vf.maxX - windowSize.width - gap.x
    case .middle: x = vf.midX - windowSize.width / 2 - gap.x
    }
    switch alignment.vertical {
    case .top:    y = vf.maxY - windowSize.height - gap.y
    case .bottom: y = vf.minY + gap.y
    case .middle: y = vf.midY - windowSize.height / 2 - gap.y
    }
    return CGPoint(x: x, y: y)
}
```

`gap.y` sign for `top`: subtract (pushing down from top edge), consistent with
`conky.cc:883` (`xy.y = workarea.y + gap_y` in Conky's top-origin; flipped in
AppKit's bottom-origin).

#### Window type → macOS window level

Conky's `own_window_type` enum (source: `gui.cc:133–138`; `config_settings.yaml:457–492`):

| Conky type  | macOS equivalent | Implementation |
|-------------|------------------|----------------|
| `desktop`   | Below normal windows, visible on all Spaces | `NSWindow.level = .init(rawValue: Int(CGWindowLevelForKey(.desktopWindow)))` + `collectionBehavior = [.canJoinAllSpaces, .stationary]` |
| `dock`      | Above desktop, below normal windows | `NSWindow.level = NSNormalWindowLevel - 1` + `collectionBehavior = [.canJoinAllSpaces, .stationary]` |
| `panel`     | Same as `dock` (no strut reservation on macOS) | same as dock |
| `normal`    | Normal floating window | `NSWindow.level = NSNormalWindowLevel` |
| `utility`   | Utility palette (above normal) | `NSWindow.level = NSFloatingWindowLevel` |
| `override`  | Root-window equivalent — not achievable without private API | Log a warning, fall back to `desktop` |

Source for XRG's level helper: `XRGGraphWindow.m:901–913` (three levels: Normal, Floating, `kCGBackstopMenuLevel`).

**Recommended v1 default**: `desktop` type — most common Conky use-case; sits below
normal windows and persists across Spaces, identical to XRG's documented behavior.

#### Window hints → macOS properties

| Conky hint (`own_window_hints`) | macOS property |
|----------------------------------|----------------|
| `above` | `NSWindow.level = NSFloatingWindowLevel` |
| `below` | `NSWindow.level = .init(Int(CGWindowLevelForKey(.desktopWindow)))` |
| `sticky` | `collectionBehavior` ∋ `.canJoinAllSpaces` |
| `skip_pager` / `skip_taskbar` | Automatic with borderless + accessory activation policy |
| `undecorated` | `NSWindow.styleMask = .borderless` (already the default) |

#### Window transparency & chrome

XRG's working pattern (`XRGGraphWindow.m:276–284`):
- `setBackgroundColor(.clear)` — no window background fill
- `setOpaque(false)` — allows per-pixel alpha in the view
- `setAlphaValue(0.99)` — forces compositing pass (do not use `1.0` or shadow
  artifacts appear with `hasShadow = false`)
- `setHasShadow(false)` — no drop shadow (user-configurable via `draw_shades`)

`NSBorderlessWindowMask` (`.borderless`) is the correct `styleMask`. This window
style cannot become key by default — XRG works around this with
`canBecomeKeyWindow` override returning `YES` (`XRGGraphWindow.m:960`). We do
NOT need key status for a passive monitor, so do not override this; explicitly
call `orderFront(nil)` at launch.

#### App presentation mode

XRG uses `LSUIElement = true` in Info.plist (`XRG-Info.plist:48`) to hide the
Dock icon and run as an agent app. Native Conky should do the same. The activation
policy is `NSApplicationActivationPolicyAccessory` at launch; the user can
optionally expose a menu-bar icon or status item for settings access (v2).

#### Sizing

Config settings (source: `config_settings.yaml:338–352`; defaults in `conky.cc:347–354`):
- `minimum_width` (default 0) → `NSWindow.minSize.width`
- `minimum_height` (default 0) → `NSWindow.minSize.height`  
- `maximum_width` (default 0 = no limit) → `NSWindow.maxSize.width` if > 0

Window grows to fit rendered text. After each `TextTemplate.evaluate` + measure pass
(§2.1 Phase 3), call `setFrame(_:display:animate:false)` if the size changed. Avoid
the default AppKit animation on size change — it produces visible flicker for a
passive monitor.

#### Draggable / `none` alignment mode

When `alignment = none`, the window position is user-controlled. XRG implements a
snap-to-edge behavior with a 20-point threshold (`XRGGraphWindow.m:1051–1100`),
iterating `NSScreen.screens` to find which screen the window center falls on, then
snapping to the nearest edge. This is the correct model:
- Track drag with `windowDidMove` delegate.
- Snap to nearest screen edge within threshold.
- Persist `frame.origin` to `UserDefaults` (keyed by `windowOriginX`/`windowOriginY`
  as in XRG, or as a `NSWindow.frameAutosaveName`).

For non-`none` alignments, `setMovable(false)` on the window prevents accidental dragging
(confirmed: `XRGGraphWindow.m:77` sets `[self setMovable:NO]` in init; Lahey
should set this when alignment ≠ none).

#### Spaces and Mission Control

- `canJoinAllSpaces`: window appears on every Space (correct for `desktop`/`dock`).
- `stationary`: window does not move to active Space during Space switch (correct
  for a background monitor; prevents the window from jumping to front).
- For `normal` type: default behavior (window on its assigned Space) is correct.
- Neither XRG nor Conky manage Exposé/Mission Control visibility explicitly; the
  window level and `skip_pager` equivalent (borderless + accessory) handle it.

#### Open questions / risks

1. `CGWindowLevelForKey(.desktopWindow)` returns the level that sits just above the
   wallpaper. Verify this places the window below all normal app windows and above
   the desktop background on macOS 14+.
2. Menubar-only displays (MacBook with external monitor) — on a clamshell, `NSScreen.main`
   may change; `NSScreen.screens[0]` is not guaranteed to have the menu bar. Recommend
   exposing a `monitor` config key (integer index into `NSScreen.screens`) and documenting
   that index 0 = first screen (not necessarily menu-bar screen).
3. `NSWindowCollectionBehaviorStationary` prevents window-switch animations from
   including the window but does not suppress it in full-screen transitions.
   Test on macOS 14 (Sonoma) — behavior may have changed with Stage Manager.

⚠️ REQUIRES OPERATOR ACTION: test `desktop` window type on macOS 14+:
  - launch a borderless NSWindow at `desktopWindow` level with
    `canJoinAllSpaces + stationary` collection behavior
  - verify: (a) window visible on all Spaces; (b) window below all normal app windows;
    (c) window not in Mission Control thumbnails; (d) window survives Space switch
    without moving; (e) window does not appear in Cmd+Tab switcher.
  Expected pass: all five. If (b) fails on macOS 14, try `CGWindowLevelForKey(.backstopMenu)`.

### 2.3 TextTemplate grammar — directive families and v1 scope

**Area**: engine · **Type**: spec · **Priority**: P0

#### Overview

The TextTemplate grammar is the set of `${...}` and bare `$word` directives that
`conky.text` may contain. This spec enumerates every directive family, with citations
to the tokenizer, and declares which families are in scope for v1 vs. deferred.

#### Tokenizer algorithm (extract_variable_text_internal — core.cc:2101–2253)

The scanner is a single-pass character scanner over the raw `conky.text` string
(already after template pre-pass, see below). Pseudocode:

```
while *p != '\0':
    if *p == '\n'  → increment line counter
    if *p == '$':
        flush plain-text run [s, p)
        if *p == '$'       → emit literal '$'; p+=2; continue       [core.cc:2229]
        if *p == '{'       → scan for matching '}' (brace-nesting); extract content
                             p advances to first '{'+1; inner brl/brr counter
                             handles nested braces (e.g. ${if_match ${cpu} > 50})
                                                                     [core.cc:2147–2157]
        else               → scan [a-zA-Z0-9_]* (no-arg bare $word) [core.cc:2159–2165]
        buf = extracted token; lowercase(buf)                        [core.cc:2200–2205]
        if getenv(buf) != nil → emit env value as plain text         [core.cc:2179–2185]
        else → space-split buf into (name, arg); construct_text_object(name, arg)
                                                                     [core.cc:2189–2208]
    elif *p == '\' && *(p+1) == '#' → strfold(p,1); emit '#'       [core.cc:2233–2234]
    elif *p == '#' → remove_comment(p) strips to EOL                [core.cc:2235–2241]
```

**Critical invariants** the Swift parser must replicate:
1. **Brace nesting**: `${if_match ${cpu} > 50}` is legal — inner `${cpu}` does NOT
   close the outer `}`. Scanner counts brl/brr (`core.cc:2148–2157`).
2. **Case-folding**: variable names are lowercased before lookup (`core.cc:2200`).
   `${CPU}` and `${cpu}` are the same object.
3. **Env-var priority**: env var check precedes object dispatch; any env var can
   shadow a Conky object name (`core.cc:2179–2185`). In v1 implement via
   `ProcessInfo.environment`.
4. **Unknown objects** are emitted as the literal string `${name}` rather than
   erroring (`core.cc:2219–2223`). Swift parser must do the same.
5. **Comment stripping**: `#` not preceded by `\` and not inside `${...}` removes
   the rest of the line including the newline. `\#` → literal `#`.
6. **No-arg form** `$word`: scans only `[a-zA-Z0-9_]` — stops at any other char
   (`core.cc:2161–2165`). So `$cpu%` emits cpu value then literal `%`.

#### Directive family 1 — Template macro pre-pass (templateN)

**Before** the main tokenizer runs, `find_and_replace_templates` (template.cc:166–243)
does a complete pass over the raw string, replacing all `${templateN [args]}` and
`$templateN` with the macro body. The body uses:
- `\N` (1-indexed) → Nth space-separated argument (template.cc:73–92)
- `\\` → literal `\`
- `\ ` → literal space (preserves space in arg)
- `\n` → newline

Nesting: the pre-pass loops (`core.cc:2113–2118`) until no more templates are found,
so templates can reference other templates. Impose a depth guard of **10 iterations**
in Swift (same guard recommended for `eval` and `execp` recursion).

**v1 scope: P0** — pure string substitution, no system calls, no VM.

#### Directive family 2 — Layout/style directives (no text output)

These emit no text. They mutate `RenderContext` (font, color, cursor). All confirmed
in `core.cc:753–840` and `specials.h:52–70`.

| Directive | Syntax | Effect | Priority |
|-----------|--------|--------|----------|
| `color` | `${color [#RRGGBB\|name]}` | Set FG color | P0 |
| `color0`–`color9` | `${colorN}` | Set FG to preset N | P0 |
| `#RRGGBB` shorthand | `#RRGGBB` (bare, no `${}`) | Same as `${color #RRGGBB}` | P0 |
| `outlinecolor` | `${outlinecolor [color]}` | Set outline color | P1 |
| `shadecolor` | `${shadecolor [color]}` | Set shade/background color | P1 |
| `font` | `${font [desc]}` | Set font | P0 |
| `font0`–`font9` | `${fontN}` | Set font to preset N | P0 |
| `offset` | `${offset x}` | cursorX += x | P0 |
| `voffset` | `${voffset y}` | cursorY += y | P0 |
| `goto` | `${goto x}` | cursorX = x (absolute) | P0 |
| `tab` | `${tab [start [step]]}` | Advance to next tab stop | P0 |
| `alignr` | `${alignr [gap]}` | Right-align; needs per-line lookahead | P0 |
| `alignc` | `${alignc [gap]}` | Center-align; needs per-line lookahead | P0 |

**Color parsing**: Conky's `parse_color()` handles `#RRGGBB`, `#RGB` (3-hex shorthand
expanded to 6), and named X11 colors (from a static table). The `#RRGGBB` shorthand
triggers at `core.cc:408` when `s[0] == '#'`, bypassing all object lookup.

For the Swift parser: when the scanner emits a token after `$` that starts with `#`,
treat it as `${color #…}` directly. Named colors: implement a table of the ~100 most
common X11 names for v1; full X11 table for v2.

#### Directive family 3 — Graphical elements (produce inline widget)

These produce a `RenderFragment.graphicalElement` and advance `cursorX` by widget width.
All confirmed in `specials.h:52–70` and registered in `core.cc:700–752`.

| Directive | Variants | Priority |
|-----------|----------|----------|
| `hr` | `${hr [height]}` | P1 |
| `stippled_hr` | `${stippled_hr [height [bits [interval]]]}` | P2 |
| `bar` | `${bar [h],[w] obj …}`, `${execbar …}`, `${execibar …}` | P0 |
| `gauge` | `${gauge [h],[w] obj …}`, `${execgauge …}`, `${execigauge …}` | P1 |
| `graph` | `${graph [h],[w] [obj …] [-l] [-t] [-x] [-y]}`, exec variants | P1 |

The `bar`/`gauge`/`graph` directives do NOT implement their own data collection —
they consume a numeric value from an inner `ConkyObject` (e.g. `cpu`, `memperc`).
In Swift, these are `TemplateNode.graphicalElement(style:, source: ConkyObject)`.

#### Directive family 4 — Conditionals (parse-time tree structure)

**Key finding**: `else` and `endif` are consumed during parsing and do NOT appear
as nodes in the final `TemplateNode` tree (confirmed: iter 15 — `text_object.cc:90–181`,
`core.cc:854–860`). The parser maintains an `ifblock_opaque` stack.

Syntax:
```
${if_*} ... ${else} ... ${endif}
```
The `${else}` branch is optional. Nesting is legal (stack-based).

**Swift equivalent** — recursive-descent parser with explicit stack:

```swift
// Planning sketch — not final code
func parseConditional() -> TemplateNode {
    // parse if_* arguments → create ConkyConditional
    // parse thenBranch until ${else} or ${endif}
    // if ${else}: parse elseBranch until ${endif}
    return .conditional(test: cond, thenBranch: then, elseBranch: else_)
}
```

Verified v1 conditionals (confirmed macOS-feasible from iter 15):
- 🟢 P0: `if_empty`, `if_match`, `if_existing`, `if_mounted`, `if_running`, `if_up`, `if_updatenr`
- 🟡 P2: `if_gw` (SystemConfiguration), `if_mixer_mute` (CoreAudio)
- Remaining: 6× 🔴 drop (MPD, PulseAudio×3, ThinkPad SMAPI, XMMS2)

#### Directive family 5 — Data substitution objects

All ~200 data objects from the parity matrix (`variables.yaml`). Evaluated at update
time; emit text into the `[RenderFragment]` stream. The full feasibility table is in
`parity-matrix.md`. v1 P0 objects: all 🟢 items across CPU, memory, disk, network,
battery, time/date, users/sysinfo, exec groups.

#### Directive family 6 — Recursive evaluation

These objects re-parse their output (or argument) as a sub-template. Each requires
the Swift `TextTemplate.evaluate` to call itself recursively.

| Directive | Behavior | Depth guard | Priority |
|-----------|----------|-------------|----------|
| `${eval expr}` | Output of data objects in `expr` is re-parsed as a template (`core.cc:858`) | 10 levels | P1 |
| `${execp cmd}` | Shell stdout is re-parsed as a template (`exec.cc:233–248` — hash caching) | 10 levels | P0 |
| `${texecpi interval cmd}` | Like `execp` but non-blocking; output cached | 10 levels | P1 |
| `${lua_parse func}` | Lua return value re-parsed as template (`llua.cc`) | 10 levels | P2 (ADR-0002 v2) |

**Hash caching** for `execp`: Conky checks if stdout changed before re-parsing
(`exec.cc:233–248`). Swift equivalent: store `lastOutputHash: UInt64` on
`ExecDataSource`; if `hashValue == lastOutputHash`, reuse cached `[TemplateNode]`
sub-tree rather than re-parsing.

#### Directive family 7 — Container objects (deferred)

These wrap a sub-template with additional behavior:

| Directive | Behavior | Status |
|-----------|----------|--------|
| `${scroll w [dir [step [interval]]] inner}` | Scrolling text column | P2 — needs `ObjectState` dict (open backlog lead) |
| `${combine left right}` | Two sub-templates side-by-side | P2 — less common |
| `${no_update expr}` | Evaluate once at startup, never re-evaluate | P3 — obscure |

**`scroll`** specifically: the inner sub-template is parsed once; on each update
cycle, only the visible window (offset by `charOffset`) is rendered. `charOffset` is
per-instance mutable state — the `ObjectState` dict design (backlog) must be resolved
before implementing this.

#### v1 Grammar scope summary

| Family | v1 | v2 / deferred |
|--------|----|----|
| Plain text, `$$`, `\#`, comment | ✅ P0 | — |
| Template macro (`templateN`) | ✅ P0 | — |
| Env var lookup | ✅ P0 | — |
| Layout/style directives | ✅ P0–P1 | — |
| `#RRGGBB` shorthand | ✅ P0 | — |
| Conditionals (🟢 set) | ✅ P0 | `if_gw`, `if_mixer_mute` (P2) |
| Data substitution objects | ✅ P0–P1 (🟢 set) | 🟡/🔴 per matrix |
| `bar` graphical element | ✅ P0 | — |
| `gauge`/`graph` graphical elements | ✅ P1 | — |
| `hr`/`stippled_hr` | P1/P2 | — |
| `exec`/`execp` family | ✅ P0–P1 | — |
| `eval` | ✅ P1 | — |
| `scroll` | — | P2 (needs ObjectState) |
| `combine` | — | P2 |
| `no_update` | — | P3 |
| `${lua*}` | — | P2 (ADR-0002 v2, Lua VM) |

#### Open questions / risks

1. **Named color table**: Conky resolves X11 color names at parse time. The full X11
   table has ~750 entries. v1 can implement a ~100-name subset (the most common:
   `white`, `black`, `red`, `green`, `blue`, `yellow`, `gray`, `orange`, etc.);
   unrecognized names fall back to `default_color`. Full table for v2.

2. **No-arg `$word` precedence**: `$cpu%` is parsed as (`cpu`, then `%`). But
   `$memperc` could conflict with `$mem` + `perc` if the scanner stops at the wrong
   character. The Conky rule is `[a-zA-Z0-9_]*` — greedy — so `$memperc` is always
   the object `memperc`, not `mem` + `perc`. The Swift scanner must match this exactly.

3. **Unknown object passthrough**: emitting `${name}` for unknown objects is the
   correct Conky behavior. However, it can silently mask typos. In debug mode, log
   a warning before falling through to passthrough.

4. **Brace nesting depth**: Conky has no depth guard on the `{}`-matching scan.
   The Swift parser should impose a limit (e.g., 32 levels) to prevent DoS from
   a malformed config.

### 2.4 ObjectState — per-instance mutable state (scroll, blink, graph)

**Area**: engine · **Type**: spec · **Priority**: P2

#### Problem

Three object types require mutable state that persists *between* update cycles.
In Conky, this state is stored on heap-allocated `text_object` and `special_node`
structs that live for the lifetime of the parsed template. In Swift, where
`TemplateNode` is a value-type `enum`, a different mechanism is needed.

Sources consulted:
- `../conky/src/content/scroll.cc:78–88` — `struct scroll_data` definition
- `../conky/src/common.cc:844–861` — `print_blink` with its two `static` locals
- `../conky/src/content/specials.h:75–97` — `struct special_node` with `graph_data: std::vector<double>`
- `../conky/doc/variables.yaml` — `blink` and `scroll` object definitions

#### State per object type

| Object | Mutable state | Conky storage | Update pattern |
|--------|--------------|---------------|----------------|
| `blink` | `visible: Bool` | `static int visible` in `print_blink` (`common.cc:848`) | Toggle on every `evaluate()` call |
| `scroll` | `start: Int` (current char offset), `wait: Int` (pause countdown) | `scroll_data.start/wait` in `obj->data.opaque` (`scroll.cc:78–87`) | Advance `start` by `step` after each render |
| `graph` | `history: CircularBuffer<Double>` (ring buffer), `scale: Double` | `special_node.graph_data: std::vector<double>` + `special_node.scale` (`specials.h:80–84`) | Append new sample; evict oldest at max-width |

#### Key findings from source

**Blink** (`common.cc:844–861`):
- Conky uses `static int visible = 1` — a **function-static shared across ALL blink
  instances** in the whole program. Multiple `${blink}` objects toggle in lock-step.
  This is an acknowledged wart, not a design goal.
- Toggle happens on every call to `generate_text_internal`, i.e., at `update_interval`
  rate — no separate timer. Blink rate = update rate.
- Swift improvement: give each `BlinkObject` its own `visible` flag (per-instance),
  eliminating the shared-static wart. Blink rate still = `update_interval`.

**Scroll** (`scroll.cc:78–203`):
- Config args (`show`, `step`, `direction`, `wait_arg`) are parsed once and stored
  as constants. Only `start` and `wait` evolve across updates.
- The sub-template text is evaluated fresh each update via `generate_text_internal`,
  then the window `[start, start+show)` (in characters) is extracted.
- After rendering, `start` advances by `step` (mod text length). At the end,
  `wait` counts down from `wait_arg` before resetting.
- In Swift: the inner `[TemplateNode]` is evaluated to `[RenderFragment]` each
  update; then `start` characters are skipped and `show` characters are rendered.
  `start` counts Unicode scalar offsets (not byte offsets, unlike Conky's char*).
- Multi-line output in Conky is flattened with `|` as line separator
  (`scroll.cc:215–218`). Swift should replicate this.

**Graph** (`specials.h:75–97`):
- `graph_data: std::vector<double>` is the history ring buffer; `graph_width`
  is the max number of samples stored.
- `scale: double` tracks the current maximum for auto-scaling (when `scaled = 1`).
- In Swift: `history: [Double]` (capacity = `width` config arg); `maxValue: Double`
  for auto-scaling. Append on each `evaluate()`, drop oldest when at capacity.

#### Design: class-based stateful objects (no separate ObjectState dict)

**The key insight**: `TemplateNode` is a value-type `enum`, but storing a class
reference inside a value-type is legal and correct Swift. When the enum value is
copied, only the *reference* is copied — both copies point to the same heap object.
This means the class instance's mutable properties persist across evaluate() calls
even though the tree itself is treated as an immutable value.

```
// Pseudo-Swift — planning sketch only, not final code

// Stateless objects are structs — no overhead
struct TimeObject: ConkyObject { ... }
struct CPUObject: ConkyObject { ... }

// Stateful objects are classes — reference semantics give free identity
final class BlinkObject: ConkyObject {
    private var visible: Bool = true
    // (constants set at parse time:)
    let innerNodes: [TemplateNode]

    func evaluate(data: DataContext, context: RenderContext) -> [RenderFragment] {
        defer { visible.toggle() }   // toggle after render, before next call
        if visible {
            return innerNodes.flatMap { $0.evaluate(data: data, context: context) }
        } else {
            // emit spaces matching last rendered width
            // (measure once, cache as lastWidth: Int)
            return [.text(String(repeating: " ", count: lastWidth), attrs: context)]
        }
    }
}

final class ScrollObject: ConkyObject {
    private var start: Int = 0   // char offset into rendered text
    private var wait: Int = 0
    // (constants:)
    let show: Int; let step: Int; let direction: ScrollDirection; let waitArg: Int
    let innerNodes: [TemplateNode]
    ...
}

final class GraphObject: ConkyObject {
    private var history: [Double] = []
    private var maxValue: Double = 1.0  // for auto-scale
    // (constants:)
    let width: Int; let height: Int; let autoScale: Bool; ...
    let source: ConkyObject
    ...
}
```

`TemplateNode.dataObject(ConkyObject)` stores any `ConkyObject` — both struct and
class instances. When a `BlinkObject`, `ScrollObject`, or `GraphObject` is stored
there, the reference is stable for the lifetime of the parsed template tree.

**No `ObjectState` dictionary is needed.** The class instance IS its own stable key.

#### `blink` width tracking

The `lastWidth` problem for blink: when `visible = false`, Conky fills with spaces
equal to `last_len` (the length of the last non-blank render). Swift equivalent:
cache the last rendered character count in `var lastCharWidth: Int` on `BlinkObject`.
Set it on every visible render; use it to pad blanks on invisible renders.
`CTLineGetTypographicBounds` is NOT needed here — only character count, not pixels.

#### Interaction with §2.1 RenderFragment stream

`ScrollObject.evaluate()` and `BlinkObject.evaluate()` both produce `[RenderFragment]`
— they are `ConkyObject` protocol conformers and slot directly into the existing
evaluation pipeline from §2.1. No changes to the pipeline protocol are required.

`GraphObject.evaluate()` produces a single `.graphicalElement(.graph(...))` fragment,
updated with the latest sample. Same protocol; no pipeline changes.

#### Open questions / risks

1. **Blink blanking width**: character-count-based blanking is approximate when the
   blinking text uses variable-width characters (e.g. CJK). Pixel-accurate blanking
   would require measuring glyph advances via CoreText. For v1, character-count
   approximation is acceptable (matches Conky's own comment: "blinking like this can
   look a bit ugly if the chars in the font don't have the same width",
   `common.cc:845–846`).
2. **Scroll and color resets**: Conky resets the foreground color at the end of
   every `${scroll}` render (`scroll.cc:322–326`, using `sd->resetcolor`). In Swift,
   `ScrollObject.evaluate()` should append a `.layoutDirective(.color(resetColor))`
   fragment at the end, where `resetColor` is the `RenderContext.currentColor` at
   the time the scroll object was parsed.

## §3 Parity

See `parity-matrix.md` for per-object detail with citations.

### Layout & formatting (iter 3 — complete)

26 objects: `alignc`, `alignr`, `color`/`color0–9`, `font`/`font0–9`, `goto`,
`offset`, `voffset`, `tab`, `hr`, `stippled_hr`, `blink`, `outlinecolor`,
`shadecolor`, `lowercase`, `uppercase`, `startcase`, `rstrip`, `lines`, `words`,
`scroll`, `combine`, `eval`, `template0–9`.

**Feasibility**: 25× 🟢 · 1× 🟡 (`blink` — needs sub-interval timer). Zero 🔴.

**macOS API surface**: `NSAttributedString` attributes (foregroundColor, font,
backgroundColor, strokeColor/Width, kern, baselineOffset), `NSParagraphStyle` /
`NSTextTab` (tabs), `NSBezierPath` (hr/stippled_hr), Swift `String` stdlib,
Foundation file I/O, `DispatchSourceTimer` (scroll, blink).

**Key architectural finding**: All P0/P1 layout objects require a **`RenderContext`**
struct threaded through `TextTemplate.evaluate()` carrying `{currentFont,
currentColor, currentOutlineColor, currentShadeColor, cursorX, cursorY}`. This
is the foundational shape for the `TextTemplate` + `Renderer` subsystem.

**`templateN`**: Pure text substitution with `\N` arg references. Zero external
API — a Swift `backslash_escape` function replacing the logic in
`../conky/src/content/template.cc:49–166`. Nesting requires a depth guard (max
10 recursions, same for `eval`).

## §4 Roadmap detail

> Phase boundaries are **GATES, not deadlines**. Each phase has an explicit entry
> condition; do not begin implementation of a phase before its gate is cleared.
> Task ordering within a phase is a recommendation, not a strict sequence.
> All tasks here derive from the parity matrix (`parity-matrix.md`), subsystem
> specs (§2), and ADR recommendations (§1/`decisions.md`).

### Phase 0 — Decisions & spike *(current)*

**Entry condition**: none — planning proceeds immediately.

**Exit gate**: ADR-0001 spike measured and PASSED; ADR-0002 scope committed
(corpus survey optional but recommended); ADR-0003 name chosen.

| Task | Status | Notes |
|------|--------|-------|
| ADR-0001: spec perf spike artifacts | ✅ complete | `decisions.md §ADR-0001` |
| ADR-0001: RUN the spike (`powermetrics`) | ⚠️ OPERATOR | See §5 |
| ADR-0002: survey shipped configs + settings | ✅ complete | `decisions.md §ADR-0002` |
| ADR-0002: corpus survey (validate 80% claim) | ⚠️ OPERATOR | See §5; non-blocking for Phase 1 |
| ADR-0003: project name + license | ☐ open | Non-blocking until Phase 5 |
| Parity matrix: all major groups | ✅ complete | 12 groups; text-utils + feeds/music/mixer pending but ≤ 10 objects, mostly 🔴 |

**Planning deliverables produced** (sufficient to start Phase 1 once spike passes):

- DesktopWindow placement spec (§2.2): alignment grid, window levels, XRG transparency pattern.
- TextTemplate engine spec (§2.1): 4-phase pipeline, RenderContext, RenderFragment.
- TextTemplate grammar spec (§2.3): 7 directive families, tokenizer invariants.
- Parity matrix: 190+ objects mapped to macOS APIs with feasibility and priority.

---

### Phase 1 — Walking skeleton

**Entry gate**: ADR-0001 spike PASSED (idle CPU < 0.5% absolute, wakeups ≤ 3/s).
If it fails, halt and redesign around the hybrid approach (ADR-0001 Option 2) before
continuing.

**Goal**: A running `.app` that displays one live data object (`${time}` or
`${uptime}`) in a desktop-level transparent window, updating at 1 Hz.

#### P1-1 DesktopWindow (§2.2)

- `NSWindow` subclass: `.borderless` styleMask, `setOpaque(false)`,
  `setBackgroundColor(.clear)`, `setAlphaValue(0.99)`, `setHasShadow(false)`.
  Pattern: `XRGGraphWindow.m:276–284`.
- Window level: `CGWindowLevelForKey(.desktopWindow)` +
  `collectionBehavior = [.canJoinAllSpaces, .stationary]`.
- `LSUIElement = true` in Info.plist (agent app, no Dock icon). Source: `XRG-Info.plist:48`.
- Placement: implement `computeOrigin(screen:alignment:gap:windowSize:)` for all
  10 positions (9-grid + none). Source: `gui.cc:106–138`, `conky.cc:883–907`.
  Use `NSScreen.visibleFrame` (excludes menu bar + Dock).
- `alignment = none`: draggable + `NSFrameAutosaveName` persistence; skip snap-to-edge
  for Phase 1 (add in Phase 5 polish if desired).
- `setMovable(false)` for all non-none alignments. Source: `XRGGraphWindow.m:77`.
- Hardcode `alignment = top_right`, `gap_x = 5`, `gap_y = 60` for Phase 1;
  config hookup is Phase 2.

#### P1-2 UpdateLoop

- `DispatchSourceTimer` with `leeway = .milliseconds(100)` (keeps wakeups ≤ 3/s
  at 1 Hz — confirmed by ADR-0001 spike spec analysis).
- Fire on `DispatchQueue.main` for thread-safe view updates.
- Initial `update_interval = 3.0 s` (Conky default; `conky.cc:220–221`).
- Config hookup in Phase 2.

#### P1-3 Minimal TextTemplate parser + evaluator

- Implement only the subset needed for Phase 1: `${time}`, `${uptime}`,
  `${uptime_short}` — the three objects with no argument-parsing complexity.
- Tokenizer: the character scanner from §2.3 (plain text + `${}` extraction).
  Full directive families in Phase 2.
- `ConkyObject` protocol: `evaluate(data: DataContext, context: RenderContext) -> [RenderFragment]`.
- Evaluate → `[RenderFragment]` → draw as `NSAttributedString` in view.

#### P1-4 TimeDataSource

- `time`/`utime`: `strftime()` via `import Darwin`. Source: `timeinfo.cc:1–97`.
- `uptime`/`uptime_short`: `sysctl(CTL_KERN, KERN_BOOTTIME)` → `struct timeval` →
  subtract from `gettimeofday()`. Source: `darwin.mm:369–382`.
- Both are pure read-only calls; safe to run on main queue at 1 Hz.

#### P1-5 CoreText renderer

- `NSView.draw(_:)` subclass. Phase 1 `LineRenderer`: draw a single `.text`
  `RenderFragment` as `NSAttributedString` at `(cursorX, cursorY)`.
- Default font: `NSFont.monospacedSystemFont(ofSize: 12, weight: .regular)`.
- Default color: `NSColor.white`.
- No layout directives (alignr/alignc/goto/etc.) in Phase 1 — left-aligned only.
- Full renderer (two-pass, all directives) in Phase 2.

**Phase 1 success criteria**:
1. `.app` launches; desktop-level window visible on all Spaces.
2. Window appears below all normal app windows.
3. `${time %H:%M:%S}` updates each second; `${uptime}` updates each second.
4. Window does not appear in Cmd+Tab switcher.
5. `powermetrics` confirms idle CPU < 0.5% between updates.

---

### Phase 2 — Core object model + config

**Entry gate**: Phase 1 walking skeleton demonstrably working.

**Goal**: A configurable port that reads a native config file and renders the full
set of P0 🟢 data objects with correct layout directives.

#### P2-1 ObjectRegistry + full ConkyObject protocol

- `ObjectRegistry`: maps lowercased name → `(String) -> ConkyObject` factory,
  bootstrapped at app launch (mirrors `construct_text_object`, `core.cc:556–2099`).
- Implement all P0 🟢 `ConkyObject` types from the parity matrix.
- Wire `TextTemplate.evaluate` through the registry.

#### P2-2 Full TextTemplate parser (§2.3)

Implement all 7 directive families in P0/P1 scope:
- **Family 1** Template macro pre-pass: `find_and_replace_templates` equivalent;
  max 10 iterations depth guard. Source: `template.cc:166–243`.
- **Family 2** Layout/style directives (P0): `color`, `font`, `offset`, `voffset`,
  `goto`, `tab`, `alignr`, `alignc`, `#RRGGBB` shorthand. Source: `core.cc:753–840`.
- **Family 3** `bar` graphical element (P0); `gauge`/`graph`/`hr` in Phase 3.
- **Family 4** Conditionals P0 set: `if_empty`, `if_match`, `if_existing`,
  `if_mounted`, `if_running`, `if_up`, `if_updatenr` + parse-time `else`/`endif`
  stack. Source: `text_object.cc:90–181`, `core.cc:854–860`.
- **Family 5** All P0 🟢 data objects from parity matrix.
- **Family 6** `execp` (P0): `Foundation.Process` + `/bin/sh -c` + output-hash
  caching (`exec.cc:233–248`).
- Tokenizer invariants: brace nesting, case-folding, env-var priority,
  unknown-object passthrough, comment stripping — all from §2.3.

#### P2-3 Full LineRenderer (§2.1 Phases 3–4)

- Two-pass per-line algorithm for `alignr`/`alignc` using `CTLineGetTypographicBounds`.
- `RenderContext` struct (8 fields): `cursorX`, `cursorY`, `currentFont`,
  `currentColor`, `currentOutlineColor`, `currentShadeColor`, `lineHeight`,
  `lineAscent`.
- Split `[RenderFragment]` into lines at `.lineBreak`; draw each line with the
  two-pass cursor-computation approach from §2.1.
- Dispatch all `LayoutDirective` cases: `alignR`, `alignC`, `goto_`, `tab`,
  `offset`, `voffset`, `font`, `color`, `outlineColor`, `shadeColor`.

#### P2-4 conkyrc shim — Lua-subset parser (ADR-0002 v1)

- Recursive-descent parser for the static pattern:
  ```
  conky.config = { key = value, ... }
  conky.text = [[ ... ]]
  ```
  Values supported: Lua strings (single/double-quoted or `[[...]]`), numbers,
  booleans, `nil`. No Lua VM.
- Map config keys to `NativeConfig` struct; cover the core + macOS-feasible
  subset from the `config_settings.yaml` taxonomy (§1 ADR-0002).
- Graceful error on `lua_load`: log and exit with a clear message; do not crash.
- Native format (TOML or Swift struct literal) is the preferred v1 primary path;
  conkyrc shim is the compatibility secondary path.

#### P2-5 Core DataSources

All confirmed 🟢 from parity matrix. Update cadence: main `update_interval` timer
unless noted.

| DataSource | Key objects | macOS API | Parity iter |
|-----------|-------------|-----------|-------------|
| `CPUDataSource` | `cpu`, `cpuN`, `loadavg`, `loadgraph`, `top_*` | `host_processor_info(PROCESSOR_CPU_LOAD_INFO)`, `getloadavg()`, `proc_pidinfo(PROC_PIDTASKINFO)` | iter 4 |
| `MemoryDataSource` | `mem`, `memperc`, `memwired`, `memactive`, `meminactive`, `swap*` | `host_statistics64(HOST_VM_INFO64)`, `sysctl(HW_MEMSIZE)`, `sysctl(VM_SWAPUSAGE)` | iter 6 |
| `DiskDataSource` | `fs_*` (8 objects) | `statfs(2)` → `struct statfs`, `f_fstypename` | iter 8 |
| `NetworkDataSource` | `downspeed`, `upspeed`, `totaldown`, `totalup`, `addr`, wireless | `getifaddrs()` → `struct if_data`, CoreWLAN `CWInterface` | iter 7 |
| `TimeDataSource` | `time`, `utime`, `tztime`, `uptime`, `uptime_short`, `format_time` | `strftime()`, `sysctl(KERN_BOOTTIME)` | iter 12 |
| `SystemInfoDataSource` | `sysname`, `kernel`, `machine`, `nodename`, `uid_name`, `gid_name`, `conky_version` | `uname(2)`, `getpwuid()`, `getgrgid()` | iter 13 |
| `ExecDataSource` | `exec`, `execp`, `execi`, `execpi`, `execbar`, `execgraph` | `Foundation.Process`, `/bin/sh -c` | iter 14 |

**AS CPU frequency caveat**: `HW_CPU_FREQ` sysctl returns 0 on Apple Silicon;
use `sysctlbyname("hw.perflevel0.maxfreq")` for the `freq` object (iter 4 finding).

**Phase 2 success criteria**:
1. Read a native config file; apply `alignment`, `gap_x/y`, `update_interval`,
   `default_color`, `default_font`.
2. Read a static conkyrc (`conky.config = {...}` + `conky.text = [[...]]`);
   render it without Lua VM.
3. Render a multi-line template with `${cpu}`, `${mem}`, `${downspeed eth0}`,
   `${time}` using correct alignment and colors.
4. `${alignr}` positions text flush-right within the window width.
5. `${if_match ${cpu cpu0} > 80}HIGH${else}OK${endif}` evaluates correctly.

---

### Phase 3 — Rich rendering

**Entry gate**: Phase 2 core object model complete.

**Goal**: Graphical elements (bars/gauges/graphs), full font/color stacks, battery
and process stats — enough to render a feature-complete "typical" conkyrc.

#### P3-1 Graphical elements (CoreGraphics)

- **`bar`** (P0 if deferred from Phase 2, else P1 here): `NSBezierPath.fill`
  rectangle + border + filled fraction. Width/height from config args.
  Source: `specials.h:52–64`, `core.cc:700–715`.
- **`gauge`** (P1): arc path with `NSBezierPath.appendArc(center:radius:startAngle:endAngle:)`.
  Source: `specials.h:65–68`.
- **`graph`** (P1): fixed-width history ring buffer; `NSBezierPath.line(to:)` fill.
  Optional gradient via `NSGradient`. Source: `specials.h:68–70`.
- **`hr`** (P1): `NSBezierPath.stroke` horizontal line.
- **`stippled_hr`** (P2): dashed stroke pattern.
- All: `RenderFragment.graphicalElement` case; drawn at `(cursorX, cursorY)`;
  advance `cursorX` by widget `width`.

#### P3-2 Full font stack

- `font0`–`font9` presets: load `NSFont` descriptors at startup from config.
- `${font desc}` inline: parse Fontconfig-style name (`"Mono:size=12"`) →
  `NSFontDescriptor(name:size:)`. Log a warning for unrecognized descriptors;
  fall back to default font.
- `font_ascent`/`font_height` via `NSFont.ascender`, `NSFont.descender`,
  `NSFont.capHeight` (for `voffset`, `tab`, `hr` vertical centering).

#### P3-3 Full color stack

- `color0`–`color9` presets from config.
- Named X11 color table: ~100 most-common names for v1 (white, black, red, green,
  blue, yellow, gray, orange, cyan, magenta, purple, pink, brown, …); full
  750-name table for Phase 4.
- `#RRGGBB` and `#RGB` (3-hex expanded to 6): `core.cc:408–411`.
- `outlinecolor`/`shadecolor` inline directives (P1).

#### P3-4 Battery + P1 data sources

| DataSource | Key objects | macOS API | Parity iter |
|-----------|-------------|-----------|-------------|
| `BatteryDataSource` | `battery`, `battery_percent`, `battery_time`, `battery_status`, `pb_battery`, `battery_power_draw` | `IOPSCopyPowerSourcesInfo()` (status/percent/time), IOKit `IOPMPowerSource` (Amperage+Voltage for watts) | iter 9 |
| `TopProcessDataSource` | `top_name`, `top_pid`, `top_cpu`, `top_mem` (+ `top_io` 🟡) | `proc_listallpids()`, `proc_pidinfo(PROC_PIDTASKINFO)` — one shared pass | iter 4 |

#### P3-5 Exec + eval (P1)

- `eval` (P1): recursive `TextTemplate.evaluate` with depth guard (max 10 levels;
  matching `execp` hash-caching guard).
- `texeci` (P1): `Task.detached` + actor-isolated `ExecDataSource` — non-blocking
  model. Source: `exec.cc`, iter 14.
- `execbar`/`execibar`/`execgauge`/`execigauge` (P1): wire exec output → graphical
  element pipeline.

**Phase 3 success criteria**:
1. `${cpugraph}` and `${membar}` render proportionally to live values.
2. `${graph}` scrolls history correctly over 60+ updates without memory growth.
3. `${battery_status}` shows "Charging" / "Discharging" / "Full" on a MacBook.
4. `${top name 1}` shows the highest-CPU process name, updated on interval.
5. `${font Courier New:size=14}text` renders in the specified font.

---

### Phase 4 — Breadth (the long tail)

**Entry gate**: Phase 3 rich rendering complete. ADR-0003 name decided (needed for
public-release hygiene in Phase 5).

**Goal**: Remaining 🟡 objects, P2 features, Lua VM, macOS-native extension objects.

#### P4-1 ThermalDataSource (🟡 P2)

- **Intel** path: `IOServiceGetMatchingService("AppleSMC")` +
  `IOConnectCallStructMethod` to read 4CC keys (`TC0P` = CPU temp, `F0Ac` = fan
  speed). SMC 4CC encoding: temperature → sp78 (8.8 fixed-point), fan → fp2dot14.
  Pattern from `XRGTemperatureMiner.m:81`. Implement from scratch — do not copy
  XRG source; model technique only.
- **Apple Silicon** path: `IOHIDEventSystemClientCreate` +
  `kHIDUsage_AppleVendor_TemperatureSensor` matching. Pattern from
  `XRGAppleSiliconSensorMiner.m:50–88`.
- Update cadence: 5 s (`temperatureCounter % 5` guard, `XRGTemperatureMiner.m:114–118`).
- Proposed macOS-native extension objects: `cpu_temp` (P2 🟡), `fan_speed(N)`
  (P2 🟡), `fan_count` (P3 🟡).
- ⚠️ REQUIRES OPERATOR: verify Apple Silicon fan API (see parity-matrix.md thermal group).

#### P4-2 GPUDataSource (🟡/🔴 mix, P2)

- `IOServiceGetMatchingService(kIOAcceleratorClassName)` +
  `IORegistryEntryCreateCFProperties` → `PerformanceStatistics` dict.
  Pattern from `XRGGPUMiner.m:136–265`.
- 🟢 objects: `gpuutil`, GPU memory used/free/max/util, `modelname`
  (`IOPCIDevice["model"]` for discrete, `MTLDevice.name` for AS).
- 🟡 objects: `gputemp`, `fanspeed`, `fanlevel` — delegate to ThermalDataSource.
- 18× 🔴 (clock freqs, perf levels, membwutil, videoutil, pcieutil, etc.) — drop.
- ⚠️ REQUIRES OPERATOR: `ioreg -l -c IOAccelerator` key survey (see parity-matrix.md GPU group).

#### P4-3 DiskIODataSource (🟡 P1 — currently a darwin.mm stub)

- `IOServiceMatching("IOBlockStorageDriver")` +
  `IORegistryEntryCreateCFProperties` → `"Bytes (Read)"` / `"Bytes (Written)"`
  cumulative counters. Difference between consecutive updates = I/O rate.
- Feeds: `diskio`, `diskio_read`, `diskio_write`, and bar/graph variants.
- ⚠️ REQUIRES OPERATOR: `ioreg -l -c IOBlockStorageDriver` to confirm key names
  (see parity-matrix.md disk group).

#### P4-4 P2 interactive / container features

- **`scroll`**: Design `ObjectState` dict (open backlog lead) first; then implement
  per-object `charOffset` state + sliding-window render of inner sub-template.
- **`blink`**: Sub-interval `DispatchSourceTimer` at 0.5 Hz; toggle `blinkVisible`
  → redraw. No DataSource involvement.
- **`combine`**: Two sub-templates rendered side-by-side into one line.
- **`if_gw`** (P2 🟡): `SCDynamicStoreCopyValue("State:/Network/Global/IPv4")` →
  "Router" key.
- **`if_mixer_mute`** (P2 🟡): CoreAudio `kAudioDevicePropertyMute` on default
  output device.
- **Full X11 color table** (~750 names): add to color-name lookup.

#### P4-5 Lua VM embedding (ADR-0002 v2)

- Vendor Lua 5.4 as a SwiftPM C target (`~250–300 KB binary`, `~3–5 MB` idle RSS).
  **Do NOT use LuaJIT** — Apple Silicon support experimental/unofficial.
- `LuaRuntime` singleton actor: loads `lua_load`-specified scripts at startup;
  exposes `conky_`-prefixed function namespace (`llua.h:40`, `llua.cc:413–418`).
- Hooks: `lua_startup_hook`, `lua_shutdown_hook`, `lua_draw_hook_pre`,
  `lua_draw_hook_post`, `lua_mouse_hook`.
- Template variables: `${lua func}`, `${lua_read func}`, `${lua_bar func}`,
  `${lua_gauge func}`, `${lua_graph func}`, `${lua_parse func}`.
- **Gate**: ADR-0002 corpus survey done and confirms ≥ 30% of real configs need Lua
  (otherwise defer v2 further).

#### P4-6 Remaining 🟡 objects

- `user_names`/`user_number`/`user_terms`/`user_time`/`user_times`: implement as P3
  if `getutxent()` runtime test shows utmpx populated in Terminal/SSH; downgrade to
  🔴 drop if always empty. ⚠️ OPERATOR test required.
- `wireless_freq`: `CWChannel.centerFrequency` (macOS 13+). ⚠️ OPERATOR SDK check.
- `wireless_ap`: fix `hardwareAddress` → `CWInterface.bssid` (AP's MAC, not
  adapter's). ⚠️ OPERATOR verification required.
- `memavail` / `legacymem` / `buffers` / `cached`: document macOS-specific
  semantics (on macOS, buffers = cached = 0; `memwithbuffers = mem`).

---

### Phase 5 — Polish & public release

**Entry gate**: Phase 4 complete. ADR-0003 name finalized.

**Goal**: Shippable `.app`; passes performance budget; docs complete;
public-release hygiene.

#### P5-1 .app bundle + agent launch

- `NSApplicationActivationPolicyAccessory` + `LSUIElement = true` (agent mode,
  no Dock icon).
- Login item registration: `SMAppService.mainApp.register()` (macOS 13+ API).
- Optional menu-bar `NSStatusItem` for settings access (v2 enhancement, behind
  a config key).

#### P5-2 Performance regression pass

- Re-run ADR-0001 spike benchmark criteria against the Phase 4 build.
- Acceptance: idle CPU < 0.5%, wakeups ≤ 3/s, energy impact ≤ 2× Conky baseline,
  RSS < 100 MB.
- If any criterion fails: profile with Instruments (Time Profiler + Energy Log);
  find and fix hotspot before release.

#### P5-3 Multi-display support

- `NSScreen.screens[monitorIndex]` — expose `monitor` config key (integer index).
- Observe `NSApplicationDidChangeScreenParametersNotification`; recompute window
  frame on display connect/disconnect.
- Test: external monitor plug/unplug does not crash or strand the window.

#### P5-4 Spaces + Stage Manager compatibility

- Verify `desktopWindow` level + `[.canJoinAllSpaces, .stationary]` on macOS 14
  (Sonoma) and 15 (Sequoia) with Stage Manager ON and OFF. See §5 DesktopWindow
  test checklist.
- Verify window survives Space switch without moving.
- Verify window absent from Mission Control / Exposé thumbnails.

#### P5-5 Public-release hygiene

- Scrub usernames, hostnames, and absolute home paths from all source, docs, configs,
  and examples.
- Apply ADR-0003 final name everywhere (replace `Lahey` codename).
- License audit: Conky GPL-2+; XRG GPL-2. Port must be GPL-2+ compatible. Confirm
  no APSL-licensed XRG code is vendored (technique reference is fine; copying is not).
- Public README: build instructions, parity-matrix summary, config reference.

**Phase 5 success criteria**:
1. `.app` installs as login item; survives reboot; window appears on desktop at boot.
2. `powermetrics`: idle CPU < 0.5%, wakeups ≤ 3/s.
3. Window appears on all Spaces, including after Space switch and display change.
4. No private identifiers (usernames, hostnames, absolute home paths) in any public-facing file.
5. README renders correctly on GitHub; config reference covers all P0/P1 settings.

## §5 ⚠️ REQUIRES OPERATOR ACTION

### ADR-0001 perf spike — build and run the benchmark

**Why**: The fresh-Swift vs. hybrid decision (ADR-0001) is gated on measured idle performance. The planning loop cannot build or run code. An operator must build two minimal apps and measure them with `powermetrics`.

**What to build and measure**: See `decisions.md § ADR-0001 § Benchmark spike spec` for the complete step-by-step spec. Summary:
1. Build Conky for macOS in text-console mode (no X11/Wayland): `cmake -DBUILD_X11=OFF -DBUILD_WAYLAND=OFF ...`
2. Build the minimal Swift/AppKit spike (accessory NSApp + borderless NSWindow + DispatchSourceTimer 1 Hz / 100 ms leeway + one `host_processor_info()` call + one Core Text draw)
3. Run each alone for ≥3 min; sample with `sudo powermetrics --samplers cpu_power,tasks --show-process-wakeups --show-process-energy -i 5000 -n 12`
4. Also snapshot RSS: `ps -o pid,rss,comm -p <pid>`

**Pass criteria** (all four must be met):
- Swift idle CPU% ≤ 2× Conky baseline AND < 0.5% absolute on M-series
- Swift wakeups/s ≤ 3
- Swift energy impact score ≤ 2× Conky baseline
- Swift RSS < 100 MB

**When done**: Record the numbers in `docs/decisions/0001-impl-strategy.md`, pick Option 1 or 2, and update this plan accordingly. If Option 1 passes, proceed to Phase 1 implementation. If Option 2 (hybrid), the architecture must be redesigned before Phase 1 begins.

### ADR-0002 corpus survey — validate Lua-subset parser coverage

**Why**: The v1 conkyrc shim assumes ~80-90% of community configs are static (no Lua hooks). This needs empirical validation before committing to the parser approach.

**What to do**:
```bash
# Quick corpus sample via GitHub CLI (requires gh auth)
gh search code "conky.config" --language lua --limit 100 --json path,url > /tmp/conkyrc-corpus.json
```
Open 50 URLs from the result; tally each into one bucket:
- (a) Static-only: `conky.config = { ... }` + `conky.text = [[ ... ]]`, no `lua_load`
- (b) `lua_load` present, but no render-time hooks
- (c) `lua_draw_hook_pre` or `lua_draw_hook_post` present
- (d) `${lua ...}` inside `conky.text`

**Expected result**: If ≥80% fall into bucket (a), the Lua-subset parser covers the 80% case and v1 shim scope is validated. If (c)+(d) > 30%, prioritize v2 Lua embedding or narrow the "compatibility" claim.

**When done**: Record the tally in `docs/decisions/0002-config-compat.md` and update the ADR-0002 recommendation status from SUPPORTED-pending to SETTLED.
