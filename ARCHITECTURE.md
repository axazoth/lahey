# Architecture (high level)

The load-bearing decisions are now resolved (see `docs/decisions/`): ADR-0001
chose a **fresh Swift/AppKit implementation** (benchmark passed), and ADR-0002
ships **both** a no-VM conkyrc-subset parser and embedded Lua. The structure
below reflects what is built.

## The shape we are porting (from Conky)

Conky's engine, distilled from `../conky/src`:

1. **Config** — a Lua document: `conky.config = { ... }` (settings) and
   `conky.text = [[ ... ]]` (a template). Parsed via embedded Lua.
   (`../conky/src/lua`, `../conky/data/conky.conf`)
2. **Text objects** — 300+ registered objects (`${cpu}`, `${mem}`, `${fs_used}`,
   `${battery}`, bars/graphs/gauges, conditionals `${if_*}`, etc.) constructed in
   `construct_text_object` via `OBJ` / `OBJ_ARG` / `OBJ_IF` macros
   (`../conky/src/core.cc`). The authoritative list lives in
   `../conky/doc/variables.yaml`.
3. **Update callbacks** — long-running stats refresh on a shared cadence via the
   `update_cb` / `callback_handle` pattern (`../conky/src/update-cb.hh`) so the UI
   stays responsive.
4. **Display backends** — `display_output_base` subclasses render the evaluated
   text (`../conky/src/output/`). Today these are X11 / Wayland / ncurses / HTTP.
   **This is the layer that forces XQuartz on macOS, and the layer we replace.**

## Native macOS mapping (the four subsystems)

### 1. App + Window  (`Sources/Lahey/App/`)
- `NSApplication` as an accessory/agent app (no Dock icon, no menu bar by default).
- A borderless, non-activating, desktop-level `NSWindow` pinned below normal
  windows (Conky's "override-redirect, on the desktop" behavior) — the macOS
  analog is a window at `.desktopWindow`/`.backstopMenu`-style level with
  `ignoresMouseEvents` and `canJoinAllSpaces` collection behavior.
- **Two placement modes** (per config):
  - **Fixed** — Conky-style `alignment` + `gap_x/gap_y` absolute coordinates.
  - **Draggable** — XRG-style user-movable window with persisted frame.
  (XRG reference: `../XRG/Controllers/XRGGraphWindow.m`.)

### 2. Config  (`Sources/Lahey/Config/`)
- Parse `conkyrc` into a typed `Config` model via `ConfigParser` (a no-VM
  recursive-descent parser for the `conky.config{}` + `conky.text[[]]` subset,
  preferring the `lahey.*` table names). Embedded Lua backs `${lua}`/`lua_load`.
- Resolved: see `docs/decisions/0002-config-compat.md` (both shipped).

### 3. Engine  (`Sources/Lahey/Engine/`)
- `ObjectRegistry` — the Swift analog of `construct_text_object`: maps an object
  name + args to a value provider. This is the extensibility seam.
- `UpdateLoop` — a single timer driving all data-source refreshes at the
  configured `update_interval`, mirroring Conky's shared-cadence design.
- `TextTemplate` — evaluates `conky.text`, substituting `${object args}` and
  emitting a render tree (text spans, bars, graphs, gauges, color/font changes).

### 4. Data Sources  (`Sources/Lahey/DataSources/`)
- A `DataSource` protocol; concrete native miners for CPU, memory, network,
  disk, battery, thermal/sensors, GPU, processes, uptime, etc.
- Implemented with `sysctl`, `host_statistics64`, IOKit (`IOKitLib`,
  `IOReport`/SMC for sensors), Mach, and Network.framework — **no shelling out**
  where a native API exists. XRG's `Data Miners/` are the reference playbook.

### 5. Render  (`Sources/Lahey/Render/`)
- `Renderer` draws the engine's render tree with Core Graphics + Core Text into
  the desktop window's layer: styled text runs, progress bars, ring gauges, and
  scrolling history graphs. XRG's `Graph Views/` are the reference for native
  graph drawing.

## Data flow

```
conkyrc ──parse──▶ Config ─┐
                           ├─▶ UpdateLoop (every update_interval):
ObjectRegistry ◀───────────┘     for each active DataSource: refresh()
        │                        TextTemplate.evaluate(conky.text) ▶ RenderTree
        ▼                        Renderer.draw(RenderTree) ▶ DesktopWindow
   value providers
```

## Non-negotiables

- **No XQuartz / X11 / Rosetta in the shipped artifact.** Native Cocoa only.
- **Lightweight.** Idle CPU and memory must stay close to Conky's. Performance is
  a gate on the Swift-vs-C++ decision, validated by benchmark, not assumed.
