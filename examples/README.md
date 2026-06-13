# Example configs — gallery

Every config here is a real `conkyrc`-grammar file Lahey can run directly:

```sh
swift run lahey examples/lahey.conf            # or any path below
./scripts/lahey-menu.sh                         # interactive picker for all of them
```

Screenshots live in [`screenshots/`](screenshots/), named after their config
(e.g. `lahey.conf` → `screenshots/lahey.png`). Captured on macOS; only the
default is shot so far — the rest are marked _(screenshot pending)_. To add one:
run the config, screenshot the widget, and save it as `screenshots/<config>.png`.

## Top-level examples

### `lahey.conf` — default desktop widget
Conky-native: pinned, click-through. CPU/MEM bars + history graphs + gauges,
memory totals, uptime, load average, and a clock.

![lahey.conf running](screenshots/lahey.png)

### `lahey-draggable.conf` — draggable titled window
A user-movable window with a native macOS title bar (remembers its position).

_(screenshot pending)_

### `lahey-extras.conf` — native macOS extensions
The macOS-native features in one widget: Wi-Fi (CoreWLAN), now-playing
(`mpd_*` → Music/Spotify/VLC), and embedded Lua (`${lua}`). Pairs with
`lahey-extras.lua`.

_(screenshot pending)_

## Window-decoration variants (`variants/`)

| Config | What it shows | Shot |
|---|---|---|
| `deco-borderless.conf` | Borderless, draggable by its body (no title bar) | _(pending)_ |
| `deco-titled.conf` | Standard title bar, persistent traffic lights | _(pending)_ |
| `deco-titled-hidden.conf` | Title bar, traffic lights hidden (bar still drags) | _(pending)_ |
| `deco-transparent-hover.conf` | Transparent title bar, traffic lights fade in on hover | _(pending)_ |

## Desktop / Spaces variants (`variants/`)

| Config | What it shows | Shot |
|---|---|---|
| `spaces-all.conf` | Visible on every desktop at once (the default) | _(pending)_ |
| `spaces-follow.conf` | One window that follows the active desktop | _(pending)_ |
| `spaces-pinned.conf` | Pinned to the desktop it launched on | _(pending)_ |
| `spaces-pinned-dock.conf` | Pinned, but as a regular Dock app (diagnostic) | _(pending)_ |
| `all-displays.conf` | Mirrored onto every connected display from one instance | _(pending)_ |

> See the `mac_spaces` caveat in the top-level [`README.md`](../README.md#configuration):
> `pinned` is reliable; `all`/`follow` depend on macOS honoring the window's
> Spaces flags. For multi-display, `mac_all_displays` always works.
