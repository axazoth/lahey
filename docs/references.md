# References — the two source repos

Both live as **read-only siblings** of this repo. They are not vendored and must
not be edited. Cite them by path when making design decisions.

## `../conky` — upstream Conky (C++) — the thing we port *from*

| What | Path | Use |
|------|------|-----|
| Authoritative object list (429 objects) | `doc/variables.yaml` | the parity matrix source of truth |
| Config settings | `doc/config_settings.yaml` | every `conky.config` setting + default |
| Object registration | `src/core.cc` (`construct_text_object`) | object name → behavior, `OBJ`/`OBJ_ARG`/`OBJ_IF` macros |
| Engine entry / loop | `src/conky.cc`, `src/main.cc` | update cadence, lifecycle |
| Shared update mechanism | `src/update-cb.hh`, `src/update-cb.cc` | the one-timer-refreshes-all pattern we mirror in `UpdateLoop` |
| Display backends (what we replace) | `src/output/` | `display_output_base`; X11/Wayland/ncurses/HTTP — none usable natively |
| Per-OS data shims | `src/data/os/` | how Conky already special-cases macOS/BSD stats |
| Lua integration | `src/lua/` | config evaluation + `${lua}` scripting (relevant to ADR-0002) |
| Example configs | `data/conky.conf`, `data/conky_no_x11.conf` | the config format in practice |
| Build agent notes | `AGENTS.md` | upstream's own architecture overview |

Conky already *builds* on macOS — but its rendering path needs X11 (XQuartz).
`src/data/os/` is worth studying: the BSD/Darwin stat code there is a head start
for several native data sources.

## `../XRG` — XRG (Obj-C / AppKit) — the native-techniques reference

| What | Path | Use |
|------|------|-----|
| Data miners | `Data Miners/XRG{CPU,Memory,Net,Disk*,Battery,Temperature,GPU,Process}Miner.m` | reference implementations of native sysctl/IOKit/Mach stat collection |
| Native graph rendering | `Graph Views/XRG*View.m` | how to draw bars/graphs natively (CoreGraphics) |
| Desktop / draggable window | `Controllers/XRGGraphWindow.m` | native window behavior, dragging, persistence |
| Prefs | `Controllers/XRGPrefController.m` | settings surface (informs native config style) |

XRG shows the native-macOS half is very achievable; what it lacks (and what we
add) is Conky's extensible, config-driven object/text model.

## Mapping summary

```
Conky (../conky)             this project                 XRG (../XRG)
─────────────────            ────────────                 ────────────
config (Lua)         ──▶     Config/ + ConkyrcParser
construct_text_object──▶     Engine/ObjectRegistry
update_cb pattern    ──▶     Engine/UpdateLoop
conky.text grammar   ──▶     Engine/TextTemplate
src/data/os/ stats   ──▶     DataSources/*          ◀──    Data Miners/*
display_output_x11   ──▶     Render/Renderer        ◀──    Graph Views/*
X11 desktop window   ──▶     App/DesktopWindow      ◀──    Controllers/XRGGraphWindow
```
