# Parity matrix — Conky object → native macOS API (detail)

> **Provenance & status.** This is the canonical, authoritative
> conky-object → native-macOS-API mapping, produced by the `ralph/` planning
> loop and promoted here verbatim. It **supersedes** the grouped seed in
> `docs/port-map.md` (which remains as a high-level overview). Per-object
> rows below — feasibility, native API, XRG cross-reference, priority — are the
> source of truth for porting decisions.

Per-object detail, filled in group by group by the loop. The grouped seed +
legend live in `../../docs/port-map.md`; this is where each group is expanded
into rows. Source of truth: `../conky/doc/variables.yaml` (429 objects).

Row format:

| object | conky semantics (cite) | native macOS API | XRG ref | feasibility | priority | notes / decision |
|--------|------------------------|------------------|---------|-------------|----------|------------------|

Feasibility: 🟢 native API exists · 🟡 partial · 🔴 Linux-specific (stub/remap/drop) · ⚪ TBD.
Priority: P0 skeleton · P1 core · P2 rich · P3 long tail.

---

## Group: Layout & formatting

> Source entries: `../conky/doc/variables.yaml` (each row). Object registration:
> `../conky/src/core.cc` (line citations below). `#ifdef BUILD_GUI` guards on
> several rendering-only objects indicate these only work in a GUI build — which
> is the only build mode we ship.

### Alignment

| object | conky semantics (cite) | native macOS API | XRG ref | feasibility | priority | notes / decision |
|--------|------------------------|------------------|---------|-------------|----------|------------------|
| `alignr(N)` | Right-justify remainder of line; N = pixel margin from right edge (`variables.yaml: alignr`; `core.cc:1529–1531`, callback `new_alignr`) | `NSTextAlignment.right` on a paragraph run; or advance cursor to `(windowWidth − N − runWidth)` in a manual CoreText layout pass | none | 🟢 | P0 | TextTemplate engine must track cursor x; right-align is a layout-pass concept, not an attributed-string property unless the whole paragraph is right-aligned. A per-segment approach (calculate remaining width, insert padding) is simpler for v1. |
| `alignc(N)` | Center remainder of line; N = offset from center (`variables.yaml: alignc`; `core.cc:1532–1534`, callback `new_alignc`) | Same cursor model: advance cursor to `(windowWidth/2 − runWidth/2 + N)` | none | 🟢 | P0 | Same implementation note as `alignr`. |

### Color & style directives

| object | conky semantics (cite) | native macOS API | XRG ref | feasibility | priority | notes / decision |
|--------|------------------------|------------------|---------|-------------|----------|------------------|
| `color(color)` | Change foreground drawing color for subsequent text. Arg may be X11 color name or `#rrggbb`. (`variables.yaml: color`; `core.cc:753`) | `NSColor(hexString:)` / `NSColor(named:)` → set as `.foregroundColor` attribute on subsequent `NSAttributedString` runs | none | 🟢 | P0 | X11 named colors (`XParseColor` mentioned in `variables.yaml` preamble) — we need a lookup table or `NSColor(catalogName:colorName:)` fallback. CSS color names cover the common subset. |
| `colorN` (N=0–9) | Switch to preset palette color slot N defined in `conky.config.colorN` (`variables.yaml: colorN`; `core.cc:767–803`, one `END OBJ` per digit) | Same `.foregroundColor` attribute; palette array populated from config at parse time | none | 🟢 | P1 | Config parser must populate a `[NSColor?]` array of size 10 from `color0`…`color9` settings. |
| `font(font)` | Change font for subsequent text; empty arg resets to default. Xft font spec, e.g. `Mono:size=10` (`variables.yaml: font`; `core.cc:807`, `scan_font`) | `NSFont(name:size:)` or `CTFontCreateWithName`; set as `.font` attribute on NSAttributedString run | none | 🟢 | P1 | Xft/Fontconfig font spec format (`family:key=val`) must be parsed into NSFont. A minimal parser covering `name:size=N:bold/italic` handles the common case. Full Fontconfig grammar is complex — v1 can fall back to system font on parse failure and log a warning. |
| `fontN` (N=0–9) | Switch to preset font slot N defined in `conky.config.fontN` (`variables.yaml: fontN`; `core.cc:810–837`, one `END OBJ` per digit; uses `font_template[N]`) | Same `.font` attribute; font array populated from config | none | 🟢 | P1 | Parallel to `colorN`. Config parser populates `[NSFont?]` of size 10. |
| `outlinecolor(color)` | Change glyph outline color for subsequent text (`variables.yaml: outlinecolor`; `core.cc:1458–1463`, callback `new_outline`; `#ifdef BUILD_GUI`) | `NSAttributedString` attributes `.strokeColor` (NSColor) + `.strokeWidth` (negative = fill+stroke, positive = stroke only) | none | 🟢 | P2 | Stroke width should default to a small value (e.g. `−1.0` = fill+thin stroke). `BUILD_GUI`-only in Conky; no-op in non-GUI builds. Our port is always GUI, so always active. |
| `shadecolor(color)` | Draw a filled background rectangle in shade color behind subsequent text (`variables.yaml: shadecolor`; `core.cc:1451–1456`, callback `new_bg`; `#ifdef BUILD_GUI`) | `NSAttributedString` attribute `.backgroundColor` (NSColor) on subsequent runs | none | 🟢 | P2 | `new_bg` draws a rect behind text in X11; `.backgroundColor` on NSAttributedString is the direct AppKit equivalent. `BUILD_GUI`-only in Conky. |

### Positioning directives

| object | conky semantics (cite) | native macOS API | XRG ref | feasibility | priority | notes / decision |
|--------|------------------------|------------------|---------|-------------|----------|------------------|
| `goto(x)` | Set cursor x-position to absolute pixel value x on current line (`variables.yaml: goto`; `core.cc:1034–1036`, requires arg) | Manual cursor tracking in the TextTemplate layout engine; no AppKit attributed-string attribute maps to absolute x-advance. Use `NSAttributedString` with a fixed-width kern span or CoreText direct glyph placement. | none | 🟢 | P1 | Implementing `goto` correctly requires the renderer to know the current x cursor. A line-buffer model (collect runs per line, then place at render time) is cleaner than per-glyph placement. |
| `offset(pixels)` | Move text cursor N pixels to the right (relative) (`variables.yaml: offset`; `core.cc:1025–1027`) | NSAttributedString `.kern` attribute (positive = expand), or insert a zero-width space with a fixed `.baselineOffset` / kern. For large offsets, a custom attachment. | none | 🟢 | P1 | `.kern` is per-character tracking, not a block offset. For v1, a blank NSTextAttachment with fixed width is simpler and more faithful. |
| `voffset(pixels)` | Move text cursor N pixels vertically; negative values allow overlap (`variables.yaml: voffset`; `core.cc:1028–1033`) | `NSAttributedString` attribute `.baselineOffset` (positive = up, negative = down) | none | 🟢 | P1 | Overlap is inherent in how AppKit paints attributed strings — later runs paint over earlier ones if `.baselineOffset` pushes them back. |
| `tab(width, (start))` | Insert a tab stop of given pixel width, starting from pixel column `start` (`variables.yaml: tab`; `core.cc:1038`, `scan_tab`) | `NSParagraphStyle.tabStops` (`NSTextTab` with pixel locations) on the paragraph | none | 🟢 | P1 | `NSTextTab` uses `NSTextAlignment` + location in points. Since our layout unit is pixels (= points on non-Retina; ×2 on Retina), tab stops are straightforward. Multiple `$tab` objects in a line require multiple tab stop entries in the paragraph style. |

### Decorators

| object | conky semantics (cite) | native macOS API | XRG ref | feasibility | priority | notes / decision |
|--------|------------------------|------------------|---------|-------------|----------|------------------|
| `hr(height, (width))` | Draw a horizontal rule line; height = line thickness; width = optional pixel width (`variables.yaml: hr`; `core.cc:1019`, `scan_hr`) | `NSBezierPath.stroke()` with `lineWidth = height`; path from `(x, cursorY)` to `(x + width, cursorY)` | none | 🟢 | P1 | The renderer must know current y position to place the rule. In a line-by-line layout pass, `hr` consumes one line slot and draws a rect/path at that y. |
| `stippled_hr(space, height, (width))` | Dashed horizontal rule; `space` = dash-gap pixel count (`variables.yaml: stippled_hr`; `core.cc:1465–1469`, callback `new_stippled_hr`; `#ifdef BUILD_GUI`) | `NSBezierPath.setLineDash([dashLen, space], count: 2, phase: 0)` before `stroke()` | none | 🟢 | P2 | Direct AppKit equivalent. `BUILD_GUI`-only. |
| `blink(text)` | Toggle visibility of `text` (and any nested vars) on/off at ~0.5 Hz (`variables.yaml: blink`; `core.cc:1890–1893`, callback `print_blink`; wraps sub-object) | Sub-second `Timer` toggling alpha (0.0/1.0) on a `CALayer` or toggling `.foregroundColor` alpha in a periodic re-render | none | 🟡 | P3 | The main render loop fires at update_interval (default 3 s). Blink requires ~0.5 Hz visibility toggles independent of the data refresh. Options: (a) a separate `DispatchSourceTimer` that triggers a redraw of only the blink regions; (b) set a faster update_interval just for blink (wasteful); (c) `CABasicAnimation` on a per-layer basis. Option (a) is cleanest. Flag as P3 — not needed for a useful v1. |

### Text transform utilities (pure string operations)

| object | conky semantics (cite) | native macOS API | XRG ref | feasibility | priority | notes / decision |
|--------|------------------------|------------------|---------|-------------|----------|------------------|
| `lowercase(text)` | Convert all letters in `text` to lowercase (`variables.yaml: lowercase`; `core.cc:907–909`, callback `print_lowercase`) | Swift `String.lowercased()` | none | 🟢 | P1 | Pure text, no API dependency. |
| `uppercase(text)` | Convert all letters to uppercase (`variables.yaml: uppercase`; `core.cc:910–912`, callback `print_uppercase`) | Swift `String.uppercased()` | none | 🟢 | P1 | Pure text. |
| `startcase(text)` | Capitalize first letter of each word (`variables.yaml: startcase`; `core.cc:900–906`, callback `print_startcase`) | Swift `String.localizedCapitalized` (Foundation) | none | 🟢 | P1 | Pure text. Note: `localizedCapitalized` is locale-aware; Conky's version is likely locale-agnostic ASCII. For strict compat, use a custom word-splitter on ASCII boundary. |
| `rstrip(text)` | Strip all trailing whitespace from `text` (`variables.yaml: rstrip`; `core.cc:913`, callback not shown — straightforward) | Swift `String.trimmingCharacters(in: .whitespaces)` applied from the right only | none | 🟢 | P1 | Right-trim only, not both ends. Implement as `String(str.reversed().drop(while: \.isWhitespace).reversed())` or regex. |

### File-reading utilities

| object | conky semantics (cite) | native macOS API | XRG ref | feasibility | priority | notes / decision |
|--------|------------------------|------------------|---------|-------------|----------|------------------|
| `lines(textfile)` | Count and display number of lines in `textfile` (`variables.yaml: lines`) | `Foundation.String(contentsOf:)` + `.components(separatedBy: "\n").count` | none | 🟢 | P2 | File is re-read each update. For large files, read only far enough to count `\n` bytes; a naive full-read is fine for typical config/log files. |
| `words(textfile)` | Count and display number of words in `textfile` (`variables.yaml: words`) | Same read + `components(separatedBy: .whitespaces)` | none | 🟢 | P2 | Word counting is locale/Unicode sensitive. Swift's whitespace set (spaces, tabs, newlines) matches Conky's C `isspace()` behavior closely. |
| `head(logfile, lines, (nextcheck))` | Display first `lines` lines (max 30) of `logfile`; optionally refresh only every `nextcheck` update cycles (`variables.yaml: head`; `tailhead.cc:154–161`, `init_tailhead`, `print_head`). Supports regular files and FIFOs. | `try String(contentsOf: url).components(separatedBy: "\n").prefix(lines).joined(separator: "\n")` — with a `nextcheck` counter to skip re-reading on cached iterations | none | 🟢 | P1 | Caching model: store last output String + `current_use`/`max_uses` counter pair on the `HeadObject` instance; only re-read when `current_use >= max_uses`. FIFO support: use `FileHandle` with a non-blocking read (identical path for head — read and count newlines). |
| `tail(logfile, lines, (nextcheck))` | Display last `lines` lines (max 30) of `logfile`; same refresh cache as `head` (`variables.yaml: tail`; `tailhead.cc:162–165`, `print_tail`). | `try String(contentsOf: url).components(separatedBy: "\n").suffix(lines).joined(separator: "\n")` — with same `nextcheck` caching | none | 🟢 | P1 | Efficient path for large files: seek to `max(0, fileSize - bufferSize)` and backtrack to find N-th newline from end — identical to Conky's `fseek(fp, -p_max_size, SEEK_END)` approach (`tailhead.cc:163`). For small files, `suffix(lines)` on the full String is fine. FIFO: read all available bytes then back-scan. |
| `catp(file)` | Read `file` contents and pass them through the TextTemplate engine as if they were inline `conky.text` (`variables.yaml: catp`; `misc.cc:77–87`, `print_catp` calls `evaluate(buf, p, p_max_size)`). | `try String(contentsOf: url)` → `TextTemplate.evaluate(content, context: context)` — recursive template evaluation on file contents | none | 🟢 | P2 | Differs from `exec`/`execp` in source (file vs. subprocess) but identical in evaluation semantics. Requires the same depth guard as `eval`/`execp` (max 10 recursive levels, `TextTemplate.swift:maxDepth`). Re-reads the file each update cycle (no caching by default). Useful for including a fragment template file from the main config. |

### Layout composition

| object | conky semantics (cite) | native macOS API | XRG ref | feasibility | priority | notes / decision |
|--------|------------------------|------------------|---------|-------------|----------|------------------|
| `scroll(direction, length, (step), (interval), text)` | Scroll `text` sideways showing `length` chars at a time, step `step` chars per `interval` seconds (`variables.yaml: scroll`; `core.cc:1903–1909`, `parse_scroll_arg`, `print_scroll`) | Maintain a per-object offset counter (Int); on each tick increment by `step`; display `text[offset..<offset+length]`. Plain Swift string windowing. A `DispatchSourceTimer` at `interval` Hz updates the offset. | none | 🟢 | P2 | Pure text logic + timer. The scroll offset is per-object state. If `interval` < `update_interval`, a sub-interval timer fires just for scroll advancement. Direction `wait` = pause at end before wrapping. |
| `combine(var1, sep, var2)` | Render `var1` and `var2` as multi-line columns separated by `sep` (`variables.yaml: combine`; `core.cc:1910`, `parse_combine_arg`, `print_combine`) | Zip the lines of `var1` and `var2` outputs, joining with `sep`. Pure string logic — no AppKit API needed. | none | 🟢 | P2 | Column alignment: `combine` zips lines; if one var has fewer lines, pad with spaces. The tricky part is that `var1`/`var2` can themselves contain Conky variables (they are sub-parsed template objects — `core.cc:1910` uses `parse_combine_arg` which calls `extract_variable_text_internal`). The engine must recursively evaluate sub-objects. |
| `eval(string)` | Re-evaluate `string` as if it were part of `conky.text` (recursive template expansion) (`variables.yaml: eval`; `core.cc:858–860`, callback `print_evaluate`) | Recursive call into the TextTemplate engine's `evaluate(string:context:)` method | none | 🟢 | P1 | Straightforward if the engine exposes a `evaluate(string:)` entry point. Risk: infinite recursion if `eval` nests itself — add a depth guard (max 10 levels). |

### Template macros

| object | conky semantics (cite) | native macOS API | XRG ref | feasibility | priority | notes / decision |
|--------|------------------------|------------------|---------|-------------|----------|------------------|
| `templateN(args...)` (N=0–9) | Expand the `templateN` config string, substituting `\1`, `\2`... with positional args; `\\` → `\`, `\ ` → space, `\n` → newline (`variables.yaml: templateN`; `src/content/template.cc:36–41` config storage, `src/content/template.cc:49–166` `backslash_escape` substitution logic) | Pure text substitution: store 10 template strings from config; on `${templateN arg1 arg2}`, split args, then call `backslash_escape` equivalent in Swift (regex or manual scan for `\N` patterns) | none | 🟢 | P1 | Zero external dependency — pure text processing. The `[[...]]` delimiters in config are Lua long-string syntax (already handled by ADR-0002 Lua-subset parser). Template nesting works because `templateN` output is re-evaluated as template text (recursive engine call — same depth guard as `eval`). |

---

## Group: CPU & processes

> Source entries: `../conky/doc/variables.yaml`. Object registration: `../conky/src/core.cc`.
> Native implementation reference: `../conky/src/data/os/darwin.mm` (Conky's own macOS backend).
> XRG reference: `../XRG/Data Miners/XRGCPUMiner.m`.

### CPU usage (scalar + render widgets)

| object | conky semantics (cite) | native macOS API | XRG ref | feasibility | priority | notes / decision |
|--------|------------------------|------------------|---------|-------------|----------|------------------|
| `cpu (cpuN)` | CPU usage in % for a single core (`cpuX`, X≥1) or all cores combined (`cpu0`). SMP-aware. (`variables.yaml: cpu`; `core.cc` — registered as `OBJ_cpu`) | `host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, ...)` → per-core `cpu_ticks[CPU_STATE_USER/SYSTEM/NICE/IDLE]`; diff two samples; `(user+sys+nice)/total × 100`. Per-core or average. | `XRGCPUMiner.m:168–208` — identical Mach call; `calculateCPUUsageForCPUs:`; `immediateUser + immediateSystem + immediateNice` per core | 🟢 | P0 | Conky's darwin.mm uses the same call (`darwin.mm:218–256`, `get_cpu_sample`). A `CPUDataSource` samples at `update_interval`; index 0 = aggregate (mean across cores), indices 1…N = per-core. Must flush one sample at init to avoid a 100% spike (XRG does this at `init`, line 91). |
| `cpubar (cpuN)` | Horizontal bar proportional to CPU usage, optional height×width args. (`variables.yaml: cpubar`) | Same `CPUDataSource` reading; render a filled `CGRect` from `(x, y)` with width `= barWidth × usage/100` in `NSBezierPath` or CoreGraphics | `XRGCPUView.m` — bar rendering for CPU | 🟢 | P1 | Bar is a pure render operation over the scalar; no new data API. |
| `cpugauge (cpuN)` | Elliptical gauge showing CPU usage, height×width args. (`variables.yaml: cpugauge`) | `NSBezierPath(ovalIn: CGRect)` clipped to usage fraction — arc from 270° clockwise by `usage/100 × 360°` | none | 🟢 | P2 | Same data source as `cpu`. The gauge renderer is shared with memory/disk gauges — a parameterized `GaugeRenderer(value:rect:)` suffices. |
| `cpugraph (cpuN)` | Scrolling history graph of CPU usage; optional colors, log scale, temp-gradient, axis-invert, minimum-value flags. (`variables.yaml: cpugraph`) | Ring buffer of `Double` samples in `CPUDataSource`; render as CoreGraphics filled polyline (`CGContext.addLine(to:)`) with optional log transform and gradient fill | `XRGCPUMiner.m:96–128` — `userValues`/`systemValues` ring buffers (`XRGDataSet`); `XRGCPUView.m` — polyline rendering | 🟢 | P1 | `-l` (log scale), `-t` (temperature gradient), `-x`/`-y` (axis flip), `-m` (minimum) are render flags stored per-object at parse time; they don't affect data collection. Gradient fill: `CGGradient` between the two color args. |

### CPU frequency

| object | conky semantics (cite) | native macOS API | XRG ref | feasibility | priority | notes / decision |
|--------|------------------------|------------------|---------|-------------|----------|------------------|
| `freq (n)` | CPU #n frequency in MHz (static/factory; `n` counted from 1). (`variables.yaml: freq`; `darwin.mm:1050–1101`, `get_freq`) | On Intel: `sysctl(CTL_HW, HW_CPU_FREQ)` returns nominal Hz (darwin.mm:1088). On Apple Silicon: `HW_CPU_FREQ` is deprecated/returns 0; use `sysctlbyname("hw.cpufrequency_max")` for a compatible read, or `sysctlbyname("hw.perflevel0.maxfreq")` (P-core) / `"hw.perflevel1.maxfreq"` (E-core) for AS-specific values. | none | 🟡 | P2 | darwin.mm comment (line 1078): "We get the factory cpu frequency, not current cpu frequency." Same limitation applies to our port. Apple Silicon has heterogeneous P/E core clusters that run at dynamic frequencies not exposed via public sysctl. The `n` argument (per-core) cannot be honored on AS since frequencies are per-cluster; return cluster-max or document the limitation. |
| `freq_g (n)` | CPU #n frequency in GHz. (`variables.yaml: freq_g`) | Same as `freq`; divide by 1000 for GHz display | none | 🟡 | P2 | Identical data source and constraint as `freq`. |
| `freq2 (n)` | CPU #n frequency "from assembly" (uses Intel Power Gadget / `BUILD_IPGFREQ`). (`variables.yaml: freq2`; `darwin.mm:1060–1076`) | Intel Power Gadget (`GetIAFrequency`) — Intel-only library, **discontinued by Intel 2023**. No Apple Silicon equivalent. | none | 🔴 | P3 | Drop: the dependency is discontinued and Intel-only. If live current-frequency is wanted on Apple Silicon in a future iteration, IOKit's private IOPMCopyCPUPowerStatus or IOReport APIs could be explored, but those are private and not appropriate for v1. Stub to emit `N/A`. |

### Load average

| object | conky semantics (cite) | native macOS API | XRG ref | feasibility | priority | notes / decision |
|--------|------------------------|------------------|---------|-------------|----------|------------------|
| `loadavg (1|2|3)` | System load average: arg 1=1 min, 2=5 min, 3=15 min. No arg = all three separated by spaces. (`variables.yaml: loadavg`; `darwin.mm:172–205`, `helper_update_threads_processes`) | `host_statistics(mach_host_self(), HOST_LOAD_INFO, ...)` → `loadData.avenrun[0/1/2] / LOAD_SCALE`. Alternatively POSIX `getloadavg(double[], 3)`. | `XRGCPUMiner.m:234–241` — `host_statistics(host, HOST_LOAD_INFO, ...)` identical call; `currentLoadAverage = avenrun[0] / LOAD_SCALE` | 🟢 | P1 | XRG only tracks `avenrun[0]` (1-min); our port needs all three slots. Prefer `getloadavg()` (POSIX, simpler, no Mach boilerplate). |
| `loadgraph` | Scrolling graph of 1-min load average, same flag set as `cpugraph`. (`variables.yaml: loadgraph`) | Same `getloadavg()` ring buffer; same CoreGraphics polyline renderer as `cpugraph` | `XRGCPUMiner.m:141` — `graphUpdate:` calls `getLoadAverage` and stores | 🟢 | P2 | Reuses both the data-source pattern and the graph renderer. No new API surface. |

### Processes & threads

| object | conky semantics (cite) | native macOS API | XRG ref | feasibility | priority | notes / decision |
|--------|------------------------|------------------|---------|-------------|----------|------------------|
| `processes` | Total processes (sleeping + running). (`variables.yaml: processes`) | `processor_set_statistics(processorSet, PROCESSOR_SET_LOAD_INFO, ...)` → `loadInfo.task_count`. (`darwin.mm:190–199`, `helper_update_threads_processes`) | `XRGCPUMiner.m` — same Mach call implicit in init | 🟢 | P1 | Same Mach call also produces `thread_count` (see `threads`). One call feeds both objects. |
| `threads` | Total threads. (`variables.yaml: threads`) | Same `processor_set_statistics` call → `loadInfo.thread_count` | none | 🟢 | P1 | Co-located with `processes` in the same Mach call. |
| `running_processes` | Running (not sleeping) processes. "Requires Linux 2.6." (`variables.yaml: running_processes`) | No direct macOS API for running-only count. Approach: `sysctl(KERN_PROC, KERN_PROC_ALL)` → iterate `kinfo_proc[]`; count entries where `kp_proc.p_stat == SRUN` (value 3, defined in `<sys/proc.h>`). (`darwin.mm:291–319`, `helper_get_proc_list` — same proc list iteration) | none | 🟡 | P2 | Requires O(N-processes) iteration each update; on a typical macOS system with ~500 processes, cost is negligible vs. the update interval. `p_stat` values: SSLEEP=1, SWAIT=2, SRUN=3, SIDL=4, SZOMB=5, SSTOP=7. |
| `running_threads` | Running (runnable) threads. "Linux only." (`variables.yaml: running_threads`) | No public macOS API surfaces per-thread run-state across all processes without iterating all processes and calling `proc_pidinfo(pid, PROC_PIDTHREADINFO, ...)` for each thread — O(N-threads) per update. | none | 🔴 | P3 | Explicitly Linux-only in Conky. The per-thread state query on macOS requires a private/undocumented path or iterating thousands of threads. Stub: emit `N/A` or `0`. |

### Top-process tables

| object | conky semantics (cite) | native macOS API | XRG ref | feasibility | priority | notes / decision |
|--------|------------------------|------------------|---------|-------------|----------|------------------|
| `top type num` | Process table sorted by CPU usage (descending). `type` = name, pid, cpu, mem, mem_res, mem_vsize, time, uid, user, io_perc, io_read, io_write. Max 10 rows. (`variables.yaml: top`; `darwin.mm:1266–1295`, `get_top_info`) | `sysctl(KERN_PROC, KERN_PROC_ALL)` → `kinfo_proc[]` for PID/name/uid; `proc_pidinfo(pid, PROC_PIDTASKINFO, 0, &pti, sizeof(pti))` (`libproc.h`) → `pti_resident_size`, `pti_virtual_size`, `pti_total_user/system` (CPU ticks). CPU% computed by delta across update intervals. (`darwin.mm:1211–1264`) | none | 🟢 | P1 | Conky's darwin.mm already implements this fully (dispatch_async for parallelism, `darwin.mm:1238–1260`). Swift translation is direct: `ProcessInfo.processIdentifier` for self; `libproc` bridged via `proc_pidinfo`. The `top_cpu_separate` flag (`darwin.mm:113`) — if true, per-CPU% can exceed 100% on multi-core; default false. |
| `top_mem type num` | Same table, sorted by memory usage. (`variables.yaml: top_mem`) | Same `PROC_PIDTASKINFO` data: `pti_resident_size` (RSS, physical) and `pti_virtual_size` (vsize). Sort key = RSS. | none | 🟢 | P1 | Same `TopProcessDataSource`; different sort key. All four `top_*` objects share one data-collection pass per update interval. |
| `top_time type num` | Same table, sorted by total CPU time. (`variables.yaml: top_time`) | `pti_total_user + pti_total_system` (absolute Mach ticks since process start). Convert via `mach_ticks_to_centis_system()` (`darwin.mm:1170` area). | none | 🟢 | P2 | Cumulative CPU time, not interval CPU%. Same `PROC_PIDTASKINFO` call. |
| `top_io type num` | Same table, sorted by I/O bytes during the update interval. (`variables.yaml: top_io`) | `proc_pidinfo(pid, PROC_PIDTASKINFO, ...)` → `pti_diskio_bytesread + pti_diskio_byteswritten` (cumulative); delta across intervals gives per-interval I/O. | none | 🟢 | P2 | `pti_diskio_bytesread/byteswritten` are in `proc_taskinfo` on macOS 10.9+. I/O % (`io_perc`) would require knowing total system I/O — not directly available; approximate as fraction of observed max or omit `io_perc`. |

---

## Summary for CPU & processes group

- **Objects in group**: 18 (`cpu`, `cpubar`, `cpugauge`, `cpugovernor`[dropped], `cpugraph`, `freq`, `freq2`[dropped], `freq_g`, `loadavg`, `loadgraph`, `processes`, `running_processes`, `running_threads`[stub], `threads`, `top`, `top_io`, `top_mem`, `top_time`)
- **Feasibility breakdown**: 12× 🟢, 3× 🟡 (`freq`, `freq_g`, `running_processes`), 3× 🔴 (`cpugovernor`, `freq2`, `running_threads`)
- **Priority breakdown**: 1× P0 (`cpu`), 6× P1, 6× P2, 3× P3 (all 🔴 objects)
- **macOS API surface**: Mach `host_processor_info(PROCESSOR_CPU_LOAD_INFO)` (per-core ticks), `host_statistics(HOST_LOAD_INFO)` (load avg), `processor_set_statistics(PROCESSOR_SET_LOAD_INFO)` (task/thread counts), POSIX `getloadavg()`, `sysctl(KERN_PROC_ALL)` + `kinfo_proc` (process list / running_processes), `libproc.h` `proc_pidinfo(PROC_PIDTASKINFO)` (top: cpu%, mem, io, time), `sysctl(CTL_HW, HW_CPU_FREQ)` / `sysctlbyname("hw.cpufrequency_max")` (freq).
- **XRG cross-check**: `XRGCPUMiner.m:168–208` confirms `PROCESSOR_CPU_LOAD_INFO` call and per-core tick delta math; `XRGCPUMiner.m:234–241` confirms `HOST_LOAD_INFO` for load average.
- **Key implementation note**: All four `top_*` variants share one `TopProcessDataSource` that runs `sysctl(KERN_PROC_ALL)` + `proc_pidinfo` once per update. The result set is a sorted slice — different sort keys produce different orderings of the same snapshot. Apple Silicon heterogeneous cores (`hw.perflevel0/1.*`) require runtime detection for the `freq`/`freq_g` code path.

---

## Group: Memory & swap

> Source entries: `../conky/doc/variables.yaml`. Object registration: `../conky/src/core.cc`.
> macOS implementation reference: `../conky/src/data/os/darwin.mm` (`update_meminfo`, `swapmode`).
> XRG reference: `../XRG/Data Miners/XRGMemoryMiner.m`.
>
> **Platform guard summary from core.cc**: `mem`, `memmax`, `memperc`, `memfree`, `memeasyfree`,
> `memwithbuffers`, `legacymem`, `buffers`, `cached`, `membar`, `memwithbuffersbar` are
> registered unconditionally. `memgauge`, `memgraph`, `memwithbuffersgraph` are
> `#ifdef BUILD_GUI` (always active in our port). `memdirty`, `memavail`, `shmem`,
> `free_bufcache`, `free_cached` are `#ifdef __linux__`. `memactive`, `meminactive`,
> `memwired`, `memlaundry` are `#ifdef __FreeBSD__`.

### Core memory scalars

| object | conky semantics (cite) | native macOS API | XRG ref | feasibility | priority | notes / decision |
|--------|------------------------|------------------|---------|-------------|----------|------------------|
| `mem` | Amount of memory in use (`variables.yaml: mem`; `core.cc:1193`, callback `print_mem`; `darwin.mm:616`: `used = memmax - free_count×pageSize`) | `host_statistics64(mach_host_self(), HOST_VM_INFO64, &stats, &count)` → `vm_stat.free_count`; `used = total − free_count × vm_page_size`. Apply `pages_stolen` correction (`darwin.mm:431–534`) for accuracy. | `XRGMemoryMiner.m:87` — uses older `HOST_VM_INFO` (32-bit); our port should use `HOST_VM_INFO64` (64-bit) as darwin.mm does. | 🟢 | P0 | Use `host_statistics64` not `host_statistics`. A single Mach call feeds `mem`, `memfree`, `memeasyfree`, `memperc`, `membar`, `memgraph`, `memactive`, `meminactive`, `memwired`, `cached` (approx). |
| `memmax` | Total amount of physical memory (`variables.yaml: memmax`; `core.cc:1208`; `darwin.mm:552–562`: `sysctl(CTL_HW, HW_MEMSIZE)`) | `sysctl({CTL_HW, HW_MEMSIZE})` → `int64_t` total bytes | none | 🟢 | P0 | Static value — read once at startup and cache. Never changes until reboot. |
| `memperc` | Percentage of memory in use (`variables.yaml: memperc`; `core.cc:1211`, callback `mem_percentage`) | `(mem / memmax) × 100` — computed from the two values above | none | 🟢 | P0 | Pure arithmetic over `mem` and `memmax`. |
| `memfree` | Amount of free memory (`variables.yaml: memfree`; `core.cc:1205`; `darwin.mm:620`: `memfree = memmax − mem`) | `vm_stat.free_count × vm_page_size` | none | 🟢 | P1 | On macOS, "free" = truly idle pages only. Darwin.mm computes this as `memmax − mem` which is equivalent. Speculative pages (`speculative_count`) are reported as free by Activity Monitor; including them is optional. |
| `memeasyfree` | Free memory including easily reclaimed buffers/cache (`variables.yaml: memeasyfree`; `core.cc:1202`; `darwin.mm:620`: `memeasyfree = memfree` — same value on macOS) | Same as `memfree` per darwin.mm. Richer alternative: `(free_count + purgeable_count) × vm_page_size` where `purgeable_count` comes from `HOST_VM_INFO64`. | none | 🟢 | P1 | darwin.mm collapses `memeasyfree = memfree` because macOS doesn't split buffer/cache from application memory like Linux does. We match darwin.mm; the purgeable-pages enhancement is a future P2 option. |
| `memwithbuffers` | Memory in use including buffers/caches (`variables.yaml: memwithbuffers`; `core.cc:1199`; `darwin.mm:619`: `memwithbuffers = mem`) | Same as `mem` on macOS. darwin.mm explicitly assigns `info.memwithbuffers = info.mem` because macOS does not expose a Linux-style buffer/page-cache split. | none | 🟢 | P1 | Emit same value as `mem`. Note in documentation that on macOS this metric is unified. |
| `legacymem` | Memory used the same way the `free` program calculates (`variables.yaml: legacymem`; `core.cc:1196`, callback `print_legacymem`) | On Linux: `used − buffers − cached`. On macOS: functionally identical to `mem` since darwin.mm doesn't populate `info.legacymem` separately. | none | 🟡 | P2 | Emit same value as `mem`. The Linux `free` semantics don't translate to macOS; document the limitation. |
| `buffers` | Amount of memory buffered (`variables.yaml: buffers`; `core.cc:696`, registered unconditionally — NOT Linux-guarded) | No macOS public equivalent. darwin.mm never sets `info.buffers` (stays 0). Approximation: `vm_stat.wire_count × page_size` captures kernel + driver buffers but conflates them with all wired code. | none | 🟡 | P3 | Emit 0 to match darwin.mm's current behavior. Document as unimplemented on macOS. An approximation via `wire_count` is possible but semantically imprecise; defer to v2. |
| `cached` | Amount of memory cached (`variables.yaml: cached`; `core.cc:699`, registered unconditionally) | No macOS public equivalent. darwin.mm never sets `info.cached` (stays 0). Approximation: `vm_stat.external_page_count × page_size` from `HOST_VM_INFO64` gives file-backed (disk-cached) pages. | none | 🟡 | P3 | Emit 0 to match darwin.mm. The `external_page_count` field of `vm_statistics64_data_t` is the closest native proxy for page-cache pages. Note for v2: use `HOST_VM_INFO64` which has `external_page_count`; the 32-bit `HOST_VM_INFO` struct (`XRGMemoryMiner.m`) does not expose it. |

### Memory render widgets

| object | conky semantics (cite) | native macOS API | XRG ref | feasibility | priority | notes / decision |
|--------|------------------------|------------------|---------|-------------|----------|------------------|
| `membar` | Horizontal bar proportional to memory usage; optional height×width args (`variables.yaml: membar`; `core.cc:1247`, callback `mem_barval`) | `MemoryDataSource.usedFraction`; `CGRect` fill same as `cpubar` | none | 🟢 | P1 | Same parameterized bar renderer shared with `cpubar`. |
| `memgauge` | Elliptical gauge showing memory usage (`variables.yaml: memgauge`; `core.cc:1244`, `#ifdef BUILD_GUI`, callback `mem_barval`) | Arc gauge same as `cpugauge` | none | 🟢 | P2 | Same shared `GaugeRenderer(value:rect:)` as `cpugauge`. |
| `memgraph` | Scrolling history graph of memory usage; same flag set as `cpugraph` (-l/-t/-x/-y/-m) (`variables.yaml: memgraph`; `core.cc:1252`, `#ifdef BUILD_GUI`, callback `mem_barval`) | Ring buffer of `usedFraction` samples; CoreGraphics polyline with same render flags as `cpugraph` | none | 🟢 | P1 | Same shared graph renderer; same ring-buffer data pattern. |
| `memwithbuffersbar` | Bar showing memory usage including buffers/caches (`variables.yaml: memwithbuffersbar`; `core.cc:1249`, callback `mem_with_buffers_barval`) | Same as `membar` on macOS (`memwithbuffers = mem`) | none | 🟢 | P1 | On macOS, renders identically to `membar`. |
| `memwithbuffersgraph` | Scrolling graph of memory including buffers/caches (`variables.yaml: memwithbuffersgraph`; `core.cc:1254`, `#ifdef BUILD_GUI`) | Same as `memgraph` on macOS | none | 🟢 | P1 | On macOS, renders identically to `memgraph`. |

### Swap

| object | conky semantics (cite) | native macOS API | XRG ref | feasibility | priority | notes / decision |
|--------|------------------------|------------------|---------|-------------|----------|------------------|
| `swap` | Amount of swap in use (`variables.yaml: swap`; `core.cc:1470`; `darwin.mm:622–625`: `swapmode()` via `sysctl({CTL_VM, 5})`) | `sysctl({CTL_VM, VM_SWAPUSAGE})` → `struct xsw_usage`; `used = xsu_total − xsu_avail` (or `xsu_used` directly) | `XRGMemoryMiner.m:116–121` — identical `sysctl` call using `VM_SWAPUSAGE` | 🟢 | P1 | darwin.mm uses `swapMIB[] = {CTL_VM, 5}` where 5 = `VM_SWAPUSAGE`. XRG uses the named constant `VM_SWAPUSAGE`. Prefer the named constant in Swift. macOS swap is compressed/file-based (swapfiles in `/private/var/vm/`); the total grows dynamically. |
| `swapmax` | Total swap capacity (`variables.yaml: swapmax`; `core.cc:1476`; `darwin.mm:623`: `swapUsage.xsu_total / 1024`) | `xsw_usage.xsu_total` | `XRGMemoryMiner.m:121` | 🟢 | P1 | On macOS, swapmax grows as more swapfiles are created (dynamic pager). |
| `swapfree` | Amount of free swap (`variables.yaml: swapfree`; `core.cc:1473`; `darwin.mm:625`: `swapUsage.xsu_avail / 1024`) | `xsw_usage.xsu_avail` | none | 🟢 | P1 | |
| `swapperc` | Percentage of swap in use (`variables.yaml: swapperc`; `core.cc:1479`, callback `swap_percentage`) | `(swap / swapmax) × 100` | none | 🟢 | P1 | |
| `swapbar` | Bar showing swap usage (`variables.yaml: swapbar`; `core.cc:1481`) | Same bar renderer, `swap/swapmax` fraction | none | 🟢 | P2 | Same shared bar renderer. |

### FreeBSD-only objects — remappable to macOS

These are guarded `#ifdef __FreeBSD__` in `core.cc:1229–1242`, but the underlying Mach VM statistics are available on macOS via `HOST_VM_INFO64`. We expose them in our port.

| object | conky semantics (cite) | native macOS API | XRG ref | feasibility | priority | notes / decision |
|--------|------------------------|------------------|---------|-------------|----------|------------------|
| `memactive` | Amount of active (recently accessed) memory (`variables.yaml: memactive`; `core.cc:1230`, `#ifdef __FreeBSD__`) | `vm_statistics64_data_t.active_count × vm_page_size` from `HOST_VM_INFO64` | `XRGMemoryMiner.m:132` — `lastStats.active_count × pageSize` | 🟢 | P2 | Same Mach call as `mem`; no additional overhead. Active pages = recently accessed, in-RAM pages. |
| `meminactive` | Amount of inactive (reclaimable) memory (`variables.yaml: meminactive`; `core.cc:1233`, `#ifdef __FreeBSD__`) | `vm_statistics64_data_t.inactive_count × vm_page_size` | `XRGMemoryMiner.m:136` | 🟢 | P2 | Inactive pages = not recently accessed, reclaimable under pressure. Useful for showing effective memory pressure. |
| `memwired` | Amount of wired (non-pageable) memory (`variables.yaml: memwired`; `core.cc:1236`, `#ifdef __FreeBSD__`) | `(vm_stat.wire_count + tsamp->pages_stolen) × vm_page_size` — the `pages_stolen` correction from `darwin.mm:431–534` must be applied | `XRGMemoryMiner.m:140` — `lastStats.wire_count × pageSize` (without pages_stolen correction) | 🟢 | P2 | XRG omits the `pages_stolen` correction; darwin.mm applies it. Our port should apply the correction (from the `update_pages_stolen` logic: `sysctlnametomib("machdep.memmap.Reserved/Unusable/Other")`) for accuracy. |

### Linux-only / unmappable objects — drop or stub

| object | conky semantics (cite) | native macOS API | XRG ref | feasibility | priority | notes / decision |
|--------|------------------------|------------------|---------|-------------|----------|------------------|
| `memdirty` | Amount of "dirty" memory (`variables.yaml: memdirty`; `core.cc:1213`, `#ifdef __linux__`) | No macOS public API for dirty-page count. Linux reads `/proc/meminfo MemDirty`. | none | 🔴 | P3 | Drop. Stub: emit 0 or `N/A`. |
| `memavail` | Available memory from /proc/meminfo (`variables.yaml: memavail`; `core.cc:1216`, `#ifdef __linux__`; "Linux 3.14+ only") | Linux /proc/meminfo `MemAvailable` algorithm not reproducible. Approximation: `(free_count + inactive_count + purgeable_count) × page_size`. macOS Memory Pressure API (`memory_pressure` command / `vm_pressure_monitor`) is directional, not a byte count. | none | 🟡 | P3 | Emit an approximation rather than N/A, because "available" memory is a useful concept. Document the divergence from Linux semantics. |
| `shmem` | Shared memory size (`variables.yaml: shmem`; `core.cc:1219`, `#ifdef __linux__`) | `vm_statistics64_data_t` had a `shared_count` field but it was removed in modern macOS. No simple public API. | none | 🔴 | P3 | Drop. |
| `free_bufcache` | Free + buffer + cache memory (`variables.yaml: free_bufcache`; `core.cc:1222`, `#ifdef __linux__`) | Linux /proc/meminfo specific. | none | 🔴 | P3 | Drop. |
| `free_cached` | Free + cached memory (`variables.yaml: free_cached`; `core.cc:1225`, `#ifdef __linux__`) | Linux /proc/meminfo specific. | none | 🔴 | P3 | Drop. |
| `memlaundry` | Memory in the laundry queue (`variables.yaml: memlaundry`; `core.cc:1239`, `#ifdef __FreeBSD__`) | FreeBSD-specific concept (pages being cleaned before reuse). macOS uses a memory compressor (`vm_stat.compressor_page_count`) instead, but the semantics differ. | none | 🔴 | P3 | Drop. `compressor_page_count` is the nearest macOS analog but is not equivalent; exposing it as `memlaundry` would be misleading. |

---

## Summary for memory & swap group

- **Objects in group**: 28 (`mem`, `memmax`, `memperc`, `memfree`, `memeasyfree`, `memwithbuffers`, `legacymem`, `buffers`, `cached`, `membar`, `memgauge`, `memgraph`, `memwithbuffersbar`, `memwithbuffersgraph`, `swap`, `swapmax`, `swapfree`, `swapperc`, `swapbar`, `memactive`, `meminactive`, `memwired`, `memdirty`[drop], `memavail`[approx], `shmem`[drop], `free_bufcache`[drop], `free_cached`[drop], `memlaundry`[drop])
- **Feasibility breakdown**: 19× 🟢, 4× 🟡 (`legacymem`, `buffers`, `cached`, `memavail`), 5× 🔴 (`memdirty`, `shmem`, `free_bufcache`, `free_cached`, `memlaundry`)
- **Priority breakdown**: 3× P0 (`mem`, `memmax`, `memperc`), 9× P1 (core scalars + swap + widgets), 5× P2 (gauges, FreeBSD-remapped), 6× P3 (all 🔴 objects + low-value 🟡)
- **macOS API surface**: Mach `host_statistics64(HOST_VM_INFO64)` → `vm_statistics64_data_t` (free/active/inactive/wire/purgeable/external page counts); `sysctl(CTL_HW, HW_MEMSIZE)` (total physical memory, static); `sysctl({CTL_VM, VM_SWAPUSAGE})` → `struct xsw_usage` (swap total/used/avail). Three calls per update interval for the entire memory group.
- **XRG cross-check**: `XRGMemoryMiner.m:87` uses the older `HOST_VM_INFO` (32-bit struct); our port follows `darwin.mm:528` and uses `HOST_VM_INFO64` (64-bit). `XRGMemoryMiner.m:116–121` confirms `{CTL_VM, VM_SWAPUSAGE}` sysctl for swap.
- **Key implementation notes**:
  1. **`pages_stolen` correction** (`darwin.mm:431–534`): `host_statistics64` occasionally under-reports wired pages due to a known macOS bug (rdar://6410098). Apply the `update_pages_stolen()` correction (reading `machdep.memmap.Reserved/Unusable/Other` sysctls) to get accurate `wire_count`. XRG omits this; darwin.mm applies it.
  2. **`memwithbuffers = mem`** on macOS (darwin.mm:619): macOS does not distinguish application memory from page-cache the way Linux does; all objects derived from `memwithbuffers` are identical to their `mem` counterparts.
  3. **`MemoryDataSource`** feeds the entire group from 3 sysctl/Mach calls: `host_statistics64`, `sysctl(HW_MEMSIZE)`, `sysctl(VM_SWAPUSAGE)`. No additional data sources needed.
  4. **FreeBSD-only remap**: `memactive`, `meminactive`, `memwired` are guarded `#ifdef __FreeBSD__` in Conky but are fully available on macOS via `HOST_VM_INFO64`. Our port can expose them without the guard — they are useful and free.

---

## Group: Network

> Source entries: `../conky/doc/variables.yaml`. Object registration: `../conky/src/core.cc`.
> macOS implementation reference: `../conky/src/data/os/darwin.mm` (`update_net_stats`, `update_wlan_stats`).
> XRG reference: `../XRG/Data Miners/XRGNetMiner.m`.
>
> **Platform note**: Many wireless objects are marked "Linux only" in `variables.yaml` but are
> implemented on Darwin in `darwin.mm` via `BUILD_WLAN` / CoreWLAN. Link quality objects
> (`wireless_link_qual*`) are the exception — darwin.mm explicitly zeros them (`darwin.mm:693–694`)
> because CoreWLAN exposes no link-quality metric.

### Address objects

| object | conky semantics (cite) | native macOS API | XRG ref | feasibility | priority | notes / decision |
|--------|------------------------|------------------|---------|-------------|----------|------------------|
| `addr (iface)` | IPv4 address of named interface, or "No Address" if unassigned. (`variables.yaml: addr`; `core.cc:1078`, callback `print_addr`) | `getifaddrs()` → walk `ifa_next`; for `AF_LINK` entry matching interface name, scan sibling entries for `AF_INET` and copy `ifa_addr`. (`darwin.mm:705–734`) | none | 🟢 | P1 | One `getifaddrs()` call per update populates all per-interface data (address + byte counters). `NetworkDataSource` uses a `[String: InterfaceStats]` dict keyed by interface name. |
| `addrs (iface)` | All IPv4 addresses for interface (multi-address case); falls back to single-address behavior. "Linux only." (`variables.yaml: addrs`; `core.cc:1082`, callback `print_addrs`) | `getifaddrs()` — on macOS, only the first `AF_INET` entry per interface is returned. True multi-IP-per-interface is rare on macOS but the API supports it; iterate all `AF_INET` entries with matching `ifa_name`. | none | 🟡 | P2 | darwin.mm only captures the first `AF_INET` address (`darwin.mm:733–734`). Our port can expose all AF_INET addresses for an interface name by continuing to iterate past the first match — more faithful than darwin.mm's behavior. |
| `v6addrs (-n) (-s) (iface)` | All IPv6 addresses for interface; `-n` appends netmask, `-s` appends scope letter (G/H/L/S/C or /). "Linux only." (`variables.yaml: v6addrs`; `core.cc:1085`, callback `print_v6addrs`) | `getifaddrs()` → `AF_INET6` entries for named interface. Scope via `ifa_flags` (IFF_LOOPBACK = H, link-local = L, etc.) or `sin6_scope_id` on `sockaddr_in6`. Netmask from `ifa_netmask` cast to `sockaddr_in6`. | none | 🟡 | P2 | Scope codes differ slightly from Linux's WEXT-based values. A mapping of macOS `IN6_IS_ADDR_*` predicates to the G/H/L/S/C/`/` letters is needed. Feasible but requires careful testing. |

### Speed & totals

| object | conky semantics (cite) | native macOS API | XRG ref | feasibility | priority | notes / decision |
|--------|------------------------|------------------|---------|-------------|----------|------------------|
| `downspeed (net)` | Download speed in auto-scaled IEC units (KiB/s, MiB/s…) (`variables.yaml: downspeed`; `core.cc:843`, callback `print_downspeed`) | `getifaddrs()` → `AF_LINK` → `((struct if_data *)ifa->ifa_data)->ifi_ibytes`; delta over `current_update_time − last_update_time`. (`darwin.mm:741–762`, `recv_speed = (recv − last_recv) / delta`) | `XRGNetMiner.m:114–115` — `recvBytes = i_net.bytes_delta / interval`; same `ifi_ibytes` counter via `sysctl(NET_RT_IFLIST)` | 🟢 | P1 | Both darwin.mm and XRG handle 32-bit `ifi_ibytes` rollover (darwin.mm:754–759: `recv += (0xFFFFFFFF − last_read_recv) + r`). Our Swift `NetworkDataSource` must apply the same correction. |
| `downspeedf (net)` | Download speed in KiB/s with one decimal place. (`variables.yaml: downspeedf`; `core.cc:846`, callback `print_downspeedf`) | Same `NetworkDataSource.recvSpeed` as `downspeed`; format as `"%.1f KiB"` | none | 🟢 | P1 | Pure formatting variant of `downspeed`. |
| `downspeedgraph (netdev)` | Scrolling graph of download speed; same flags as `cpugraph` (-l/-t/-x/-y/-m/-h/-w/-colors). (`variables.yaml: downspeedgraph`; `core.cc:850`, callback `downspeedgraphval`) | Ring buffer of `recvSpeed` samples; CoreGraphics polyline/gradient fill. Same graph renderer as `cpugraph`/`memgraph`. | `XRGNetMiner.m:118` — `rxValues` ring buffer (`XRGDataSet`) | 🟢 | P1 | Shared `GraphRenderer(data:flags:rect:)` component — no new data collection API. Graph shows per-interface or aggregate (all interfaces) depending on the `netdev` arg. |
| `upspeed (net)` | Upload speed in auto-scaled IEC units. (`variables.yaml: upspeed`; `core.cc:1535`, callback `print_upspeed`) | `ifi_obytes` delta / interval. (`darwin.mm:763–767`, `trans_speed`) | `XRGNetMiner.m:114` — `sendBytes = o_net.bytes_delta / interval` | 🟢 | P1 | Same `NetworkDataSource`, `transSpeed` field. Same rollover correction on `ifi_obytes`. |
| `upspeedf (net)` | Upload speed in KiB/s with one decimal. (`variables.yaml: upspeedf`; `core.cc:1538`) | Same `transSpeed`; formatted as KiB/s. | none | 🟢 | P1 | Formatting variant. |
| `upspeedgraph (netdev)` | Scrolling graph of upload speed; same flags as `downspeedgraph`. (`variables.yaml: upspeedgraph`; `core.cc:1542`) | Ring buffer of `transSpeed`; same shared `GraphRenderer`. | `XRGNetMiner.m:119` — `txValues` ring buffer | 🟢 | P1 | |
| `totaldown (net)` | Cumulative bytes downloaded since Conky started (not since boot). (`variables.yaml: totaldown`; `core.cc:1513`, callback `print_totaldown`) | Accumulate `ifi_ibytes` deltas from first sample onward in `NetworkDataSource`. Rollover-handled via the same correction as `downspeed`. (`darwin.mm:746–762`, `ns->recv += delta`) | `XRGNetMiner.m:99–106` — `totalBytesSinceLoad` accumulation | 🟢 | P2 | Not a boot-time total (that would require subtracting the value at Conky launch from the monotonically increasing `ifi_ibytes`). Conky resets to 0 at startup; XRG tracks `totalBytesSinceLoad` exactly this way. |
| `totalup (net)` | Cumulative bytes uploaded since Conky started. (`variables.yaml: totalup`; `core.cc:1516`, callback `print_totalup`) | Same accumulation of `ifi_obytes` deltas. | `XRGNetMiner.m:99–106` | 🟢 | P2 | |

### Wireless

| object | conky semantics (cite) | native macOS API | XRG ref | feasibility | priority | notes / decision |
|--------|------------------------|------------------|---------|-------------|----------|------------------|
| `wireless_essid (net)` | SSID of associated access point, or "off/any" if not associated. "Linux only" in docs, but Darwin-implemented. (`variables.yaml: wireless_essid`; `core.cc:514–517`, callback `print_wireless_essid`) | `CoreWLAN`: `[CWWiFiClient sharedWiFiClient]` → `interfaceWithName:` → `[interface ssid]`. (`darwin.mm:641`, `update_wlan_stats`) | none | 🟢 | P2 | Requires `CoreWLAN.framework` linked at build time and the `com.apple.developer.networking.wifi-info` entitlement (needed on macOS 12+ for SSID access). |
| `wireless_ap (net)` | MAC address of associated access point. "Linux only" in docs, but Darwin-implemented. (`variables.yaml: wireless_ap`; `core.cc:530–532`, callback `print_wireless_ap`) | `CWInterface.bssid` (returns the AP's BSSID — the MAC of the access point radio). **Do not use `hardwareAddress`** — that returns the adapter's own NIC MAC. | none | 🟢 | P2 | **Bug in darwin.mm:648**: `[interface hardwareAddress]` returns the interface's own adapter MAC (same as `ifconfig en0 ether`), not the AP's BSSID. Conky semantics for `wireless_ap` are "MAC address of associated access point" — the correct Swift property is `interface.bssid`. `CWInterface.bssid` is available on macOS 10.7+ (CoreWLAN framework); returns `nil` when not associated — emit empty string in that case. Requires the `com.apple.security.network.client` entitlement and the CoreWLAN wifi-info entitlement for location-tied BSSID on macOS 10.15+. |
| `wireless_bitrate (net)` | Wireless link transmit rate (e.g. "54.0 Mb/s"). "Linux only" in docs, but Darwin-implemented. (`variables.yaml: wireless_bitrate`; `core.cc:527–529`, callback `print_wireless_bitrate`) | `[interface transmitRate]` → `double` Mbps. (`darwin.mm:649`) Format as `"%.1f Mb/s"`. | none | 🟢 | P2 | `transmitRate` reflects the most recently negotiated physical-layer rate. |
| `wireless_channel (net)` | WLAN channel number. (`variables.yaml: wireless_channel`; `core.cc:518–520`, callback `print_wireless_channel`) | `[interface wlanChannel].channelNumber` → `NSUInteger`. (`darwin.mm:697`) | none | 🟢 | P2 | Channel 0 = not associated. No platform restriction in `variables.yaml`. |
| `wireless_freq (net)` | Frequency on which device is listening (e.g. "2.412 GHz"). (`variables.yaml: wireless_freq`; `core.cc:521–523`, callback `print_wireless_frequency`) | `[interface wlanChannel].channelBand` → `kCWChannelBand2GHz` / `kCWChannelBand5GHz`. (`darwin.mm:655–667`) darwin.mm returns coarse "2 GHz"/"5 GHz" strings. `CWChannel` does not expose an exact frequency property in the public API. | none | 🟡 | P2 | darwin.mm is coarse (band only, not exact MHz). For exact frequency, would need private `CWChannel` properties or IOKit80211. ⚠️ REQUIRES OPERATOR ACTION: check whether `CWChannel.centerFrequency` (or equivalent) is exposed in macOS 13+/14+ SDK. Until verified, report band string matching darwin.mm behavior. |
| `wireless_mode (net)` | Wireless operating mode: "Managed", "Ad-Hoc", or "Master". "Linux only" in docs, but Darwin-implemented. (`variables.yaml: wireless_mode`; `core.cc:524–526`, callback `print_wireless_mode`) | `[interface interfaceMode]` → `kCWInterfaceModeStation`→"Managed", `kCWInterfaceModeIBSS`→"Ad-Hoc", `kCWInterfaceModeHostAP`→"Master". (`darwin.mm:669–682`) | none | 🟢 | P2 | |
| `wireless_link_qual (net)` | Wireless link quality (raw integer). "Linux only." (`variables.yaml: wireless_link_qual`; `core.cc:533–535`) | No CoreWLAN equivalent. darwin.mm explicitly sets `ns->link_qual = 0` (`darwin.mm:693`). `RSSI` (`[interface rssiValue]`) is the nearest proxy but has different semantics (dBm, negative). | none | 🔴 | P3 | Drop (stub to 0). CoreWLAN exposes `rssiValue` (dBm) and `noiseMeasurement`, but these are not the same as Linux's arbitrary 0–70 link quality scale. If a useful proxy is desired in a future version, `rssiValue` could be mapped to a 0–100 scale with a linear approximation. |
| `wireless_link_qual_max (net)` | Maximum link quality value for the device. "Linux only." (`variables.yaml: wireless_link_qual_max`; `core.cc:536–538`) | darwin.mm sets `ns->link_qual_max = 0` (`darwin.mm:694`). No public API. | none | 🔴 | P3 | Drop (stub to 0). Meaningless on macOS. |
| `wireless_link_qual_perc (net)` | Wireless link quality as percentage (`qual/qual_max × 100`). "Linux only." (`variables.yaml: wireless_link_qual_perc`; `core.cc:539–541`) | Computed from `link_qual / link_qual_max`; both are 0 on macOS. | none | 🔴 | P3 | Drop (stub to 0). Same root limitation as `wireless_link_qual`. |
| `wireless_link_bar (net)` | Graphical bar showing wireless link quality. "Linux only." (`variables.yaml: wireless_link_bar`; `core.cc:542–544`, callback `wireless_link_barval`) | Renders from `link_qual / link_qual_max` fraction — 0/0 = empty bar. | none | 🔴 | P3 | Drop (renders as empty bar, matching darwin.mm's zero-initialization). |

---

## Summary for network group

- **Objects in group**: 21 (`addr`, `addrs`, `v6addrs`, `downspeed`, `downspeedf`, `downspeedgraph`, `upspeed`, `upspeedf`, `upspeedgraph`, `totaldown`, `totalup`, `wireless_essid`, `wireless_ap`, `wireless_bitrate`, `wireless_channel`, `wireless_freq`[coarse], `wireless_mode`, `wireless_link_qual`[drop], `wireless_link_qual_max`[drop], `wireless_link_qual_perc`[drop], `wireless_link_bar`[drop])
- **Feasibility breakdown**: 14× 🟢, 3× 🟡 (`addrs`, `v6addrs`, `wireless_freq`), 4× 🔴 (`wireless_link_*` × 4)
- **Priority breakdown**: 0× P0, 8× P1 (speed objects), 9× P2 (address/wireless), 4× P3 (all 🔴 objects)
- **macOS API surface**: POSIX `getifaddrs()` → `struct if_data` (`ifi_ibytes`/`ifi_obytes`) for all speed/total/address objects; `CoreWLAN.framework` (`CWWiFiClient`, `CWInterface`) for all wireless objects; entitlement `com.apple.developer.networking.wifi-info` required on macOS 12+ for SSID.
- **XRG cross-check**: `XRGNetMiner.m:187–233` uses `sysctl(NET_RT_IFLIST)` → `ifm_data.ifi_ibytes/ifi_obytes` — functionally equivalent to `getifaddrs()` → `if_data`. Both apply the 32-bit rollover correction. Our port follows darwin.mm (`getifaddrs()`) for simplicity.
- **Key implementation notes**:
  1. **`NetworkDataSource`** calls `getifaddrs()` once per update interval. It builds/updates a `[String: InterfaceStats]` dict (keyed by interface name), populating `recvSpeed`, `transSpeed`, `totalRecv`, `totalTrans`, `ipv4Address` for each interface. All 19 non-dropped objects draw from this single dict.
  2. **32-bit rollover**: `ifi_ibytes`/`ifi_obytes` in `if_data` are historically `u_int32_t` (32-bit); they roll over at 4 GiB. Apply `delta = current < prev ? (0xFFFFFFFF − prev + current) : (current − prev)` (darwin.mm:754–762, XRGNetMiner.m:288–295).
  3. **Wireless "Linux only" reclassification**: `wireless_ap`, `wireless_bitrate`, `wireless_essid`, `wireless_mode` are labeled "Linux only" in variables.yaml but have a full Darwin implementation in darwin.mm via CoreWLAN. Our port exposes them (requires the wifi-info entitlement).
  4. **`wireless_ap` — resolved**: darwin.mm:648 uses `[interface hardwareAddress]` (the adapter's own NIC MAC — a bug). The correct Swift API is `CWInterface.bssid` which returns the AP's BSSID. Use `interface.bssid ?? ""`. Available macOS 10.7+. Note: macOS 10.15+ restricts BSSID access to apps with location permission (`NSLocationWhenInUseUsageDescription` + always-authorization) in addition to the wifi-info entitlement.
  5. **`wireless_freq` coarseness**: darwin.mm returns "2 GHz" or "5 GHz" (band only). Linux's WEXT API returns exact MHz. ⚠️ REQUIRES OPERATOR ACTION: check whether `CWChannel` exposes exact center frequency in macOS 13+/14+ SDK — if so, `wireless_freq` can be upgraded to 🟢.

---

## Group: Disk & filesystem

> Source entries: `../conky/doc/variables.yaml` (each row). Object registration:
> `../conky/src/core.cc` (line citations below). Filesystem implementation:
> `../conky/src/data/fs.cc` and `../conky/src/data/fs.h`. Disk I/O implementation:
> `../conky/src/data/hardware/diskio.cc` / `diskio.h`; Darwin stub: `../conky/src/data/os/darwin.mm:1108–1110`.
> No XRG disk miner exists (XRG Data Miners only covers CPU, Memory, Net, GPU, Battery, Temperature, Processes).

### Filesystem stats (`fs_*`)

All 8 objects are backed by a single `statfs(2)` call per mounted path. On macOS,
`struct statfs.f_fstypename` is directly available, so `fs_type` needs no `/proc/mounts`
lookup (confirmed: `fs.cc:170–179`, `#if (defined(__APPLE__) && defined(__MACH__))` guard
branches straight to `s.f_fstypename`).

**Key fields**: `f_blocks` × `f_bsize` = total; `f_bavail` × `f_bsize` = free-for-users;
`f_bfree` × `f_bsize` = free-for-root; `f_fstypename` = type string.
**Note**: Conky's `fs_used` = `(f_blocks − f_bfree) × f_bsize` (root-level free subtracted),
while `fs_free` = `f_bavail × f_bsize` (non-root available). This matches `fs.cc:151–153`.

| object | conky semantics (cite) | native macOS API | XRG ref | feasibility | priority | notes / decision |
|--------|------------------------|------------------|---------|-------------|----------|------------------|
| `fs_bar (height,width) fs` | Progress bar showing fraction of filesystem used. `(f_blocks − f_bavail) / f_blocks`. (`variables.yaml: fs_bar`; `core.cc:1002–1003`, `init_fs_bar` + `fs_barval`; `fs.cc:231–248`) | `statfs(path, &s)` → `s.f_blocks`, `s.f_bavail`, `s.f_bsize`. Bar fraction = `1.0 − Double(s.f_bavail) / Double(s.f_blocks)`. Render via shared `BarRenderer`. | none | 🟢 | P1 | `FsDataSource` caches one `struct statfs` per mount point, refreshed each update. `init_fs_bar` also calls `scan_bar` for height/width args — the bar dimensions are object-level config, not data. |
| `fs_bar_free (height,width) fs` | Progress bar showing fraction of filesystem free. (`variables.yaml: fs_bar_free`; `core.cc:1004–1005`, `fs_free_barval`; `fs.cc:248`) | Same `statfs` call. Bar fraction = `Double(s.f_bavail) / Double(s.f_blocks)`. | none | 🟢 | P1 | Inverse of `fs_bar`. Same `BarRenderer` with inverted value. |
| `fs_free (fs)` | Free space available to non-root users, auto-scaled with IEC units. (`variables.yaml: fs_free`; `core.cc:1006–1007`, `print_fs_free`; `fs.cc:278–286`) | `statfs.f_bavail * f_bsize`. Formatted via `human_readable()` equivalent (auto-select KiB/MiB/GiB). | none | 🟢 | P1 | Default path is "/" if arg omitted (`fs.cc:101–136`, `prepare_fs_stat`). |
| `fs_free_perc (fs)` | Percentage of filesystem free, available to non-root users. (`variables.yaml: fs_free_perc`; `core.cc:1010–1011`, `fs_free_percentage`; `fs.cc:278–286`) | `Double(s.f_bavail) / Double(s.f_blocks) * 100`. | none | 🟢 | P1 | Returns integer percentage 0–100 (`uint8_t` in Conky). |
| `fs_size (fs)` | Total filesystem size, auto-scaled. (`variables.yaml: fs_size`; `core.cc:1012–1013`, `print_fs_size`; `fs.cc:278–286`) | `statfs.f_blocks * f_bsize`. | none | 🟢 | P1 | |
| `fs_type (fs)` | Filesystem type string (e.g. "apfs", "hfs", "nfs"). (`variables.yaml: fs_type`; `core.cc:1014–1015`, `print_fs_type`; `fs.cc:287–292`) | `statfs.f_fstypename` — directly populated on macOS (`fs.cc:172–179`, `#if (defined(__APPLE__) && defined(__MACH__))` branch uses `s.f_fstypename`). No `/proc/mounts` lookup needed. | none | 🟢 | P1 | Returns e.g. "apfs" for Apple File System (macOS 10.13+), "hfs" for older HFS+, "nfs" for network mounts, etc. |
| `fs_used (fs)` | Filesystem used space (total − root-free), auto-scaled. (`variables.yaml: fs_used`; `core.cc:1016–1017`, `print_fs_used`; `fs.cc:278–286`) | `(statfs.f_blocks − statfs.f_bfree) * f_bsize`. Note: uses `f_bfree` (root quota), not `f_bavail`. (`fs.cc:153`: `fs->free = f_bfree * f_bsize`) | none | 🟢 | P1 | Slight compat nuance: `fs_used + fs_free` ≠ `fs_size` when reserved-for-root blocks exist (typical on HFS/APFS). This is faithful to Conky's behavior. |
| `fs_used_perc (fs)` | Percentage of filesystem used (root-free basis). (`variables.yaml: fs_used_perc`; `core.cc:1008–1009`, `fs_used_percentage`; `fs.cc:278–286`) | `Double(s.f_blocks − s.f_bfree) / Double(s.f_blocks) * 100`. | none | 🟢 | P1 | |

### Disk I/O (`diskio*`)

**Critical finding**: `update_diskio()` in `darwin.mm:1108–1110` is a **STUB** that only prints to stdout — Conky has never implemented disk I/O on macOS. There is also no XRG disk miner. The Swift port must implement this from scratch via IOKit.

**Native macOS API**: `IOKit.framework` → `IOBlockStorageDriver` statistics registry entries.
- Match: `IOServiceMatching("IOBlockStorageDriver")`
- Iterate: `IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator)`
- Per-service: `IORegistryEntryCreateCFProperties(service, &props, kCFAllocatorDefault, 0)`
- Stats dict key: `"Statistics"` → NSDictionary with cumulative counters:
  - `"Bytes (Read)"` → `UInt64` total bytes read since boot
  - `"Bytes (Written)"` → `UInt64` total bytes written since boot
- Device name: parent `IOMedia` registry entry → `kIOBSDNameKey` → e.g. "disk0", "disk1"
- Rate = delta(bytes) / update_interval. Conky's `diskio_stat.current` stores the smoothed rate.

**Device naming note (ADR-0002 concern)**: Conky configs reference Linux block device names ("sda", "sdb"). On macOS, BSD device names are "disk0", "disk1", etc. Users migrating conkyrc files must update device references. Document this clearly.

⚠️ **REQUIRES OPERATOR ACTION**: Run `ioreg -l -c IOBlockStorageDriver | grep -A5 "Statistics"` on the target machine to confirm the exact key names (`"Bytes (Read)"` vs `"Bytes (Written)"` vs other variants) and verify that per-device filtering by BSD name works as described. Also confirm `kIOMainPortDefault` vs `kIOMasterPortDefault` deprecation on current macOS SDK.

| object | conky semantics (cite) | native macOS API | XRG ref | feasibility | priority | notes / decision |
|--------|------------------------|------------------|---------|-------------|----------|------------------|
| `diskio (device)` | Current total disk I/O (read + write) in auto-scaled IEC units per second. Device optional; totals all disks if omitted. (`variables.yaml: diskio`; `core.cc:739–740`, `parse_diskio_arg` + `print_diskio`; `diskio.cc:159–160`) | IOKit `IOBlockStorageDriver` → `"Statistics"["Bytes (Read)"] + ["Bytes (Written)"]` delta / interval. (`darwin.mm:1108–1110` = STUB — must implement). | none | 🟡 | P2 | 🟡 because implementation requires IOKit work, Conky has no darwin implementation. `diskio_stat.current` = read + write smoothed over 15-sample ring buffer (`diskio.h:51`). v1 can omit smoothing (use raw delta). |
| `diskio_read (device)` | Current disk read speed in auto-scaled IEC units/s. (`variables.yaml: diskio_read`; `core.cc:741–742`, `print_diskio_read`; `diskio.cc:163–165`) | IOKit → `"Bytes (Read)"` delta / interval. | none | 🟡 | P2 | Same `DiskIODataSource` as `diskio`. |
| `diskio_write (device)` | Current disk write speed in auto-scaled IEC units/s. (`variables.yaml: diskio_write`; `core.cc:743–744`, `print_diskio_write`; `diskio.cc:167–169`) | IOKit → `"Bytes (Written)"` delta / interval. | none | 🟡 | P2 | Same `DiskIODataSource`. |
| `diskiograph (device) (h,w) (c1) (c2) (scale) (-l/-t/-x/-y/-m)` | Scrolling graph of total disk I/O; same graph flags as `cpugraph`. (`variables.yaml: diskiograph`; `core.cc:746–747`, `parse_diskiograph_arg` + `diskiographval`; `diskio.cc:185–188`) | Same `DiskIODataSource.totalRate` ring buffer; rendered by shared `GraphRenderer`. | none | 🟡 | P2 | Graph component is reused from CPU/mem/net graphs. No new data API beyond `diskio`. |
| `diskiograph_read (device) ...` | Scrolling graph of disk read speed; same flags. (`variables.yaml: diskiograph_read`; `core.cc:748–749`, `diskiographval_read`; `diskio.cc:191–194`) | `DiskIODataSource.readRate` ring buffer. | none | 🟡 | P2 | |
| `diskiograph_write (device) ...` | Scrolling graph of disk write speed; same flags. (`variables.yaml: diskiograph_write`; `core.cc:750–751`, `diskiographval_write`; `diskio.cc:197–200`) | `DiskIODataSource.writeRate` ring buffer. | none | 🟡 | P2 | |

### Miscellaneous disk objects

| object | conky semantics (cite) | native macOS API | XRG ref | feasibility | priority | notes / decision |
|--------|------------------------|------------------|---------|-------------|----------|------------------|
| `hddtemp (dev)` | Temperature of a selected hard disk as reported by the `hddtemp` daemon over TCP socket. (`variables.yaml: hddtemp`; `core.cc:1872–1874`; `hddtemp.cc:104–119` — TCP connect to `hddtemp_host:hddtemp_port`) | No `hddtemp` daemon on macOS. Remap to IOKit SMART temperature: `IOService` → parent `IOBlockStorageDevice` → `IOBlockStorageDeviceOperations` → `getPhysicalInterconnectLocation` / vendor-specific SMART pages. For Apple silicon SSDs, SMC key path (e.g. `TH0P`, `TH1P`) is more reliable. | none | 🟡 | P3 | 🟡 because a mapping exists (SMART/SMC) but is architecturally different from hddtemp daemon model. Feasibility depends on disk type: NVMe/APFS drives expose SMART data via IOKit on macOS; external USB drives may not. ⚠️ REQUIRES OPERATOR ACTION: prototype IOKit SMART temp access on target hardware. Flag as P3 — not needed for v1. |
| `disk_protect (device)` | Disk protection queue status ("frozen" or "free "); requires a Linux kernel patch. (`variables.yaml: disk_protect`; `core.cc:619–621`, `print_disk_protect_queue`) | No macOS equivalent. The Linux kernel patch in question (Lenovo/IBM active protection) has no macOS counterpart. | none | 🔴 | P3 | Drop. Stub to empty string or omit from template evaluation entirely. |
| `ioscheduler (disk)` | Linux I/O scheduler name for the given disk (e.g. "cfq", "noop", "deadline"). Reads `/sys/block/<disk>/queue/scheduler`. (`variables.yaml: ioscheduler`; `core.cc:651–653`, `print_ioscheduler`) | No macOS equivalent. macOS does not expose a user-configurable I/O scheduler via a public interface. | none | 🔴 | P3 | Drop. Linux-only sysfs concept. Stub to empty string. |

---

## Summary for disk & filesystem group

- **Objects in group**: 17 (`fs_bar`, `fs_bar_free`, `fs_free`, `fs_free_perc`, `fs_size`, `fs_type`, `fs_used`, `fs_used_perc`, `diskio`, `diskio_read`, `diskio_write`, `diskiograph`, `diskiograph_read`, `diskiograph_write`, `hddtemp`, `disk_protect`, `ioscheduler`)
- **Feasibility breakdown**: 8× 🟢 (all `fs_*`), 7× 🟡 (6 `diskio*` + `hddtemp`), 2× 🔴 (`disk_protect`, `ioscheduler`)
- **Priority breakdown**: 0× P0, 8× P1 (`fs_*` group), 6× P2 (all `diskio*`), 3× P3 (`hddtemp`, `disk_protect`, `ioscheduler`)
- **macOS API surface**:
  - `fs_*` group: POSIX `statfs(2)` → `struct statfs` (`f_blocks`, `f_bsize`, `f_bavail`, `f_bfree`, `f_fstypename`). One call per mount point per update. Fully supported on macOS — `f_fstypename` is natively available in `statfs`, no `/proc/mounts` needed.
  - `diskio*` group: `IOKit.framework` → `IOBlockStorageDriver` registry statistics (`"Bytes (Read)"`, `"Bytes (Written)"` cumulative counters). Requires `IOServiceGetMatchingServices` + `IORegistryEntryCreateCFProperties`. No prior Conky darwin.mm implementation (stub only). No XRG reference.
- **Key implementation notes**:
  1. **`FsDataSource`** calls `statfs(path, &s)` for each unique filesystem path in the template. Cache up to 16 entries (matching Conky's `MAX_FS_STATS` in `fs.cc:70–73`). Refreshed each update interval.
  2. **`DiskIODataSource`** iterates IOKit `IOBlockStorageDriver` services once per update, reads cumulative byte counters, computes delta, and stores per-device `readRate`/`writeRate`/`totalRate`. Keyed by BSD device name (`"disk0"`, `"disk1"`). Aggregate totals (all devices) stored under a sentinel key. The 15-sample rolling average in Conky's `diskio_stat` is optional for v1.
  3. **Device naming migration**: Linux conkyrc configs use "sda"/"sdb"; macOS uses "disk0"/"disk1". The ADR-0002 conkyrc-compat shim should document this as a required substitution in migration notes.
  4. **Dropped objects**: `disk_protect` and `ioscheduler` are Linux-only concepts with no macOS API surface. Stub both to empty string.
  5. **`hddtemp` remap (P3)**: The hddtemp daemon model (TCP socket) doesn't exist on macOS. The remap path is IOKit SMART temperature via `IOBlockStorageDevice` for spinning HDDs, or SMC sensor keys for Apple-internal SSDs. Defer to P3 and prototype before committing to a specific API.

---

## Summary for layout/formatting group

- **Objects in group**: 26 (alignc, alignr, color, color0–9, font, font0–9, goto, offset, voffset, tab, hr, stippled_hr, blink, outlinecolor, shadecolor, lowercase, uppercase, startcase, rstrip, lines, words, scroll, combine, eval, template0–9)
- **Feasibility breakdown**: 25× 🟢, 1× 🟡 (`blink`)
- **Priority breakdown**: 2× P0 (alignment), 14× P1 (core text engine), 8× P2 (rich), 1× P3 (`blink`)
- **macOS API surface**: `NSAttributedString` attributes (foregroundColor, font, backgroundColor, strokeColor, strokeWidth, kern, baselineOffset), `NSParagraphStyle`/`NSTextTab` (tabs), `NSBezierPath` (hr/stippled_hr), Swift `String` stdlib (case transforms, trim), Foundation file I/O (`String(contentsOf:)`), `DispatchSourceTimer` (scroll, blink P3).
- **No XRG reference** — layout/formatting is pure text rendering, XRG has no analogue.
- **Key implementation note**: Most P0/P1 objects require the TextTemplate engine to maintain per-line **cursor state** (x position, current font, current color). A `RenderContext` struct passed through `evaluate()` — holding `currentFont`, `currentColor`, `currentOutlineColor`, `currentShadeColor`, `cursorX`, `cursorY` — is the right shape. This is a foundational arch decision for the `TextTemplate` + `Renderer` subsystem.

---

## Group: Battery

> All Conky battery implementations on Darwin are stubs (`darwin.mm:1012–1028, 1113–1115`).
> XRG reference: `../XRG/Data Miners/XRGBatteryMiner.m` — uses `IOServiceGetMatchingServices`
> with `IOServiceMatching("IOPMPowerSource")` + `IORegistryEntryCreateCFProperties`.
> Public high-level API: `IOPowerSources.h` (IOKit.framework) — `IOPSCopyPowerSourcesInfo()`,
> `IOPSCopyPowerSourcesList()`, `IOPSGetPowerSourceDescription()`.

| object | conky semantics (cite) | native macOS API | XRG ref | feasibility | priority | notes / decision |
|--------|------------------------|------------------|---------|-------------|----------|------------------|
| `battery` | Combined status + percent string: "charging XX%" / "discharging XX%" / "charged" / "not present". Arg: battery name (default "BAT0"). (`variables.yaml:159–165`; `core.cc:549–558`; output format from `linux.cc:2007,2130–2133,2158–2161`; darwin stub `darwin.mm:1012–1015`) | `IOPSCopyPowerSourcesInfo()` + `IOPSGetPowerSourceDescription()` → `kIOPSPowerSourceStateKey`, `kIOPSIsChargingKey`, `kIOPSCurrentCapacityKey`, `kIOPSMaxCapacityKey` | `XRGBatteryMiner.m:119–139` (status logic) | 🟢 | P1 | Output string must match Linux format ("charging 75%", "discharging 35%", "charged") for config compat. Status logic: `IsCharging=true` → "charging N%"; `ExternalConnected=true AND FullyCharged=true` → "charged"; `ExternalConnected=false` → "discharging N%"; no battery → "not present". |
| `battery_percent` | Integer 0–100 percent remaining for named battery. Arg: battery name or "all" (mean across all). (`variables.yaml:175–182`; `core.cc:584–592`; `common.cc:814–816`; darwin stub `darwin.mm:1017–1020`) | `kIOPSCurrentCapacityKey` / `kIOPSMaxCapacityKey` from `IOPSGetPowerSourceDescription()`. For "all": average across all sources in `IOPSCopyPowerSourcesList()`. | `XRGBatteryMiner.m:167–169` (`chargePercent` method: `100 × totalCharge / totalCapacity`) | 🟢 | P1 | XRG computes from raw `AppleRawCurrentCapacity` / `AppleRawMaxCapacity` (mAh). Public API `kIOPS*Capacity` keys are percentages scaled 0–100 relative to design capacity — they are equivalent and preferable as a public API. |
| `battery_status` | Canonical status string only: "charging", "discharging", "charged", "not present", "empty". Arg: battery name. (`variables.yaml:198–204`; `core.cc:570–573`; `common.cc:823–838`) | Same `kIOPSPowerSourceStateKey` + `kIOPSIsChargingKey` + `FullyCharged` as `battery`. Normalize to exactly these five strings. | `XRGBatteryMiner.m:119–139` | 🟢 | P1 | `print_battery_status` normalizes its input via `strncmp` chains to exactly five canonical strings (`common.cc:826–837`). Our implementation must apply the same normalization. "empty" case: `kIOPSCurrentCapacityKey` == 0 and not charging. |
| `battery_time` | Remaining time formatted as "H:MM". Arg: battery name. (`variables.yaml:205–211`; `core.cc:574–582`; `common.cc:804–807`; darwin stub calls same stub as `battery`) | `kIOPSTimeToEmptyKey` (minutes to empty, when discharging) or `kIOPSTimeToFullChargeKey` (minutes to full, when charging). Both return `-1` if unknown/calculating. | `XRGBatteryMiner.m:37` (`minutesRemaining` key from `TimeRemaining` IOKit registry field) | 🟢 | P1 | Format output as `"\(minutes / 60):\(String(format: "%02d", minutes % 60))"`. Return empty string if value is `−1` (calculating). Public IOPowerSources key is `kIOPSTimeToEmptyKey` (CFNumberRef, minutes). |
| `battery_bar` | Battery percent as a rendered bar. Arg: height,width then battery name. (`variables.yaml:166–174`; `core.cc:605–614`; `barval` callback → `get_battery_perct_bar`; darwin stub `darwin.mm:1026–1028`) | Same percent value as `battery_percent`; the bar is a render primitive. | `XRGBatteryMiner.m:167–169` | 🟢 | P2 | Re-uses `BatteryDataSource.percentFor(name:)`. The bar renderer is a shared P1 primitive (see `hr` in layout group). Implement after `battery_percent` and the bar renderer exist. |
| `battery_short` | Short status code: `C` charging, `D` discharging, `F` fully charged, `N` not present, `E` empty, `U` unknown. Arg: battery name. (`variables.yaml:189–197`; `core.cc:559–568`; `common.cc:818–821`; darwin stub `darwin.mm:1113–1115`) | Same status logic as `battery_status`; map to single-char codes. | `XRGBatteryMiner.m:119–139` | 🟢 | P2 | Mapping: "charging" → `C`, "discharging" → `D`, "charged" → `F`, "not present" → `N`, "empty" → `E`, anything else → `U`. Thin wrapper over `battery_status` logic. |
| `battery_power_draw` | Current power draw in watts (formatted float). Arg: battery name. (`variables.yaml:183–188`; `core.cc:594–603`; `common.cc:809–812`; darwin stub `darwin.mm:1022–1025`) | IOKit registry `IOPMPowerSource`: `Amperage` (signed mA) × `Voltage` (mV) / 10⁶ = watts. Sign: negative amperage means discharging; report absolute value. (`XRGBatteryMiner.m:35–36, 100–108`) | `XRGBatteryMiner.m:35–36, 100–108` | 🟡 | P2 | `kIOPSCurrentKey` (public, mA) is available from `IOPSGetPowerSourceDescription()` but voltage is not in the public API — must use IOKit registry `"Amperage"` + `"Voltage"` keys as XRG does. These are not officially documented but stable across Apple Silicon + Intel. Flag as semi-private. |
| `pb_battery` | Legacy Apple powerbook object: `pb_battery status`, `pb_battery percent`, `pb_battery time`. Status outputs "fully charged", "charging", "discharging", "absent (running on AC)". (`variables.yaml:1679–1691`; `core.cc:657–671` with `PB_BATT_STATUS`/`PB_BATT_PERCENT`/`PB_BATT_TIME` enum) | Same `IOPSCopyPowerSourcesInfo()` data as `battery_*` group. `status` item maps directly to IOKit fields; `percent`/`time` items are wrappers. | `XRGBatteryMiner.m:119–139` | 🟢 | P2 | Historically the "canonical macOS Conky object" (predates ACPI `battery` on macOS). Status strings differ from `battery_status`: "fully charged" vs "charged", "absent (running on AC)" vs "not present". Implement as a thin wrapper over `BatteryDataSource` with a different status-string formatter. |
| `apm_battery_life` | APM battery percent. FreeBSD/OpenBSD only. (`variables.yaml:119–121`; `core.cc:1577`) | None — APM is a legacy BIOS power interface that macOS has never used. | none | 🔴 | P3 | Drop. Stub to empty string. APM was superseded by ACPI on all Apple hardware before OS X. |
| `apm_battery_time` | APM remaining time. FreeBSD/OpenBSD only. (`variables.yaml:122–126`; `core.cc:1578`) | None — same as `apm_battery_life`. | none | 🔴 | P3 | Drop. Stub to empty string. |

---

## Summary for battery group

- **Objects in group**: 10 (`battery`, `battery_bar`, `battery_percent`, `battery_power_draw`, `battery_short`, `battery_status`, `battery_time`, `pb_battery`, `apm_battery_life`, `apm_battery_time`)
- **Feasibility breakdown**: 8× 🟢 (`battery`, `battery_percent`, `battery_status`, `battery_time`, `battery_bar`, `battery_short`, `pb_battery`, `battery_power_draw`×🟡), 1× 🟡 (`battery_power_draw` — IOKit semi-private Amperage+Voltage), 2× 🔴 (`apm_battery_life`, `apm_battery_time`)
- **Priority breakdown**: 0× P0, 4× P1 (`battery`, `battery_percent`, `battery_status`, `battery_time`), 4× P2 (`battery_bar`, `battery_short`, `battery_power_draw`, `pb_battery`), 2× P3 (APM drops)
- **macOS API surface**:
  - **Public (preferred)**: `IOPowerSources.h` (IOKit.framework) — `IOPSCopyPowerSourcesInfo()`, `IOPSCopyPowerSourcesList()`, `IOPSGetPowerSourceDescription()`. Keys: `kIOPSCurrentCapacityKey`, `kIOPSMaxCapacityKey`, `kIOPSIsChargingKey`, `kIOPSTimeToEmptyKey`, `kIOPSTimeToFullChargeKey`, `kIOPSPowerSourceStateKey`.
  - **Semi-private (watts only)**: IOKit registry `IOServiceMatching("IOPMPowerSource")` + `IORegistryEntryCreateCFProperties`. Keys: `"Amperage"` (signed mA), `"Voltage"` (mV). Stable but not in SDK headers. XRG uses this path (`XRGBatteryMiner.m:76–93`).
- **Key implementation notes**:
  1. **`BatteryDataSource`** collects once per update interval using a two-layer approach: public `IOPSCopyPowerSourcesInfo()` for status/percent/time; IOKit registry for Amperage+Voltage (watts only).
  2. **Argument mapping**: Conky uses Linux-style names ("BAT0", "BAT1", "all"). Map "BAT0" → `sourceList[0]`, "BAT1" → `sourceList[1]`, "all" → aggregate (mean percent, max time). Most Macs have exactly 1 battery — the default "BAT0" works.
  3. **Conky darwin stubs**: Every battery function in `darwin.mm` is a stub (`darwin.mm:1012–1028, 1113–1115`). XRG's `XRGBatteryMiner.m` is the authoritative native reference.
  4. **`pb_battery` note**: This object is described in `variables.yaml` as "Apple powerbook/ibook" — it was the correct macOS battery object before `battery` gained Darwin support. Its status strings differ from `battery_status` ("fully charged" vs "charged"); implement as a separate formatter atop the same data.
  5. **Watts accuracy**: `battery_power_draw` watts = `|amperage_mA| × voltage_mV / 1_000_000`. Sign convention: negative amperage means discharging (XRG `XRGBatteryMiner.m:100–108`). For charging, amperage is positive. Report unsigned watts regardless of direction.

---

## Group: Thermal, fan & hardware sensors

> All 26 objects in this group are Linux-specific hardware interfaces — ACPI,
> sysfs hwmon/I2C/platform, Dell i8k, IBM ThinkPad ACPI, old Apple PPC adt746x,
> Sony laptop ACPI. macOS has no ACPI userspace, no sysfs, and none of these
> kernel modules. Conky's darwin.mm has only stubs for the two ACPI entry points
> (`darwin.mm:1007,1031`); every other object in this group is compile-guarded
> away on Darwin entirely.
>
> The macOS native path (SMC on Intel, IOHIDEventSystem on Apple Silicon) is
> documented in the implementation notes as a **proposed extension group** —
> objects not in the upstream Conky spec but essential for a useful macOS port.
> XRG reference: `../XRG/Data Miners/XRGTemperatureMiner.m` (Intel SMC path) +
> `../XRG/Data Miners/APSL/XRGAppleSiliconSensorMiner.m` (AS IOHIDEvent path).

### ACPI (Linux/BSD only)

| object | conky semantics (cite) | native macOS API | XRG ref | feasibility | priority | notes / decision |
|--------|------------------------|------------------|---------|-------------|----------|------------------|
| `acpitemp` | ACPI temperature in °C. (`variables.yaml:44`; `core.cc:414–417`, callbacks `open_acpi_temperature`/`print_acpitemp`/`free_acpitemp`; `darwin.mm:1007` STUB) | None — macOS exposes no ACPI userspace interface. | none | 🔴 | P3 | Stub to empty string. Both entry points in darwin.mm are printf-stubs (`darwin.mm:1007: "get_acpi_temperature: STUB"`, `darwin.mm:1031: "open_acpi_temperature: STUB"`). |
| `acpifan` | ACPI fan state string. (`variables.yaml:42–43`; `core.cc:548`) | None — no ACPI fan interface on macOS. | none | 🔴 | P3 | Stub to empty string. |

### Old Apple PPC hardware (therm_adt746x Linux module)

| object | conky semantics (cite) | native macOS API | XRG ref | feasibility | priority | notes / decision |
|--------|------------------------|------------------|---------|-------------|----------|------------------|
| `adt746xcpu` | CPU temperature from therm_adt746x kernel module. (`variables.yaml:58–59`) | None — therm_adt746x is a Linux module for obsolete PowerBook G4/iBook G4 hardware. | none | 🔴 | P3 | Drop. Hardware predates Intel transition; no macOS equivalent and hardware is museum-grade. |
| `adt746xfan` | Fan speed from therm_adt746x. (`variables.yaml:60–61`) | None. | none | 🔴 | P3 | Drop. Same reasoning as `adt746xcpu`. |

### Linux sysfs sensor interfaces (hwmon, I2C, platform)

| object | conky semantics (cite) | native macOS API | XRG ref | feasibility | priority | notes / decision |
|--------|------------------------|------------------|---------|-------------|----------|------------------|
| `hwmon` | Hwmon sensor from `/sys/class/hwmon/`. Args: dev (number or module name), type (`in`/`fan`/`temp`), N, factor, offset. (`variables.yaml:808–828`; `core.cc:1056–1058`, `parse_hwmon_sensor`) | None — `/sys/class/hwmon/` is Linux-only. | none | 🔴 | P3 | Drop. Stub to empty string. |
| `hwmonbar` | Same as `hwmon` but renders as a horizontal bar. (`variables.yaml:829–843`; `core.cc:1059–1060`, `parse_hwmon_bar`) | None. | none | 🔴 | P3 | Drop. Stub to empty string. |
| `i2c` | I2C sensor from `/sys/bus/i2c/devices/`. Same arg types as hwmon. (`variables.yaml:844–860`; `core.cc:1042–1044`, `parse_i2c_sensor`) | None — Linux sysfs I2C bus abstraction. | none | 🔴 | P3 | Drop. Stub to empty string. |
| `i2cbar` | Same as `i2c` but as a horizontal bar. (`variables.yaml:861–874`; `core.cc:1045–1047`, `parse_i2c_bar`) | None. | none | 🔴 | P3 | Drop. Stub to empty string. |
| `platform` | Platform sensor from `/sys/bus/platform/devices/`. Same arg types. (`variables.yaml:1865–1879`; `core.cc:1048–1051`, `parse_platform_sensor`) | None — Linux platform bus (ACPI/etc.). | none | 🔴 | P3 | Drop. Stub to empty string. |
| `platformbar` | Same as `platform` but as a horizontal bar. (`variables.yaml:1880–1893`; `core.cc:1052–1055`, `parse_platform_bar`) | None. | none | 🔴 | P3 | Drop. Stub to empty string. |

### Dell Inspiron i8k kernel driver (Linux)

| object | conky semantics (cite) | native macOS API | XRG ref | feasibility | priority | notes / decision |
|--------|------------------------|------------------|---------|-------------|----------|------------------|
| `i8k_cpu_temp` | CPU temperature via `/proc/i8k` on Dell Inspiron laptops. (`variables.yaml:888–891`; `core.cc:626–627`) | None — Dell-specific Linux kernel module. | none | 🔴 | P3 | Drop (6 remaining i8k objects same verdict). |
| `i8k_left_fan_rpm` | Left fan RPM via `/proc/i8k`. (`variables.yaml:892–897`; `core.cc:631–632`) | None. | none | 🔴 | P3 | Drop. |
| `i8k_left_fan_status` | Left fan status string via `/proc/i8k`. (`variables.yaml:898–903`; `core.cc:627–629`) | None. | none | 🔴 | P3 | Drop. |
| `i8k_right_fan_rpm` | Right fan RPM via `/proc/i8k`. (`variables.yaml:904–909`; `core.cc:633–634`) | None. | none | 🔴 | P3 | Drop. |
| `i8k_right_fan_status` | Right fan status string via `/proc/i8k`. (`variables.yaml:910–915`; `core.cc:629–630`) | None. | none | 🔴 | P3 | Drop. |
| `i8k_ac_status` | AC power status via `/proc/i8k`. (`variables.yaml:875–879`) | None. | none | 🔴 | P3 | Drop. |
| `i8k_bios` | BIOS version via `/proc/i8k`. (`variables.yaml:880–883`) | None. | none | 🔴 | P3 | Drop. |
| `i8k_buttons_status` | Volume button status via `/proc/i8k`. (`variables.yaml:884–887`) | None. | none | 🔴 | P3 | Drop. |
| `i8k_serial` | Laptop serial number via `/proc/i8k`. (`variables.yaml:916–919`) | None. | none | 🔴 | P3 | Drop. |
| `i8k_version` | i8k driver version string. (`variables.yaml:920–923`) | None. | none | 🔴 | P3 | Drop. |

### IBM ThinkPad ACPI (Linux)

| object | conky semantics (cite) | native macOS API | XRG ref | feasibility | priority | notes / decision |
|--------|------------------------|------------------|---------|-------------|----------|------------------|
| `ibm_fan` | Fan speed from IBM ACPI (`/proc/acpi/ibm/fan`). (`variables.yaml:928–929`; `core.cc:640`) | None — ThinkPad-specific Linux ACPI driver. | none | 🔴 | P3 | Drop. |
| `ibm_temps` | Temperatures from IBM ACPI sensors N=0..7. (`variables.yaml:930–936`; `core.cc:641–647`) | None. | none | 🔴 | P3 | Drop. |
| `ibm_brightness` | Screen brightness from IBM ACPI. (`variables.yaml:924–927`) | None (macOS brightness is managed by WindowServer/Ambient light sensor, not via a conky object). | none | 🔴 | P3 | Drop. Not a sensor read — it's a control-plane value with no standard Conky macOS mapping. |
| `ibm_thinklight` | ThinkLight keyboard backlight state. (`variables.yaml:937–940`) | None. | none | 🔴 | P3 | Drop. |
| `ibm_volume` | ThinkPad volume/mute state from IBM ACPI. (`variables.yaml:941–944`) | None (macOS volume via CoreAudio is a different problem domain, not a sensor). | none | 🔴 | P3 | Drop. Not thermal; included in this group as ThinkPad ACPI object family. |

### Sony laptop ACPI (Linux)

| object | conky semantics (cite) | native macOS API | XRG ref | feasibility | priority | notes / decision |
|--------|------------------------|------------------|---------|-------------|----------|------------------|
| `sony_fanspeed` | Fan speed from Sony laptop ACPI (`/sys/devices/platform/sony-laptop`). (`variables.yaml:2078`; `core.cc:649–650`) | None — Sony ACPI driver is Linux-only. | none | 🔴 | P3 | Drop. |

---

## macOS-native thermal extension (design proposal)

> **This section proposes macOS-native extension objects** not present in the
> upstream Conky spec. The gap is real: a macOS system monitor without CPU
> temperature and fan speed is not useful. These would be macOS-only objects,
> documented as platform extensions, with config-compat shim mapping
> (see ADR-0002) noting they have no Linux equivalent.

### Intel Mac path: SMC via IOKit

XRG uses `SMCInterface` (derived from IOPMLibPrivate.c, APSL-licensed) to connect
to the `AppleSMC` IOKit service and read 4CC (FourCharCode) key-value pairs.

Key implementation details (cited from `../XRG/Data Miners/APSL/SMCInterface.m`
and `../XRG/Data Miners/APSL/SMCSensors.m`):

- Service connection: `IOServiceGetMatchingService(kIOMasterPortDefault, IOServiceMatching("AppleSMC"))` → `io_service_t`
- Protocol: `IOConnectCallStructMethod` with `kSMCReadKey = 5`, `kSMCGetKeyInfo = 9`, `kSMCGetKeyCount = 7`, `kSMCGetKeyFromIndex = 8` (from `SMCInterface.m:41–64`)
- Temperature encoding: `sp78` fixed-point type (8.8 signed) → divide by 256 → °C
- Fan encoding: `fp2dot14` or `fpe2` → decode to float RPM
- Known temperature keys (from `SMCSensorNames.plist` + community knowledge): `TC0P` (CPU proximity), `TC1C` (CPU core 1), `TG0P` (GPU proximity), `TCAH` (CPU heatsink), `Ts0P` (palm rest), etc.
- Known fan keys: `F0Ac` (Fan 0 actual RPM), `F1Ac` (Fan 1 actual), `F0Mn`/`F0Mx` (min/max), `FNum` (fan count)
- XRG reference: `XRGTemperatureMiner.m:81` (`smcSensors = [[SMCSensors alloc] init]`), `XRGTemperatureMiner.m:143–185` (read loop)
- Convenience wrapper: `SMCSensors.temperatureValuesIncludingUnknown:` returns `NSDictionary<SMCKey, NSNumber(°C)>` (`SMCSensors.h:52`); `SMCSensors.fanValues` returns nested dict by fan ID (`SMCSensors.h:47`)

### Apple Silicon path: IOHIDEventSystem

XRG uses a separate `XRGAppleSiliconSensorMiner` (arm64 only) for temperature:

```
IOHIDEventSystemClientRef client = IOHIDEventSystemClientCreate(kCFAllocatorDefault);
IOHIDEventSystemClientSetMatching(client, @{
    @"PrimaryUsagePage": @(kHIDPage_AppleVendor),    // 0x00ff
    @"PrimaryUsage":     @(kHIDUsage_AppleVendor_TemperatureSensor)  // 0x0005
});
CFArrayRef services = IOHIDEventSystemClientCopyServices(client);
// per service:
NSString *name = IOHIDServiceClientCopyProperty(service, CFSTR("Product"));
IOHIDEventRef event = IOHIDServiceClientCopyEvent(service, kIOHIDEventTypeTemperature, 0, 0);
IOHIDFloat temp = IOHIDEventGetFloatValue(event, IOHIDEventFieldBase(kIOHIDEventTypeTemperature));
```

Sensor names are chip-level strings ("PMU tdev8", "e-Core PMU0", "p-Core PMU0", etc.),
not the human-readable "CPU Proximity" keys of the SMC world. A name-mapping table
(derived from community projects like MenuMeters, apple_sensors) is needed.
Source: `XRGAppleSiliconSensorMiner.m:50–88`.

Fan speed on Apple Silicon: `XRGTemperatureMiner.m` also calls `smcSensors.fanValues`
on AS — whether `AppleSMC` is accessible on AS hardware for fan data is not confirmed
by the XRG code alone.

> ⚠️ **REQUIRES OPERATOR ACTION — Apple Silicon fan speed**: Verify whether
> `IOServiceGetMatchingService(kIOMasterPortDefault, IOServiceMatching("AppleSMC"))`
> succeeds on Apple Silicon hardware. If not, check whether fan speed is available
> via a separate IOHIDEventSystem usage page. Third-party tools (Stats.app,
> iStatMenus) report fan speed on M-series; the exact API surface needs empirical
> confirmation before `ThermalDataSource` is specced for AS fan objects.

### Proposed extension object names

| object | semantics | native API | feasibility | priority |
|--------|-----------|------------|-------------|----------|
| `cpu_temp` | CPU die/proximity temperature in °C. Arg: optional sensor index. | Intel: SMC `TC0P` (or `TC1C` etc.); AS: IOHIDEventSystem p-Core PMU temperature | 🟡 | P2 |
| `fan_speed(N)` | Fan N actual speed in RPM. N defaults to 0. | Intel: SMC `F0Ac`, `F1Ac` …; AS: TBD (see ⚠️ above) | 🟡 | P2 |
| `fan_count` | Number of fans present. | Intel: SMC `FNum` key; AS: TBD | 🟡 | P3 |

These objects are 🟡 (not 🟢) because the Apple Silicon fan path is unconfirmed and
the sensor-name mapping table requires empirical work.

---

## Group: GPU

> Source entries: `../conky/doc/variables.yaml:1541–1652`. Object registration:
> `../conky/src/core.cc:1913–1959`, all guarded by `#ifdef BUILD_NVIDIA`.
> darwin.mm has **zero GPU implementation** — a grep for `nvidia|gpu|GPU|BUILD_NVIDIA`
> in `darwin.mm` returns nothing. Conky's GPU objects depend entirely on the
> Linux-only XNVCtrl library (an X11 NVIDIA extension). Native reference:
> `../XRG/Data Miners/XRGGPUMiner.m` (uses `kIOAcceleratorClassName` + `IOPCIDevice`
> IOKit service matching).

### Display-variant objects (all share one GPUDataSource)

The four `nvidia*` objects are display-variant wrappers around the same data source.
They accept the same sub-arguments (listed in the sub-attribute table below); the
object name selects the rendering primitive, the argument selects the metric.

| object | conky semantics (cite) | native macOS API | XRG ref | feasibility | priority | notes / decision |
|--------|------------------------|------------------|---------|-------------|----------|------------------|
| `nvidia(arg)` | Print GPU attribute `arg` as text. All NVIDIA attributes via XNVCtrl. (`variables.yaml:1541–1585`; `core.cc:1913–1924`, callback `print_nvidia_value`) | `GPUDataSource` using `kIOAcceleratorClassName` IOKit service; see sub-attribute table for per-metric mapping. | `XRGGPUMiner.m:136–265` | 🟡 | P2 | 6/28 sub-attributes are 🟢; 4 are 🟡 (temp/fan share ThermalDataSource); 18 are 🔴 (clock freqs, perf levels, PCIe — no public macOS API). |
| `nvidiabar(h,w arg)` | Same data as `nvidia`, drawn as horizontal bar. (`variables.yaml:1586–1613`; `core.cc:1926–1935`, callback `get_nvidia_barval`) | Same `GPUDataSource`; bar rendered by the same `BarRenderer` used for `cpubar`, `membar`, etc. | `XRGGPUView.m:154–185` | 🟡 | P2 | Reuses bar rendering primitive; only scalar (0–100) sub-attributes are valid. Several args incompatible per spec (`gputempthreshold`, `gpufreqmin/max`, etc. — all 🔴 anyway). |
| `nvidiagauge(h,w arg)` | Same data, drawn as round gauge. (`variables.yaml:1614–1628`; `core.cc:1949–1959`, callback `get_nvidia_barval`) | Same `GPUDataSource`; reuses gauge renderer. | none | 🟡 | P2 | Gauge renderer is shared with other gauge objects; no GPU-specific rendering logic needed. |
| `nvidiagraph(arg h,w c1 c2 scale -t -l GPU_ID)` | Same data, drawn as scrolling graph. GPU_ID is required here. (`variables.yaml:1629–1652`; `core.cc:1937–1947`, callback `get_nvidia_barval`) | Same `GPUDataSource`; reuses graph renderer (same as `cpugraph`, `memgraph`). | `XRGGPUView.m:138–171` | 🟡 | P3 | Graph history requires a ring buffer per GPU per attribute in GPUDataSource. |

### Sub-attribute feasibility table

The 28 sub-arguments accepted by `${nvidia arg}` (and bar/gauge/graph variants):

| sub-argument (alias) | semantics | native macOS API | feasibility | priority | notes |
|----------------------|-----------|------------------|-------------|----------|-------|
| `gpuutil` | GPU utilization % | `PerformanceStatistics["Device Utilization %"]` from `kIOAcceleratorClassName` IOKit service | 🟢 | P2 | XRG: `XRGGPUMiner.m:368,373`. Apple Silicon returns this key directly from the accelerator dict with nil PCI device (`XRGGPUMiner.m:241–249`). |
| `memused` (`mem`) | VRAM used (bytes) | `PerformanceStatistics["vramUsedBytes"]` (discrete); `"In use system memory"` (AS) | 🟢 | P2 | XRG: `XRGGPUMiner.m:365,382–384`. Fallback: `"inUseVidMemoryBytes"` (`XRGGPUMiner.m:376`). |
| `memfree` (`memavail`) | VRAM free (bytes) | `PerformanceStatistics["vramFreeBytes"]`; or `totalVRAM − usedVRAM` when free key absent | 🟢 | P2 | XRG: `XRGGPUMiner.m:366`. GART fallback: `"gartFreeBytes"` (`XRGGPUMiner.m:400`). |
| `memmax` (`memtotal`) | Total VRAM (bytes) | `IOPCIDevice["VRAM,totalMB"] × 1 MiB`; `"ATY,memsize"` (AMD alt); `"Alloc system memory"` (AS) | 🟢 | P2 | XRG: `XRGGPUMiner.m:341–358,385–388`. |
| `memutil` (`memperc`) | VRAM utilization % | Computed: `usedVRAM / totalVRAM × 100` | 🟢 | P2 | Derived from the two keys above; no extra IOKit call. |
| `modelname` | GPU model name string | `IOPCIDevice["model"]` key (CFData → NSString, null-terminated); `MTLDevice.name` for Apple Silicon | 🟢 | P2 | XRG: `XRGGPUMiner.m:175–178` reads `"model"` as `CFData`. AS: `IOPCIDevice` is absent; `MTLCopyAllDevices()[N].name` returns the chip string (e.g. `"Apple M3 Pro"`). |
| `gputemp` (`temp`) | GPU die temperature °C | Intel: SMC key `TGDD` or `TG0P` (GPU die/proximity); AS: IOHIDEventSystem GPU sensor | 🟡 | P2 | Delegates entirely to `ThermalDataSource` (same infrastructure as proposed `cpu_temp` extension from iter 10). SMC key names vary by GPU vendor (`TG0P`=GPU proximity, `TGDD`=GPU die). Sensor-name mapping table required. |
| `fanspeed` | GPU fan speed RPM | Intel: SMC `F0Ac`/`F1Ac` (same keys as CPU fans — may be GPU-dedicated on iMac/Mac Pro); AS: TBD per ⚠️ in iter-10 finding | 🟡 | P2 | Delegates to `ThermalDataSource`. The fan serving the GPU is not separately keyed on most Macs; we expose all fans and let the user pick by index. |
| `fanlevel` | Fan speed as % of max | Computed: `(F0Ac − F0Mn) / (F0Mx − F0Mn) × 100` from SMC min/max keys | 🟡 | P3 | Same delegation to `ThermalDataSource`. Requires `F0Mn`, `F0Mx` in addition to `F0Ac`. |
| `driverversion` | GPU driver version string | IOKit accelerator dict may expose `"CFBundleVersion"` or vendor-specific key; not standardized | 🟡 | P3 | No guaranteed key across AMD/Apple/Intel accelerators. Investigation needed. ⚠️ REQUIRES OPERATOR: run `ioreg -l -c IOAccelerator | grep -i version` to see what keys are present on the test machine. |
| `gpufreqcur` (`gpufreq`) | Current GPU core clock MHz | None — no public macOS API exposes GPU clock frequency | 🔴 | — | Drop. IOKit PerformanceStatistics has no standard clock key; Metal has no `MTLDevice` clock property. |
| `gpufreqmin` | Minimum GPU clock MHz | None. | 🔴 | — | Drop. |
| `gpufreqmax` | Maximum GPU clock MHz | None. | 🔴 | — | Drop. |
| `memfreqcur` (`memfreq`) | Current VRAM clock MHz | None. | 🔴 | — | Drop. |
| `memfreqmin` | Minimum VRAM clock MHz | None. | 🔴 | — | Drop. |
| `memfreqmax` | Maximum VRAM clock MHz | None. | 🔴 | — | Drop. |
| `mtrfreqcur` (`mtrfreq`) | Current memory transfer rate clock MHz | None. | 🔴 | — | Drop (all three MTR clocks). |
| `mtrfreqmin` | Minimum MTR clock MHz | None. | 🔴 | — | Drop. |
| `mtrfreqmax` | Maximum MTR clock MHz | None. | 🔴 | — | Drop. |
| `perflevelcur` (`perflevel`) | Current NVIDIA performance level (0–n) | None — NVIDIA perf-level abstraction is XNVCtrl-specific. macOS has no GPU P-state API. | 🔴 | — | Drop. |
| `perflevelmin` | Lowest performance level | None. | 🔴 | — | Drop. |
| `perflevelmax` | Highest performance level | None. | 🔴 | — | Drop. |
| `perfmode` | NVIDIA performance mode string | None. | 🔴 | — | Drop. |
| `membwutil` | Memory bandwidth utilization % | None — no public macOS API. | 🔴 | — | Drop. Metal Performance Shaders can measure bandwidth in benchmarks but not as a live stat. |
| `videoutil` | Video engine utilization % | Possibly in IOKit `PerformanceStatistics["Renderer Utilization %"]` on some drivers, but not standardized. | 🔴 | — | Drop for v1. ⚠️ REQUIRES OPERATOR: `ioreg -l -c IOAccelerator | grep -i utiliz` to check available keys. |
| `pcieutil` | PCIe bandwidth utilization % | None — Apple Silicon has no PCIe bus; discrete GPU PCIe stats not publicly exposed. | 🔴 | — | Drop. |
| `gputempthreshold` | GPU throttle temperature threshold °C | Not publicly exposed on macOS. | 🔴 | — | Drop. |
| `ambienttemp` (`ambient`) | Ambient temperature outside the GPU card | No GPU-card-specific ambient sensor exposed on macOS. SMC ambient keys (`TA0P` etc.) measure case ambient, not GPU-card ambient. | 🔴 | — | Drop. |
| `imagequality` | NVIDIA ForceWare image quality setting | None — NVIDIA proprietary driver setting, no macOS API. | 🔴 | — | Drop. macOS GPU quality settings are managed by Metal internally. |

### GPUDataSource design

```
GPUDataSource {
    update() {
        // 1. Enumerate IOAccelerator services (kIOAcceleratorClassName)
        //    — same pattern as XRGGPUMiner.m:143–162
        // 2. Enumerate IOPCIDevice services; match to accelerators via
        //    IOPCIMatch vendor+device composite — XRGGPUMiner.m:272–315
        // 3. Apple Silicon: no IOPCIDevice → use accelerator dict directly
        //    with MTLCopyAllDevices()[i].name for model — XRGGPUMiner.m:241–249
        // 4. Per GPU: read PerformanceStatistics dict for util/VRAM keys
        // 5. For gputemp / fanspeed / fanlevel: delegate to ThermalDataSource
        //    (no duplicate SMC connection)
    }
    gpus: [GPUSnapshot]   // indexed by GPU_ID argument
}
GPUSnapshot {
    utilization: Int         // "Device Utilization %" (0–100)
    totalVRAM: Int64         // bytes
    usedVRAM: Int64
    freeVRAM: Int64
    modelName: String
    vendor: GPUVendor        // .apple .amd .intel .nvidia (legacy discrete)
}
```

Update cadence: 1 s (same as CPU/memory). Ring buffers for graph history are held
inside `GPUDataSource`, one ring per GPU, sufficient for `default_graph_width` samples
(configurable; default 256 from `config_settings.yaml`).

**Architectural finding — renderer unification**: `nvidiabar`, `nvidiagauge`, and
`nvidiagraph` must share the bar/gauge/graph rendering primitives with `cpubar`,
`membar`, `cpugraph`, etc. The TextTemplate engine dispatches on callback type
(`barval`, `gaugeval`, `graphval`), not on object family name. This means GPU bar/
gauge/graph rendering requires zero GPU-specific rendering code — only
`GPUDataSource.utilization` (or other scalar attribute) needs to feed the same
`BarRenderer`/`GaugeRenderer`/`GraphRenderer` already used by other objects.
(`core.cc:1934` uses `obj->callbacks.barval = &get_nvidia_barval` — the same
callback type as `cpubar`'s `cpu_barval`. Our Swift equivalent should mirror this.)

---

## Summary for thermal, fan & hardware sensors group

- **Objects in group (upstream Conky)**: 26 — all 🔴 (Linux-only hardware interfaces)
  - ACPI: `acpitemp`, `acpifan` (2)
  - sysfs hwmon: `hwmon`, `hwmonbar` (2)
  - sysfs I2C: `i2c`, `i2cbar` (2)
  - sysfs platform: `platform`, `platformbar` (2)
  - Dell i8k: `i8k_cpu_temp`, `i8k_left/right_fan_rpm`, `i8k_left/right_fan_status`, `i8k_ac_status`, `i8k_bios`, `i8k_buttons_status`, `i8k_serial`, `i8k_version` (10)
  - IBM ThinkPad: `ibm_fan`, `ibm_temps`, `ibm_brightness`, `ibm_thinklight`, `ibm_volume` (5)
  - Old Apple PPC: `adt746xcpu`, `adt746xfan` (2)
  - Sony: `sony_fanspeed` (1)
- **Feasibility breakdown**: 26× 🔴
- **Proposed macOS-native extensions** (not in upstream spec): `cpu_temp`, `fan_speed(N)`, `fan_count` — all 🟡 pending AS fan confirmation
- **macOS API surface**:
  - **Intel**: `IOServiceGetMatchingService(kIOMasterPortDefault, IOServiceMatching("AppleSMC"))` → `IOConnectCallStructMethod` with `kSMCReadKey` — reads 4CC keys. Wrapper: XRG's `SMCInterface`/`SMCSensors` (APSL-licensed, in `../XRG/Data Miners/APSL/`). Temperature: `sp78` decode → °C. Fan RPM: `fp2dot14`/`fpe2` decode.
  - **Apple Silicon**: `IOHIDEventSystemClientCreate` + match `{kHIDPage_AppleVendor, kHIDUsage_AppleVendor_TemperatureSensor}` → `IOHIDServiceClientCopyEvent(kIOHIDEventTypeTemperature)` → `IOHIDEventGetFloatValue`. Source: `XRGAppleSiliconSensorMiner.m`.
- **Key implementation notes**:
  1. **Conky darwin stubs**: Only `get_acpi_temperature` and `open_acpi_temperature` exist in darwin.mm, both as printf-stubs (`darwin.mm:1007,1031`). All other thermal objects are compile-guarded away on Darwin.
  2. **`ThermalDataSource`** should be a runtime-branching type: detect `TARGET_CPU_ARM64` at build time (or check `AppleSMC` service availability at runtime) and dispatch to the appropriate path. The Intel path is via `SMCInterface`/`SMCSensors`; the AS path for temperature is via `XRGAppleSiliconSensorMiner` pattern.
  3. **License note**: `SMCInterface.m` and `SMCSensors.m` are APSL-2.0 (derived from Apple IOPMLibPrivate.c). They can be linked but their license must be acknowledged. The XRG code in `../XRG/Data Miners/APSL/` is the reference — do not vendor directly; write a clean Swift reimplementation using the same IOKit calls.
  4. **Sensor-name table**: Intel SMC key names (`TC0P`, `TG0P`, etc.) need a human-readable mapping plist (XRG ships `SMCSensorNames.plist`). For the extension objects `cpu_temp`/`fan_speed`, hardcode the canonical CPU/fan key shortcuts and expose a raw-key variant for advanced use.
  5. **Update cadence**: XRG samples temperature only every 5 seconds (not every 1s update tick) — see `XRGTemperatureMiner.m:114–118` (`temperatureCounter % 5`). A reasonable default for our `ThermalDataSource` is also 5s (configurable). SMC reads are not expensive but polling faster than firmware updates them adds no value.

---

## Group: Time & date

> Source entries: `../conky/doc/variables.yaml` entries for `time`, `utime`, `tztime`,
> `uptime`, `uptime_short`, `format_time`, `updates`. Implementation:
> `../conky/src/data/timeinfo.cc` (full source), `../conky/src/data/os/darwin.mm:369–382`
> (`update_uptime`), `../conky/src/common.cc:378–424` (formatters),
> `../conky/src/core.cc:1485–1493,1519,1546–1548` (registrations).
>
> Objects included: pure wall-clock time, uptime, and the duration-formatter.
> NOT included here: `user_names/user_number/user_terms/user_time/user_times`
> (Linux-only, guarded by `#if defined(__linux__)` at `core.cc:1549`; belong in a
> separate "users/system-info" group); `if_updatenr` (belongs in conditionals group).

| object | conky semantics (cite) | native macOS API | XRG ref | feasibility | priority | notes / decision |
|--------|------------------------|------------------|---------|-------------|----------|------------------|
| `time(format)` | Local time via `localtime()` + `strftime(format)`. `setlocale(LC_TIME, "")` is called for locale-aware names. Default format: `%F %T` (e.g. `2026-06-08 14:30:00`). (`variables.yaml:2327`; `timeinfo.cc:53–56,82–88`; `core.cc:1485–1487`) | Call `strftime(3)` directly from Swift via C-stdlib interop: `Date.now.timeIntervalSince1970` → `time_t` → `strftime()`. Equivalent `Foundation` path: `DateFormatter` with `locale = Locale.current`, but requires a strftime→ICU format-code converter — defer to v2. | none | 🟢 | P0 | **Recommendation**: use `strftime()` for v1 — exact format-code parity with zero conversion logic. DateFormatter locale integration is a v2 enhancement. |
| `utime(format)` | UTC time via `gmtime()` + `strftime(format)`. Same default format. (`variables.yaml:2492`; `timeinfo.cc:90–96`; `core.cc:1488–1490`) | Same `strftime()` path; pass `gmtime_r(&t, &tm)` instead of `localtime_r`. | none | 🟢 | P0 | Trivial variant of `time`. |
| `tztime(tz format)` | Time in named timezone. Conky manipulates TZ env var: `setenv("TZ", tz, 1)` + `tzset()` + `localtime()` + `strftime()`, then restores TZ. (`variables.yaml:2389`; `timeinfo.cc:58–80,98–123`; `core.cc:1491–1493`) | `Foundation.TimeZone(identifier: tz)` — IANA names (same as `/usr/share/zoneinfo`). Two paths: (a) thread-safe: `DateFormatter.timeZone = tz` (but needs strftime→ICU converter); (b) `setenv`/`tzset` clone matching Conky — works but is not thread-safe. **Preferred**: for v1 use the `setenv`/`tzset` approach (direct parity); for v2 switch to DateFormatter. | none | 🟢 | P0 | **Conky bug noted**: `oldTZ = getenv("TZ")` returns a pointer that `setenv` can invalidate — Conky's own comment acknowledges this (`timeinfo.cc:122`). Our Swift v1 can replicate it; v2 should use `Foundation.TimeZone`. TZ identifier namespace is identical (IANA). |
| `uptime` | System uptime, formatted as `Xd Xh Xm` (days > 0) or `Xh Xm Xs`. If `times_in_seconds=true`, emits raw seconds. (`variables.yaml:2474`; `darwin.mm:369–382`; `common.cc:378–399`; `core.cc:1548`) | `sysctl(CTL_KERN, KERN_BOOTTIME)` → `struct timeval boottime` → `time(NULL) - boottime.tv_sec`. This is wall-clock uptime including sleep — identical to Conky's darwin.mm implementation. Alternative: `ProcessInfo.processInfo.systemUptime` (excludes sleep time, not equivalent). | none | 🟢 | P0 | **Design decision**: use `sysctl(CTL_KERN, KERN_BOOTTIME)` for exact semantic parity. `ProcessInfo.systemUptime` is NOT equivalent — it uses `mach_absolute_time` which stops during sleep. Wall-clock uptime is what users expect from Conky. |
| `uptime_short` | Same data as `uptime`; shorter formatter: `Xd Xh` (days > 0), `Xh Xm` (hours > 0), else `Xm Xs`. (`variables.yaml:2476`; `common.cc:401–424`; `core.cc:1546–1547`) | Same `sysctl(CTL_KERN, KERN_BOOTTIME)` data source. Different format string only. | none | 🟢 | P0 | Share a single `UptimeDataSource` struct; `uptime` and `uptime_short` are two formatters on the same raw-seconds value. |
| `format_time(seconds format)` | Duration formatter. Takes a seconds value (from sub-object eval) and a quoted format string. Custom mini-language: `\w` weeks, `\d` days, `\h` hours, `\m` minutes, `\s` integer seconds, `\S<N>` decimal seconds to N places, `\(...)` hides enclosing text if the referenced unit is 0. **Only active when `times_in_seconds=true`** — otherwise logs an error. (`variables.yaml:677`; `timeinfo.cc:154–315`; `core.cc:1281–1284`) | Pure string processing — no platform API. Reimplement the `do_format_time` mini-language in Swift. Config dependency: `times_in_seconds` setting must be `true`. | none | 🟢 | P1 | Config interaction: `format_time` is a no-op/error unless `times_in_seconds = true`. The config parser must propagate this setting so the object can emit a useful error message at parse time rather than at render time. Implement the `\S` decimal precision and `\Sx` trim-trailing-zeros variants faithfully. |
| `updates` | Debug counter: how many times the engine has updated. (`core.cc:1519`) | Simple `Int` counter incremented on every `DesktopRenderer.update()` tick. | none | 🟢 | P3 | Debug/developer-facing only. Trivial to implement. |

### Subsystem design: `TimeDataSource`

```
TimeDataSource {
    // No polling: time is read inline on each render tick (no caching needed).
    // All three time objects call Foundation/libc at render time.
    func localTime(format: String) -> String    // time()
    func utcTime(format: String) -> String      // utime()
    func tzTime(tz: String, format: String) -> String  // tztime()
}

UptimeDataSource {
    // Called by update_uptime (every update_interval).
    // sysctl(CTL_KERN, KERN_BOOTTIME) → wall-clock seconds since boot.
    var seconds: Int
    func formatted() -> String          // uptime: "Xd Xh Xm" or "Xh Xm Xs"
    func formattedShort() -> String     // uptime_short: "Xd Xh" | "Xh Xm" | "Xm Xs"
}
```

**Implementation note — `strftime` from Swift**: Swift can call C standard library functions directly. `import Darwin` exposes `strftime`, `localtime_r`, `gmtime_r`, `time`, `setenv`, `tzset`. No bridging header needed. This is the v1 path for all three time-format objects.

**Locale note**: Conky calls `setlocale(LC_TIME, "")` before each `strftime` call to enable locale-aware month/day names. In Swift, the process locale is already set by Foundation. The `strftime` call will pick up the current locale automatically on macOS — no explicit `setlocale` call needed.

**No XRG reference**: XRG has no equivalent time-display objects; its UI uses Cocoa `NSDate`/`NSDateFormatter` natively. The `strftime`-via-C path is the correct parity strategy for v1.

### Summary for time & date group

- **Objects in group (upstream Conky)**: 7
- **Feasibility breakdown**: 7× 🟢
- **P0 objects** (skeleton): `time`, `utime`, `tztime`, `uptime`, `uptime_short`
- **P1 objects**: `format_time`
- **P3 objects**: `updates`
- **Out-of-scope for this group** (separate leads): `user_names/user_number/user_terms/user_time/user_times` (Linux-only; separate "users/system-info" group needed); `if_updatenr` (conditionals group)

---

## Group: Users & system-info

> Source entries: `../conky/doc/variables.yaml` lines cited per object. Object
> registrations: `../conky/src/core.cc` lines cited. Implementations:
> `../conky/src/common.cc:612–641` (uname-based objects),
> `../conky/src/data/user.cc:39–81` (uid/gid lookup),
> `../conky/src/data/users.cc:38–230` (session objects).

### System identity (uname-based)

All five use `uname(2)` → `struct utsname`, populated once at startup via
`update_uname()` in `common.cc:110–111`. `uname(2)` is POSIX and works
identically on macOS — the fields just carry Darwin values.

| object | conky semantics (cite) | native macOS API | XRG ref | feasibility | priority | notes / decision |
|--------|------------------------|------------------|---------|-------------|----------|------------------|
| `sysname` | `uname_s.sysname` — system name, e.g. "Linux" (`variables.yaml:2200`; `common.cc:639–641`; `core.cc:1484`) | `uname(2)` → `.sysname` field → "Darwin" on macOS | none | 🟢 | P0 | macOS users will see "Darwin" instead of "Linux" — faithful, not a bug. |
| `kernel` | `uname_s.release` — kernel version, e.g. "6.5.0-generic" (`variables.yaml:1156`; `common.cc:612–615`; `core.cc:1149`) | `uname(2)` → `.release` → "25.5.0" on macOS (the XNU kernel version) | none | 🟢 | P0 | Returns the Darwin kernel version string, e.g. "25.5.0". Correct macOS equivalent. |
| `machine` | `uname_s.machine` — CPU arch, e.g. "x86_64", "i686" (`variables.yaml:1272`; `common.cc:617–620`; `core.cc:1150`) | `uname(2)` → `.machine` → "arm64" (Apple Silicon) or "x86_64" (Intel) | none | 🟢 | P0 | Direct equivalent; macOS correctly identifies the running arch. |
| `nodename` | `uname_s.nodename` — FQDN hostname (`variables.yaml:1537`; `common.cc:622–625`; `core.cc:1285`) | `uname(2)` → `.nodename`; or `ProcessInfo.processInfo.hostName` (Foundation convenience) | none | 🟢 | P0 | Both sources are equivalent on macOS; prefer `ProcessInfo.processInfo.hostName` in Swift for KVO-style reactivity if hostname changes at runtime. |
| `nodename_short` | Truncate `nodename` at first '.' — same as `hostname -s` (`variables.yaml:1539`; `common.cc:627–637`; `core.cc:1286`) | Same as `nodename` + Swift `.components(separatedBy: ".").first!` | none | 🟢 | P0 | `ProcessInfo.processInfo.hostName.components(separatedBy: ".").first` is the Swift idiom. |

### App/build metadata (compile-time constants)

| object | conky semantics (cite) | native macOS API | XRG ref | feasibility | priority | notes / decision |
|--------|------------------------|------------------|---------|-------------|----------|------------------|
| `conky_version` | Compile-time `VERSION` string, embedded as a plain-text object literal — never updated (`variables.yaml:300`; `core.cc:841`: `obj_be_plain_text(obj, VERSION)`) | Embed app version constant in Swift (e.g. `let appVersion = "0.1.0"` in `AppInfo.swift`); rendered as a static string during TextTemplate evaluation | none | 🟢 | P1 | Version string is never polled — it is set once at build time. Our version scheme is independent of Conky's; a config author can display `${conky_version}` and get the Lahey version. |
| `conky_build_arch` | Compile-time `BUILD_ARCH` string (`variables.yaml:298`; `core.cc:842`: `obj_be_plain_text(obj, BUILD_ARCH)`) | Swift `#if arch(arm64) … #elseif arch(x86_64) … #endif` compile-time literal; or from Xcode build setting `$(ARCHS)` via a generated `BuildInfo.swift` | none | 🟢 | P3 | Debug/metadata only. Static string. |

### UID/GID lookup (POSIX)

| object | conky semantics (cite) | native macOS API | XRG ref | feasibility | priority | notes / decision |
|--------|------------------------|------------------|---------|-------------|----------|------------------|
| `uid_name(uid)` | `getpwuid(uid)` → `pw_name` field — maps a numeric uid to a username (`variables.yaml:2397`; `data/user.cc:39–59`; `core.cc:1384–1386`; no platform guard) | `getpwuid()` from `Darwin.POSIX.pwd` — POSIX, available on macOS without restriction | none | 🟢 | P2 | `uid` argument may itself be a nested object expression (e.g. `${uid_name ${pid_uid 1234}}`); the Swift evaluator must resolve the sub-expression first, then call `getpwuid()` with the resulting integer string. |
| `gid_name(gid)` | `getgrgid(gid)` → `gr_name` field — maps a numeric gid to a group name (`data/user.cc:61–81`; `core.cc:1385` via `print_gid_name`; no platform guard) | `getgrgid()` from `Darwin.POSIX.grp` — POSIX, available on macOS | none | 🟢 | P2 | Parallel to `uid_name`. |

### Active user session objects

Conky's implementation uses `setutent()`/`getutent()` from `<utmp.h>` which is
Linux-specific (`users.cc:32`: `#include <utmp.h>`). The entire `user_*` block
is guarded `#if defined(__linux__)` in `core.cc:1549–1572`. **However**, macOS
ships `<utmpx.h>` (POSIX.1-2001), present in the macOS 15.4 SDK at
`/Library/Developer/CommandLineTools/SDKs/MacOSX15.4.sdk/usr/include/utmpx.h`,
with identical semantics: `USER_PROCESS = 7`, `ut_name` (aliased `ut_user`),
`ut_line`, `ut_tv.tv_sec`. `getutxent()`/`getutxline()` are defined and
available without deprecation.

**Known caveat**: modern macOS (post-10.9) uses `launchd`-based login sessions
that may not write traditional `utmpx` records to `/var/run/utmpx` for GUI
sessions. Terminal.app and SSH sessions do write records; graphical-only
sessions may not. Implementations using `getutxent()` will work for terminal
users but return an empty set for pure GUI sessions.

| object | conky semantics (cite) | native macOS API | XRG ref | feasibility | priority | notes / decision |
|--------|------------------------|------------------|---------|-------------|----------|------------------|
| `user_names` | Space-separated list of `ut_name` for all `USER_PROCESS` utmp entries (`variables.yaml:2478`; `users.cc:38–48,202–206`; `core.cc:1550`: `#if defined(__linux__)`) | `getutxent()` loop → filter `ut_type == USER_PROCESS` → collect `ut_name` strings | none | 🟡 | P3 | macOS `utmpx.h` SDK-confirmed; reliable for terminal/SSH sessions. ⚠️ REQUIRES runtime test: verify `getutxent()` returns records in a macOS login session. |
| `user_number` | Count of `USER_PROCESS` entries (`variables.yaml:2480`; `users.cc:49–58,226–230`; `core.cc:1560`) | Same `getutxent()` scan → count `USER_PROCESS` entries | none | 🟡 | P3 | Same caveat as `user_names`. |
| `user_terms` | Space-separated list of `ut_line` (tty device names) for all `USER_PROCESS` entries (`variables.yaml:2482`; `users.cc:59–68,208–212`; `core.cc:1558`) | `getutxent()` loop → collect `ut_line` field | none | 🟡 | P3 | `ut_line` on macOS is the short tty name, e.g. "ttys001". Same caveat as `user_names`. |
| `user_times` | Space-separated session durations for each logged-in user, formatted via `format_seconds()` (`variables.yaml:2490`; `users.cc:70–87,214–218`; `core.cc:1552`) | `getutxent()` loop → `ut_tv.tv_sec` login timestamp → `Date.now() − loginTime` → format as "Xd Xh Xm Xs" | none | 🟡 | P3 | `ut_xtime` alias (`ut_tv.tv_sec`) confirmed in macOS `utmpx.h:118`. Duration formatting mirrors `format_seconds()` from `common.cc`. |
| `user_time(tty)` | Duration logged in for a specific tty, given as argument (`variables.yaml:2484`; `users.cc:88–108,220–224`; `core.cc:1554–1556`) | `getutxline()` — look up `utmpx` record by tty name; compute elapsed time from `ut_tv.tv_sec` | none | 🟡 | P3 | `getutxline()` is available in macOS `utmpx.h:166`. Tty name must be passed as argument (e.g. `${user_time ttys001}`). |

### DragonFly-only (drop)

| object | conky semantics (cite) | native macOS API | XRG ref | feasibility | priority | notes / decision |
|--------|------------------------|------------------|---------|-------------|----------|------------------|
| `version` | "Git version number. DragonFly only." (`variables.yaml:2506`; `core.cc:1152`: `#if defined(__DragonFly__)`) | No equivalent; DragonFly-specific. Drop. | none | 🔴 | — | No macOS path; not worth stubbing. |

### Subsystem design: `SystemInfoDataSource` + `UserSessionDataSource`

```swift
// SystemInfoDataSource — initialized once at app startup; fields are immutable.
struct SystemInfoDataSource {
    let sysname: String    // uname().sysname  → "Darwin"
    let kernel: String     // uname().release  → "25.5.0"
    let machine: String    // uname().machine  → "arm64" | "x86_64"
    let nodename: String   // ProcessInfo.processInfo.hostName (FQDN)
    let nodeShort: String  // nodename.components(separatedBy: ".").first!

    // Compile-time constants (generated by build):
    static let appVersion: String = "0.1.0"   // conky_version
    static let buildArch: String = {          // conky_build_arch
        #if arch(arm64) "arm64"
        #elseif arch(x86_64) "x86_64"
        #else "unknown" #endif
    }()
}

// UserSessionDataSource — refreshed every update_interval.
// Uses getutxent() from utmpx.h (Darwin SDK, confirmed in MacOSX15.4.sdk).
struct UserSessionDataSource {
    var names: [String]         // user_names / user_number
    var terms: [String]         // user_terms
    var loginTimes: [timeval]   // for user_times; keyed parallel to names/terms

    func sessionDuration(for tty: String) -> TimeInterval? // user_time(tty) via getutxline()
}
// uid_name / gid_name: inline POSIX calls at render time (no caching needed).
// getpwuid() / getgrgid() are fast (<1 µs) and idempotent.
```

**Implementation note — uname in Swift**: `import Darwin` exposes `uname(_:)`
directly. Reading the C fixed-size char array fields from Swift:
```swift
var u = utsname(); uname(&u)
let kernel = withUnsafeBytes(of: &u.release) {
    String(cString: $0.baseAddress!.assumingMemoryBound(to: CChar.self))
}
```

**⚠️ REQUIRES OPERATOR ACTION** — `getutxent()` macOS runtime test: run the
following Swift snippet in both a Terminal.app session and via SSH, and confirm
whether `USER_PROCESS` records appear. If the database is always empty in modern
macOS sessions, downgrade `user_*` objects from 🟡 P3 to 🔴 (drop for v1):
```swift
import Darwin
setutxent()
while let u = getutxent() {
    print(u.pointee.ut_type, String(cString: &u.pointee.ut_user.0))
}
endutxent()
```

### Summary for users & system-info group

- **Objects in group (upstream Conky)**: 15 (`sysname`, `kernel`, `machine`, `nodename`, `nodename_short`, `conky_version`, `conky_build_arch`, `uid_name`, `gid_name`, `user_names`, `user_number`, `user_terms`, `user_time`, `user_times`, `version`)
- **Feasibility breakdown**: 9× 🟢 · 5× 🟡 (utmpx session objects, pending runtime test) · 1× 🔴 (`version` DragonFly-only)
- **P0 objects**: `sysname`, `kernel`, `machine`, `nodename`, `nodename_short`
- **P1 objects**: `conky_version`
- **P2 objects**: `uid_name`, `gid_name`
- **P3 objects**: `conky_build_arch`; five `user_*` objects (🟡 pending `getutxent()` runtime test)
- **Dropped**: `version` (DragonFly BSD only)

---

## Group: Exec & Lua

Sources: `variables.yaml` (entries: exec, execi, execbar, execibar, execgauge, execigauge, execgraph, execigraph, execp, execpi, texeci, texecpi, lua, lua_bar, lua_gauge, lua_graph, lua_parse); `src/data/exec.h`; `src/data/exec.cc`; `src/lua/llua.h`; `src/lua/llua.cc`; `core.cc:919–1001,1815–1869`.

### Exec objects (subprocess-backed)

All exec objects share a single process-running primitive via POSIX `fork()`+`execl("/bin/sh","-c",cmd)` (`exec.cc:130`). The Swift equivalent is `Foundation.Process`, which wraps `posix_spawn` on macOS and provides async stdout capture. All 12 exec objects are 🟢 — purely POSIX, no Linux-specific syscalls.

The objects differ on three axes:
1. **Interval**: no interval → run every update cycle; `execi`/`execi*` → run at custom interval (but no shorter than `update_interval`; enforced via `lround(ed->interval / active_update_interval())` — `exec.cc:329–330`).
2. **Thread**: `texeci`/`texecpi` set `obj->thread = true` (`core.cc:991–992`), causing the callback to run in a background thread so it doesn't block the display loop. In Swift: `async Task { }` achieves the same.
3. **Output rendering**: plain string, bar/gauge/graph (0–100 float), or recursive template re-evaluation (execp/execpi/texecpi).

| object | conky semantics (cite) | native macOS API | XRG ref | feasibility | priority | notes / decision |
|--------|------------------------|------------------|---------|-------------|----------|------------------|
| `exec(cmd)` | Run `/bin/sh -c cmd` synchronously each update; display stdout with trailing `\n` stripped (`variables.yaml:exec`; `exec.cc:150–171` `exec_cb::work()`, `exec.cc:345–348` `print_exec`; `core.cc:919–925`) | `Foundation.Process` + `Pipe`; run synchronously relative to `update_interval` timer | none | 🟢 | P1 | Direct POSIX translation. Trailing-newline strip is required (`exec.cc:167`). `Foundation.Process` uses `posix_spawn` under the hood on macOS — lighter than a full `fork()`. |
| `execi(interval, cmd)` | Like `exec` but with a per-object interval; interval must be ≥ `update_interval` (`variables.yaml:execi`; `exec.cc:269–313` `scan_exec_arg` with `exec_flag::interval`; `core.cc:926–932`) | Same `Foundation.Process`; schedule via a per-object `DispatchSourceTimer` or async `Task.sleep` | none | 🟢 | P1 | Period computed as `max(1, round(execi_interval / update_interval))` update cycles (`exec.cc:329–330`). The Swift `DataSourceScheduler` can reuse this formula. |
| `execbar([h],[w], cmd)` | Run cmd; parse first whitespace-delimited token as a `Double` in `[0,100]`; render as horizontal bar (`variables.yaml:execbar`; `exec.cc:202–218` `get_barnum()`; `core.cc:947–952`) | Same process; `get_barnum` equivalent is `Double(output.split(separator:" ").first ?? "")?.clamped(to:0...100)` | none | 🟢 | P1 | Bar rendering reuses `BarRenderer` (same as `cpubar`). `execbar` vs `execibar` differ only in interval parameter (same `get_barnum` path). |
| `execibar(interval, [h],[w], cmd)` | Like `execbar` with per-object interval (`variables.yaml:execibar`; `core.cc:953–958`) | Same as `execbar` | none | 🟢 | P1 | See `execbar` note. |
| `execgauge([h],[w], cmd)` | Run cmd; parse 0-100 float; render as round gauge (`variables.yaml:execgauge`; `core.cc:960–965`, uses `execbarval` callback = `exec.cc:357–362`) | Same process + `get_barnum`; render via `GaugeRenderer` (same as `cpugauge`) | none | 🟢 | P2 | Shares `execbarval` implementation with bar variant. |
| `execigauge(interval, [h],[w], cmd)` | Like `execgauge` with per-object interval (`variables.yaml:execigauge`; `core.cc:966–972`) | Same as `execgauge` | none | 🟢 | P2 | See `execgauge` note. |
| `execgraph(cmd, [h],[w], [c1] [c2] [scale] [-t/-l])` | Run cmd; parse 0-100 float; feed scrolling history graph (`variables.yaml:execgraph`; `exec.cc:296–307` graph arg parsing; `core.cc:973–979`, uses `execbarval` callback) | Same process + `get_barnum`; render via `GraphRenderer` (same as `cpugraph`) | none | 🟢 | P2 | Graph options (`-t` temperature gradient, `-l` logarithmic scale) are already part of `scan_graph` / `GraphRenderer` spec — shared with `cpugraph`. |
| `execigraph(interval, cmd, ...)` | Like `execgraph` with per-object interval (`variables.yaml:execigraph`; `core.cc:980–986`) | Same as `execgraph` | none | 🟢 | P2 | See `execgraph` note. |
| `execp(cmd)` | Like `exec` but output is recursively parsed as a Conky template (`variables.yaml:execp`; `exec.cc:230–256` `fill_p()` with `obj->parse = true`; `core.cc:933–939`) | Same `Foundation.Process`; after collecting stdout, call `TextTemplate.evaluate(string:context:)` recursively on the result | none | 🟢 | P2 | **Recursive evaluation risk**: infinite loop if script echoes `${execp ...}`. Add a re-entrancy depth guard (max 10, same as `eval`). `fill_p()` caches a hash of the last output (`exec.cc:233–248`) to avoid re-parsing identical output — worth replicating in Swift to keep idle CPU low when the script output doesn't change. |
| `execpi(interval, cmd)` | Like `execp` with per-object interval (`variables.yaml:execpi`; `core.cc:940–946`) | Same as `execp` | none | 🟢 | P2 | See `execp` note. |
| `texeci(interval, cmd)` | Like `execi` but command runs in a background thread; display loop is never blocked (`variables.yaml:texeci`; `core.cc:988–994`: `obj->thread = true`; `exec.cc:325–336` `register_exec` checks `!obj->thread` to set `wait` flag) | `Foundation.Process` launched inside a Swift `async Task`; result stored in an actor-isolated field; main rendering loop reads cached value | none | 🟢 | P2 | Key use case: slow scripts (5+ second exec time). In Swift: `Task.detached { await datasource.run() }` with an actor isolating the result. The interval must be > script runtime to avoid overlapping runs — same constraint documented in `variables.yaml:texeci`. |
| `texecpi(interval, cmd)` | Like `texeci` but output is recursively parsed as a Conky template (`variables.yaml:texecpi`; `core.cc:995–1001`) | Same as `texeci`; parse result via `TextTemplate.evaluate` after Task completes | none | 🟢 | P2 | Same re-entrancy depth guard as `execp`. |

### Lua objects (ADR-0002 gated)

All five Lua objects call into an embedded Lua 5.4 VM (`lua_L` global state initialized via `luaL_newstate()` + `luaL_openlibs()` — `llua.cc:206–209`). The naming convention is mandatory: `${lua foo arg}` calls Lua function `conky_foo(arg)` — if the name lacks the `conky_` prefix, it is prepended (`llua.cc:413–418`; `LUAPREFIX = "conky_"` from `llua.h:40`).

**ADR-0002 dependency**: The Lua-subset parser (v1) handles static config files but does NOT embed a Lua VM — it cannot execute `${lua ...}` objects. These objects require v2 (Lua 5.4 embedded via Swift package dependency on `lua` or a system `liblua.a`). Feasibility is 🟡 until ADR-0002 is decided and the embedding strategy is chosen.

| object | conky semantics (cite) | native macOS API | XRG ref | feasibility | priority | notes / decision |
|--------|------------------------|------------------|---------|-------------|----------|------------------|
| `lua(fn, ...)` | Call `conky_fn(...)` in the Lua VM; print the returned string (`variables.yaml:lua`; `llua.cc:786–792` `print_lua`; `llua.cc:402–437` `llua_do_call` with `retc=1`; `core.cc:1815–1819`) | Embedded Lua 5.4 VM (via `liblua`); call via `lua_pcall(L,argc,1,0)` and retrieve result with `lua_tostring` | none | 🟡 | P2 | ADR-0002 v2 prerequisite. Swift bridging strategy: create a `LuaRuntime` actor wrapping `lua_State *`; expose `callFunction(name:args:[String]) throws -> String`. The `conky_` prefix rule must be preserved exactly. |
| `lua_parse(fn, ...)` | Call `conky_fn(...)`; recursively evaluate the returned string as a Conky template (`variables.yaml:lua_parse`; `llua.cc:794–801` `print_lua_parse` calls `evaluate(str,p,p_max_size)`; `core.cc:1820–1825`) | Same `LuaRuntime` actor; pass result through `TextTemplate.evaluate` | none | 🟡 | P2 | Same re-entrancy depth guard as `execp`. ADR-0002 v2 prerequisite. |
| `lua_bar([h,w], fn, ...)` | Call `conky_fn(...)`; expect numeric 0–100 return; render as bar (`variables.yaml:lua_bar`; `llua.cc:803–806` `lua_barval`; `core.cc:1826–1837`) | `LuaRuntime.callNumber(name:args:)`; render via `BarRenderer` | none | 🟡 | P2 | `lua_barval` calls `llua_getnumber` which uses `lua_tonumber` to coerce the top stack value (`llua.cc:803–806`). ADR-0002 v2 prerequisite. |
| `lua_gauge([h,w], fn, ...)` | Call `conky_fn(...)`; expect numeric 0–100; render as gauge (`variables.yaml:lua_gauge`; `core.cc:1857–1869`, same `lua_barval` callback) | Same `LuaRuntime.callNumber`; render via `GaugeRenderer` | none | 🟡 | P2 | ADR-0002 v2 prerequisite. |
| `lua_graph(fn, [h],[w], [c1] [c2] [scale] [-t/-l])` | Call `conky_fn()`; expect numeric 0–100; feed scrolling graph (`variables.yaml:lua_graph`; `core.cc:1839–1856`, `lua_barval` callback) | Same `LuaRuntime.callNumber`; render via `GraphRenderer` | none | 🟡 | P2 | Graph options shared with `execgraph`/`cpugraph`. ADR-0002 v2 prerequisite. |

### Subsystem design: `ExecDataSource` + `LuaRuntime`

```swift
// ExecDataSource — one actor per exec/execi/texeci object instance.
// Foundation.Process is POSIX-equivalent to Conky's pid_popen() (exec.cc:88-137).
actor ExecDataSource {
    let command: String
    let interval: TimeInterval   // 0 = every update cycle; execi sets this
    let threaded: Bool           // texeci = true → non-blocking Task
    
    private(set) var lastOutput: String = ""
    private(set) var lastOutputHash: Int = 0  // for execp hash cache (exec.cc:233)

    func run() async {
        let p = Process(); let pipe = Pipe()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", command]
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice
        try? p.run(); p.waitUntilExit()
        var out = String(data: pipe.fileHandleForReading.readDataToEndOfFile(),
                         encoding: .utf8) ?? ""
        if out.hasSuffix("\n") { out.removeLast() }  // exec.cc:167
        lastOutput = out
        lastOutputHash = out.hashValue
    }
    
    // barValue: parses first whitespace token as Double clamped to 0–100.
    // Mirrors exec.cc:202-218 get_barnum().
    func barValue() -> Double {
        guard let v = Double(lastOutput.split(separator: " ").first ?? ""),
              v >= 0, v <= 100 else { return 0 }
        return v
    }
}

// LuaRuntime — singleton actor wrapping the Lua 5.4 state.
// ADR-0002 v2 prerequisite. Not instantiated in v1.
// Mirrors llua.cc:72 (lua_L), llua.cc:206-209 (luaL_newstate + luaL_openlibs).
actor LuaRuntime {
    // LUAPREFIX = "conky_" (llua.h:40); prepend if absent (llua.cc:413-418)
    func callString(name: String, args: [String]) throws -> String { ... }
    func callNumber(name: String, args: [String]) throws -> Double { ... }
    func loadScript(at path: String) throws { ... }  // mirrors llua.cc:351 luaL_dofile
}
```

**Implementation note — `execp` output caching**: Conky hashes the process output (`exec.cc:233–248`) and only re-parses the template sub-object when the output changes. This avoids O(n) re-parsing work on every display cycle when the script output is stable. The Swift equivalent should store `lastOutputHash: Int` and skip `TextTemplate.evaluate` when the hash matches.

**Implementation note — `texeci` non-blocking**: For slow scripts, `texeci` prevents display stalls by running the command in a background thread. In Swift, launching `Task.detached { await datasource.run() }` each interval achieves the same. The actor isolation ensures `lastOutput` is only read after the task writes it — no explicit mutex needed.

### Summary for exec & lua group

- **Objects in group**: 17 (`exec`, `execi`, `execbar`, `execibar`, `execgauge`, `execigauge`, `execgraph`, `execigraph`, `execp`, `execpi`, `texeci`, `texecpi`, `lua`, `lua_parse`, `lua_bar`, `lua_gauge`, `lua_graph`)
- **Feasibility breakdown**: 12× 🟢 (all exec objects — pure POSIX) · 5× 🟡 (all lua objects — ADR-0002 v2 gated)
- **P1 objects**: `exec`, `execi`, `execbar`, `execibar`
- **P2 objects**: remaining exec objects (`execgauge`, `execigauge`, `execgraph`, `execigraph`, `execp`, `execpi`, `texeci`, `texecpi`); all 5 lua objects (🟡)
- **Dropped**: none
- **Key architectural output**: `ExecDataSource` actor (one per object instance, intervals managed by `DataSourceScheduler`); `LuaRuntime` singleton actor (v2 only, ADR-0002 prerequisite); execp/texecpi/lua_parse share recursive `TextTemplate.evaluate` path with depth guard.

---

## Group: Conditionals

Sources: `variables.yaml` (entries: `else`, `endif`, `if_empty`, `if_existing`, `if_gw`, `if_match`, `if_mixer_mute`, `if_mounted`, `if_mpd_playing`, `if_pa_sink_muted`, `if_pa_source_muted`, `if_pa_source_running`, `if_running`, `if_smapi_bat_installed`, `if_up`, `if_updatenr`, `if_xmms2_connected`); `src/content/text_object.cc:90–181` (ifblock stack + `push_ifblock`); `src/core.cc:389–405,676–678,854–860,1107–1147,1271,1520–1528,1564–1566,1596–1599`; `src/common.cc:713–761`; `src/content/algebra.cc:42–258`; `src/data/network/net_stat.cc:529–570` (`interface_up`); `src/data/os/darwin.mm:395–411` (`check_mount`).

### Parse-time architecture — collapsing IF/ELSE/ENDIF into a tree

Conky builds a **flat linked list** of `text_object` nodes at parse time, then uses a stack (`push_ifblock` — `text_object.cc:120–158`) to wire `ifblock_next` jump-pointers so the evaluator can skip false branches at runtime:

- `IF` node: `ifblock_next` → the `ELSE` node (or `ENDIF` if no else).
- `ELSE` node: `ifblock_next` → `ENDIF`. `callbacks.iftest = gen_false_iftest` — always returns false, so on execution it always jumps to `ENDIF`.
- `ENDIF` node: no-op (`gen_print_nothing`).

The Swift `TemplateNode` tree already uses a structured `conditional(test:thenBranch:elseBranch:)` case (PLAN.md §2.1). The parser must therefore **consume and collapse** the flat IF/ELSE/ENDIF pattern into the tree at parse time — `else` and `endif` markers are resolved during parsing, not at evaluation time. A parse-time stack (identical to `push_ifblock`) achieves this. Neither `else` nor `endif` appear as nodes in the final `[TemplateNode]` tree.

### Core conditional objects (pure engine or POSIX — macOS native)

| object | conky semantics (cite) | native macOS API | XRG ref | feasibility | priority | notes / decision |
|--------|------------------------|------------------|---------|-------------|----------|------------------|
| `else` | Unconditional jump to `endif`; marks the false branch start. `callbacks.iftest = gen_false_iftest` (always 0) (`core.cc:854–855`). | Pure engine — consumed at parse time; no Swift node emitted. | none | 🟢 | P0 | The parse-time stack (`push_ifblock` equivalent) uses ELSE to close the THEN branch and open the ELSE branch of the `conditional` node. |
| `endif` | Sentinel closing a conditional block. No-op at runtime (`core.cc:856–857`, `gen_print_nothing`). | Pure engine — consumed at parse time. | none | 🟢 | P0 | Closes the top of the parse-time ifblock stack, finalising the `elseBranch` of the enclosing `conditional` node. |
| `if_empty(var)` | True if evaluating `var` as a Conky template produces an empty string. `obj->sub` is a parsed sub-template; `common.cc:713–721`: `generate_text_internal(obj->sub, …)` → `strlen == 0`. | Recursive `TextTemplate.evaluate(subTemplate, data:)` → `String.isEmpty`. | none | 🟢 | P0 | `test()` must accept `DataContext` and call `TextTemplate.evaluate` recursively — the `ConkyConditional.test(data:)` protocol signature already handles this (PLAN.md §2.1). Depth guard applies (max 10 nesting). |
| `if_match(expr)` | True if the boolean expression `LHS op RHS` evaluates to true. LHS and RHS are each parsed as sub-templates then compared as string, long, or double (`variables.yaml:if_match`; `algebra.cc:180–258`; operators: `==`, `!=`, `<`, `>`, `<=`, `>=`). | Same recursive `TextTemplate.evaluate`; compare via Swift `Double.init`, `Int.init`, or `String` per `get_arg_type` logic (`algebra.cc:122–150`). | none | 🟢 | P0 | `get_arg_type` classifies an operand as `ARG_LONG` (all digits), `ARG_DOUBLE` (digits + single `.`/`,`), or `ARG_STRING` (double-quoted). Strings are compared via `strcmp` ordering — Swift `String` comparison matches. `ARG_BAD` → log error and return false. |
| `if_existing(file [string])` | True if `file` exists (`access(2)` F_OK); if optional `string` given, also true only if file contains that string (`common.cc:743–756`). | `FileManager.default.fileExists(atPath:)` + `String(contentsOf:encoding:).contains(string)`. | none | 🟢 | P1 | The optional string parameter is split from the filename at the first space (`common.cc:747`). Foundation's `String(contentsOf:)` is acceptable for small files; add a file-size guard to avoid accidentally reading a large binary. |
| `if_mounted(mountpoint)` | True if the given path is a mount point. Uses `getmntinfo(2)` scanning `f_mntonname` (`darwin.mm:395–411`). Already implemented on Darwin. | `getmntinfo(2)` → scan `statfs.f_mntonname` for an exact match. Swift: `import Darwin`; `var mounts: UnsafeMutablePointer<statfs>? = nil; getmntinfo(&mounts, MNT_NOWAIT)`. | none | 🟢 | P1 | Darwin implementation is confirmed existing at `darwin.mm:395–411` — the Swift port is a direct translation. Use `MNT_NOWAIT` (non-blocking) rather than `MNT_WAIT`. |
| `if_running(process)` | True if a process with the given name is currently running (`variables.yaml:if_running`; `common.cc:758–761` → `top.cc:144–146` `is_process_running` → `get_process_by_name` which scans the top process table). On macOS, the process table is populated by `bsdcommon.cc` via `proc_listallpids` + `proc_pidpath`. | `proc_listallpids(nil, 0)` + `proc_name(pid, buf, size)` from `libproc.h`; or reuse `TopProcessDataSource.shared.processes` to avoid a double scan. | none | 🟢 | P1 | The argument may be a full command line with args or just a process name (`variables.yaml:if_running` example: `${if_running conky -u 5}` or `${if_running conky}`). Conky matches by name-prefix scan of the process argv[0] (`top.cc:117–143`). Swift implementation: `proc_name()` for simple names; `proc_pidpath()` for full-path matching. Share the `TopProcessDataSource` scan to avoid a redundant `proc_listallpids` call each update cycle. |
| `if_up(interface)` | True if named network interface exists and has `IFF_UP` set. Uses `ioctl(SIOCGIFFLAGS)` — macOS path confirmed at `net_stat.cc:536–555`. | `ioctl(SIOCGIFFLAGS)` on `PF_INET` socket. Swift: `import Darwin`; create socket, `ifreq`, call ioctl, check `IFF_UP`. | none | 🟢 | P1 | macOS `#if defined(__APPLE__)` guard at `net_stat.cc:536` uses `PF_INET` without `SOCK_CLOEXEC` — same approach in Swift. Alternatively `getifaddrs()` (already used by `NetworkDataSource`) is cleaner: scan for name match + check `IFF_UP` flag on `ifa_flags`. |
| `if_updatenr(N)` | True on every Nth update cycle; counter resets at N (`variables.yaml:if_updatenr`; `core.cc:1520–1528`; counter stored in `obj->data.i`). | Pure engine: `DataSourceScheduler` maintains a global update counter; `test()` returns `(updateCount % N == 0)`. | none | 🟢 | P2 | Conky resets the counter modulo the maximum `if_updatenr` value seen across all objects (`conky.cc` update loop). Simpler approach: use `abs(updateCount) % N == (N-1)` for each object independently — same visible behavior unless two `if_updatenr` objects with different N are intended to share a counter. V1 may use per-object counters; document the difference. |

### Conditionals requiring macOS-native reimplementation (🟡)

| object | conky semantics (cite) | native macOS API | XRG ref | feasibility | priority | notes / decision |
|--------|------------------------|------------------|---------|-------------|----------|------------------|
| `if_gw` | True if at least one default gateway is configured (`variables.yaml:if_gw`; `core.cc:1564–1566`; `update_gateway_info` is Linux-only — `src/data/os/linux.h:36`; no darwin.mm implementation). | `SystemConfiguration`: `SCDynamicStoreCreate` + `SCDynamicStoreCopyValue(store, "State:/Network/Global/IPv4")` returns a `CFDictionary` with `"Router"` key when a default gateway exists. Alternatively `getifaddrs()` route-flag scan. | none | 🟡 | P2 | Conky's `update_gateway_info` is inside `linux.h` — no Darwin stub. The macOS `SystemConfiguration` approach is the cleanest: a non-nil `"Router"` value in the IPv4 global state dict means a default gateway is present. The `SCDynamicStore` read is inexpensive enough to do on every update cycle. |
| `if_mixer_mute` | True if the named ALSA mixer channel is muted (`variables.yaml:if_mixer_mute`; `core.cc:1271`; ALSA `ioctl`-based, Linux-only). | CoreAudio: `AudioObjectGetPropertyData(defaultOutputDevice, kAudioDevicePropertyMute, ...)` returns `UInt32` (0 = unmuted, 1 = muted). | none | 🟡 | P3 | No existing Conky macOS implementation. CoreAudio `AudioUnit` / `AudioObject` API is macOS-native. The Conky object takes a mixer-name argument (`parse_mixer_arg`) — on macOS this would map to a device name or default output device. V1 can implement only the default-output-device mute check; document the limitation. `AVAudioSession` is iOS-only; use CoreAudio directly. |

### Conditionals dropped (Linux/daemon-specific — 🔴)

| object | reason for drop | notes |
|--------|----------------|-------|
| `if_mpd_playing` | MPD daemon TCP protocol; no macOS system equivalent (`variables.yaml:if_mpd_playing`; `core.cc:1662`) | Could be reimplemented as a cross-platform MPD TCP client in v3, but not macOS-native. Drop. |
| `if_pa_sink_muted` | PulseAudio API Linux-only (`variables.yaml:if_pa_sink_muted`; `core.cc:2007`) | No macOS equivalent. Drop. |
| `if_pa_source_muted` | PulseAudio API Linux-only (`variables.yaml:if_pa_source_muted`; `core.cc:2040`) | No macOS equivalent. Drop. |
| `if_pa_source_running` | PulseAudio API Linux-only (`variables.yaml:if_pa_source_running`; `core.cc:2036`) | No macOS equivalent. Drop. |
| `if_smapi_bat_installed` | IBM ThinkPad SMAPI Linux kernel module (`variables.yaml:if_smapi_bat_installed`; `core.cc:1596–1599`) | Hardware-specific. Drop. |
| `if_xmms2_connected` | XMMS2 player daemon IPC Linux-only (`variables.yaml:if_xmms2_connected`; `core.cc:1763`) | No macOS native equivalent. Drop. |

### Summary for conditionals group

- **Objects in group**: 17 (`else`, `endif`, `if_empty`, `if_existing`, `if_gw`, `if_match`, `if_mixer_mute`, `if_mounted`, `if_mpd_playing`, `if_pa_sink_muted`, `if_pa_source_muted`, `if_pa_source_running`, `if_running`, `if_smapi_bat_installed`, `if_up`, `if_updatenr`, `if_xmms2_connected`)
- **Feasibility breakdown**: 9× 🟢 · 2× 🟡 · 6× 🔴
- **P0 objects** (pure engine, blocking): `else`, `endif`, `if_empty`, `if_match`
- **P1 objects** (POSIX/macOS-native, high usage): `if_existing`, `if_mounted`, `if_running`, `if_up`
- **P2 objects**: `if_updatenr`, `if_gw`
- **P3 objects**: `if_mixer_mute`
- **Dropped** (6): `if_mpd_playing`, `if_pa_sink_muted`, `if_pa_source_muted`, `if_pa_source_running`, `if_smapi_bat_installed`, `if_xmms2_connected`
- **Key architectural output**: `else`/`endif` are parse-time markers consumed by a `push_ifblock`-equivalent stack; they produce no `TemplateNode`. `if_empty` and `if_match` require `TextTemplate.evaluate` to be callable recursively from within `ConkyConditional.test(data:)`. `if_running` should reuse `TopProcessDataSource` process table to avoid double scanning.

---

## Group: pid_* and cmdline_to_pid

> Sources: `../conky/doc/variables.yaml` (entries cmdline_to_pid, pid_chroot through pid_write);
> `../conky/src/data/proc.cc` (all print_pid_* implementations — 100% Linux `/proc/<pid>/`-based);
> `../conky/src/core.cc:1287–1422` (object registrations — all use `END OBJ_ARG` with `obj->sub` for nested PID expression).
>
> **Key architectural fact**: every pid_* object stores the PID argument as a `obj->sub` nested text object,
> evaluated via `generate_text_internal(obj->sub)` at runtime — enabling dynamic PID expressions such as
> `${pid_uid ${cmdline_to_pid firefox}}`. Swift must preserve this: `PIDObject` holds a `TemplateNode` for
> the PID sub-expression, evaluated each update cycle.
>
> **macOS API foundation** (`libproc.h`, available since macOS 10.5):
> - `proc_pidinfo(pid, PROC_PIDTASKALLINFO, 0, &info, sizeof(info))` → `struct proc_taskallinfo`:
>   - `pbsd.pbi_ppid` (parent PID), `pbsd.pbi_ruid`/`pbi_uid`/`pbi_svuid` (real/effective/saved UID),
>   - `pbsd.pbi_rgid`/`pbi_gid`/`pbi_svgid` (real/effective/saved GID),
>   - `pbsd.pbi_nice` (nice value), `pbsd.pbi_status` (process state 1-5),
>   - `ptinfo.pti_virtual_size`, `ptinfo.pti_resident_size`, `ptinfo.pti_threadcount`,
>   - `ptinfo.pti_total_user` / `pti_total_system` (CPU time in nanoseconds)
> - `proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &vpinfo, sizeof(vpinfo))` → `pvi_cdir.vip_path` (cwd), `pvi_rdir.vip_path` (chroot)
> - `proc_pidpath(pid, buf, PROC_PIDPATHINFO_MAXSIZE)` → executable path
> - `proc_pidinfo(pid, PROC_PIDLISTTHREADS, 0, tids, size)` → array of `uint64_t` thread IDs
> - `proc_pidinfo(pid, PROC_PIDLISTFDS, 0, fds, size)` + `proc_pidfdinfo(pid, fd, PROC_PIDFDVNODEPATHINFO, ...)` → open file paths
> - `sysctl({CTL_KERN, KERN_PROCARGS2, pid})` → argc (int) + argv[] (null-sep) + env[] (null-sep) — used for cmdline and environ
> - `proc_pid_rusage(pid, RUSAGE_INFO_V4, (rusage_info_t *)&ri)` → `ri_diskio_bytesread`/`ri_diskio_byteswritten` (macOS 10.9+)

### Process discovery

| object | conky semantics (cite) | native macOS API | XRG ref | feasibility | priority | notes / decision |
|--------|------------------------|------------------|---------|-------------|----------|------------------|
| `cmdline_to_pid(string)` | PID of first process whose command line contains the given string. Scans `/proc/` dir for numeric entries, reads each `/proc/<n>/cmdline`, returns the first matching PID (`variables.yaml:cmdline_to_pid`; `proc.cc:535–577`) | `proc_listallpids(NULL, 0)` for count → `proc_listallpids(buf, size)` for PID array; per-PID: `sysctl({CTL_KERN, KERN_PROCARGS2, pid})` to get cmdline, search for substring | none | 🟢 | P1 | `proc_listallpids` is the macOS equivalent of iterating `/proc/`. `KERN_PROCARGS2` gives argv with null-separator (after a leading `int argc`). Scan all PIDs each update — O(n) where n ≈ 300 typical processes; acceptable at 1–3 Hz update rate. |

### Per-PID basic info (single `proc_pidinfo(PROC_PIDTASKALLINFO)` call per PID)

| object | conky semantics (cite) | native macOS API | XRG ref | feasibility | priority | notes / decision |
|--------|------------------------|------------------|---------|-------------|----------|------------------|
| `pid_parent(pid)` | Parent PID (`variables.yaml:pid_parent`; `proc.cc:368–393` reads `/proc/<pid>/status` `PPid:`) | `proc_pidinfo(PROC_PIDTASKALLINFO)` → `pbsd.pbi_ppid` | none | 🟢 | P1 | Direct field; no additional syscall beyond TASKALLINFO. |
| `pid_uid(pid)` | Real UID (`variables.yaml:pid_uid`; `proc.cc:717–840` `Uid:` field col 1 = real) | `PROC_PIDTASKALLINFO` → `pbsd.pbi_ruid` | none | 🟢 | P1 | `pbi_ruid` = real user ID; `pbi_uid` = effective. |
| `pid_euid(pid)` | Effective UID (`variables.yaml:pid_euid`; `proc.cc:717–840` `Uid:` field col 2) | `PROC_PIDTASKALLINFO` → `pbsd.pbi_uid` | none | 🟢 | P2 | On macOS `pbi_uid` stores the effective UID. |
| `pid_suid(pid)` | Saved set-UID (`variables.yaml:pid_suid`; `proc.cc:717–840` `Uid:` field col 3) | `PROC_PIDTASKALLINFO` → `pbsd.pbi_svuid` | none | 🟢 | P2 | Direct field. |
| `pid_gid(pid)` | Real GID (`variables.yaml:pid_gid`; `proc.cc:717–840` `Gid:` field col 1) | `PROC_PIDTASKALLINFO` → `pbsd.pbi_rgid` | none | 🟢 | P1 | Direct field. |
| `pid_egid(pid)` | Effective GID (`variables.yaml:pid_egid`; `proc.cc:717–840` `Gid:` field col 2) | `PROC_PIDTASKALLINFO` → `pbsd.pbi_gid` | none | 🟢 | P2 | Direct field. |
| `pid_sgid(pid)` | Saved set-GID (`variables.yaml:pid_sgid`; `proc.cc:717–840` `Gid:` field col 3) | `PROC_PIDTASKALLINFO` → `pbsd.pbi_svgid` | none | 🟢 | P2 | Direct field. |
| `pid_nice(pid)` | Nice value (`variables.yaml:pid_nice`; `proc.cc:294–318` parses `/proc/<pid>/stat` field 19) | `PROC_PIDTASKALLINFO` → `pbsd.pbi_nice` | none | 🟢 | P1 | Direct field; range −20…+19 same as Linux. |
| `pid_state(pid)` | Long process state string, e.g. "sleeping" (`variables.yaml:pid_state`; `proc.cc:422–451` reads `/proc/<pid>/status` `State:` long form) | `PROC_PIDTASKALLINFO` → `pbsd.pbi_status`: 1=SIDL→"idle", 2=SRUN→"running", 3=SSLEEP→"sleeping", 4=SSTOP→"stopped", 5=SZOMB→"zombie" | none | 🟢 | P1 | macOS has 5 states vs Linux's R/S/D/Z/T/W/X. "D" (uninterruptible sleep) and "W" (paging) have no macOS equivalent; map missing cases to "sleeping". State names are not localized in Conky. |
| `pid_state_short(pid)` | Single char state (R/S/D/Z/T/W) (`variables.yaml:pid_state_short`; `proc.cc:453–476`) | Same `pbsd.pbi_status` mapping → "I"/"R"/"S"/"T"/"Z" | none | 🟢 | P1 | Output differs from Linux: no "D" or "W" chars. Document the macOS subset in release notes. |
| `pid_threads(pid)` | Number of threads (`variables.yaml:pid_threads`; `proc.cc:579–604` reads `/proc/<pid>/status` `Threads:`) | `PROC_PIDTASKALLINFO` → `ptinfo.pti_threadcount` | none | 🟢 | P1 | Direct field; semantically identical. |
| `pid_priority(pid)` | Scheduler priority (`variables.yaml:pid_priority`; `proc.cc:395–420` reads `/proc/<pid>/stat` field 18 = kernel priority, typically 20−nice) | `getpriority(PRIO_PROCESS, pid)` returns nice value. Approximate kernel priority as `20 - nice` for `SCHED_OTHER` processes only. | none | 🟡 | P2 | macOS has no public API for the kernel-internal priority value. Real-time threads have different semantics. For `SCHED_OTHER`, the heuristic matches Linux behavior. Accept approximation; document the caveat. |

### Per-PID CPU time

| object | conky semantics (cite) | native macOS API | XRG ref | feasibility | priority | notes / decision |
|--------|------------------------|------------------|---------|-------------|----------|------------------|
| `pid_time_usermode(pid)` | Seconds scheduled in user mode (`variables.yaml:pid_time_usermode`; `proc.cc:667–690` parses `/proc/<pid>/stat` fields 14+15 in jiffies, divides by 100) | `PROC_PIDTASKALLINFO` → `ptinfo.pti_total_user` (nanoseconds) / 1,000,000,000.0 | none | 🟢 | P1 | nanoseconds → seconds: divide by 1e9. Output format `"%.2f"` (seconds with two decimal places) matches Conky. |
| `pid_time_kernelmode(pid)` | Seconds scheduled in kernel mode (`variables.yaml:pid_time_kernelmode`; `proc.cc:642–665`) | `PROC_PIDTASKALLINFO` → `ptinfo.pti_total_system` / 1,000,000,000.0 | none | 🟢 | P1 | Same conversion as usermode. |
| `pid_time(pid)` | Sum of usermode + kernelmode (`variables.yaml:pid_time`; `proc.cc:692–715`) | Sum of `pti_total_user + pti_total_system` / 1,000,000,000.0 | none | 🟢 | P1 | Pure arithmetic combination; no extra syscall. |

### Per-PID paths

| object | conky semantics (cite) | native macOS API | XRG ref | feasibility | priority | notes / decision |
|--------|------------------------|------------------|---------|-------------|----------|------------------|
| `pid_exe(pid)` | Path to executed command (`variables.yaml:pid_exe`; `proc.cc:285–292` readlink of `/proc/<pid>/exe`) | `proc_pidpath(pid, buf, PROC_PIDPATHINFO_MAXSIZE)` (returns full path) | none | 🟢 | P1 | `PROC_PIDPATHINFO_MAXSIZE` = 4096. No readlink needed; `proc_pidpath` gives the resolved path directly. |
| `pid_cmdline(pid)` | Command line that invoked the process (`variables.yaml:pid_cmdline`; `proc.cc:171–193` reads `/proc/<pid>/cmdline`, replaces NUL with space) | `sysctl({CTL_KERN, KERN_PROCARGS2, pid})` → skip leading `int argc`, read null-separated argv, replace NUL with space | none | 🟢 | P1 | `KERN_PROCARGS2` format: `[int argc][argv[0]\0][argv[1]\0]...[env[0]\0]...`. Extract argc then copy and join `argc` args. Requires no special entitlement for readable processes (non-sandboxed). |
| `pid_cwd(pid)` | Current working directory (`variables.yaml:pid_cwd`; `proc.cc:195–210` readlink `/proc/<pid>/cwd`) | `proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &vpinfo, sizeof(vpinfo))` → `vpinfo.pvi_cdir.vip_path` | none | 🟢 | P1 | `struct proc_vnodepathinfo` from `<sys/proc_info.h>`. Path is a C-string up to `MAXPATHLEN`. |
| `pid_chroot(pid)` | Root directory (non-`/` if process called `chroot(2)`) (`variables.yaml:pid_chroot`; `proc.cc:161–169` readlink `/proc/<pid>/root`) | `proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &vpinfo, sizeof(vpinfo))` → `vpinfo.pvi_rdir.vip_path` | none | 🟢 | P2 | If process has not called `chroot`, `pvi_rdir.vip_path` returns `"/"` — identical to Linux behavior. |

### Per-PID memory

| object | conky semantics (cite) | native macOS API | XRG ref | feasibility | priority | notes / decision |
|--------|------------------------|------------------|---------|-------------|----------|------------------|
| `pid_vmsize(pid)` | Virtual memory size (`variables.yaml:pid_vmsize`; `proc.cc:909–913` reads `/proc/<pid>/status` `VmSize:`) | `PROC_PIDTASKALLINFO` → `ptinfo.pti_virtual_size` (bytes) | none | 🟢 | P1 | Direct field; units are bytes on macOS vs kB in Linux `/proc/status`. Output in kB for parity. |
| `pid_vmrss(pid)` | Resident set size (`variables.yaml:pid_vmrss`; `proc.cc:928–932` reads `VmRSS:`) | `PROC_PIDTASKALLINFO` → `ptinfo.pti_resident_size` (bytes) | none | 🟢 | P1 | Same unit conversion note as `pid_vmsize`. |
| `pid_vmhwm(pid)` | Peak RSS ("high water mark") (`variables.yaml:pid_vmhwm`; `proc.cc:921–926` reads `VmHWM:`) | `task_for_pid(mach_task_self(), pid, &task)` + `task_info(task, TASK_VM_INFO, ...)` → `vm_info.resident_size_peak`. Requires `task_for_pid-allow` entitlement. | none | 🟡 | P3 | `task_for_pid` is restricted on macOS — unsigned/sandboxed apps cannot query arbitrary processes. Implement as P3 feature gated on entitlement; return empty string if `task_for_pid` fails. |
| `pid_vmpeak(pid)` | Peak virtual memory size (`variables.yaml:pid_vmpeak`; `proc.cc:902–907` reads `VmPeak:`) | No macOS public API tracks peak virtual address space per-process. `task_for_pid` + `TASK_VM_INFO` has no `virtual_size_peak` field. | none | 🔴 | — | Linux-specific `/proc` field. Drop. |
| `pid_vmlck(pid)` | Locked memory size (`variables.yaml:pid_vmlck`; `proc.cc:915–919` reads `VmLck:`) | No macOS equivalent; `mlock(2)` exists but the locked-pages counter is not exposed per-process via public API. | none | 🔴 | — | Linux-specific. Drop. |
| `pid_vmdata(pid)` | Data segment size (`variables.yaml:pid_vmdata`; `proc.cc:934–938` reads `VmData:`) | Not exposed by `proc_pidinfo` on macOS; would require `task_for_pid` + `vm_region_recurse_64` segment walk. | none | 🔴 | — | Linux-specific `/proc` field. Drop. |
| `pid_vmstk(pid)` | Stack segment size (`variables.yaml:pid_vmstk`; `proc.cc:940–944` reads `VmStk:`) | Not tracked per-process in any macOS public API. | none | 🔴 | — | Linux-specific. Drop. |
| `pid_vmexe(pid)` | Text (code) segment size (`variables.yaml:pid_vmexe`; `proc.cc:946–950` reads `VmExe:`) | Not exposed by `proc_pidinfo`; requires `task_for_pid` + Mach-O header parsing. | none | 🔴 | — | Linux-specific. Drop. |
| `pid_vmlib(pid)` | Shared library code size (`variables.yaml:pid_vmlib`; `proc.cc:952–957` reads `VmLib:`) | No macOS public equivalent. | none | 🔴 | — | Linux-specific. Drop. |
| `pid_vmpte(pid)` | Page table entries size (`variables.yaml:pid_vmpte`; `proc.cc:959–964` reads `VmPTE:`) | No macOS public equivalent. | none | 🔴 | — | Linux-specific. Drop. |

### Per-PID I/O accounting

| object | conky semantics (cite) | native macOS API | XRG ref | feasibility | priority | notes / decision |
|--------|------------------------|------------------|---------|-------------|----------|------------------|
| `pid_read(pid)` | Total bytes read by process (`variables.yaml:pid_read`; `proc.cc:967–989` reads `/proc/<pid>/io` `read_bytes:`) | `proc_pid_rusage(pid, RUSAGE_INFO_V4, (rusage_info_t *)&ri)` → `ri.ri_diskio_bytesread` (`<sys/resource.h>`, macOS 10.9+) | none | 🟢 | P2 | `RUSAGE_INFO_V4` is the first version with disk I/O counters. Cumulative bytes (not delta), same semantics as Linux. |
| `pid_write(pid)` | Total bytes written by process (`variables.yaml:pid_write`; `proc.cc:991–...` reads `/proc/<pid>/io` `write_bytes:`) | Same `proc_pid_rusage(RUSAGE_INFO_V4)` → `ri.ri_diskio_byteswritten` | none | 🟢 | P2 | Same note as `pid_read`. |

### Per-PID threads

| object | conky semantics (cite) | native macOS API | XRG ref | feasibility | priority | notes / decision |
|--------|------------------------|------------------|---------|-------------|----------|------------------|
| `pid_thread_list(pid)` | Comma-separated list of thread IDs (`variables.yaml:pid_thread_list`; `proc.cc:606–640` iterates `/proc/<pid>/task/`) | `proc_pidinfo(pid, PROC_PIDLISTTHREADS, 0, tids, size)` → array of `uint64_t` TIDs | none | 🟢 | P2 | Call twice: first with `buf=NULL` to get byte count, divide by `sizeof(uint64_t)` for thread count, then fill array. Format as comma-separated decimal strings. |

### Per-PID environment

| object | conky semantics (cite) | native macOS API | XRG ref | feasibility | priority | notes / decision |
|--------|------------------------|------------------|---------|-------------|----------|------------------|
| `pid_environ(pid, varname)` | Value of a named environment variable (`variables.yaml:pid_environ`; `proc.cc:212–256` reads `/proc/<pid>/environ`, null-sep, finds `VAR=`) | `sysctl({CTL_KERN, KERN_PROCARGS2, pid})` → skip argc int + argv[] → scan env section for `VAR=value\0` | none | 🟢 | P2 | `KERN_PROCARGS2` format: leading `sizeof(int)` bytes = argc, then argv and env null-separated. Skip past argc argument strings to reach the env section. Search for `VARNAME=` prefix. No entitlement required for non-restricted processes. |
| `pid_environ_list(pid)` | Semicolon-separated list of env var names (`variables.yaml:pid_environ_list`; `proc.cc:258–283`) | Same `KERN_PROCARGS2` sysctl; enumerate all `KEY=...` entries in env section, extract KEY part | none | 🟢 | P2 | Same sysctl call as `pid_environ`; extract the key (before `=`) from each env entry. |

### Per-PID file descriptors

| object | conky semantics (cite) | native macOS API | XRG ref | feasibility | priority | notes / decision |
|--------|------------------------|------------------|---------|-------------|----------|------------------|
| `pid_stdin(pid)` | Path to which fd 0 is bound (`variables.yaml:pid_stdin`; `proc.cc:489–498` readlink `/proc/<pid>/fd/0`) | `proc_pidfdinfo(pid, 0, PROC_PIDFDVNODEPATHINFO, &fdinfo, sizeof(fdinfo))` → `fdinfo.pvip.vip_path` | none | 🟢 | P2 | `struct vnode_fdinfo` from `<sys/proc_info.h>`. Returns empty on pipe/socket fds — document this difference. |
| `pid_stdout(pid)` | Path to which fd 1 is bound (`variables.yaml:pid_stdout`; `proc.cc:500–509` readlink `/proc/<pid>/fd/1`) | `proc_pidfdinfo(pid, 1, PROC_PIDFDVNODEPATHINFO, &fdinfo, sizeof(fdinfo))` → `fdinfo.pvip.vip_path` | none | 🟢 | P2 | Same as stdin with fd=1. |
| `pid_stderr(pid)` | Path to which fd 2 is bound (`variables.yaml:pid_stderr`; `proc.cc:478–487` readlink `/proc/<pid>/fd/2`) | `proc_pidfdinfo(pid, 2, PROC_PIDFDVNODEPATHINFO, &fdinfo, sizeof(fdinfo))` → `fdinfo.pvip.vip_path` | none | 🟢 | P2 | Same as stdin with fd=2. |
| `pid_openfiles(pid)` | Semicolon-separated list of open file paths (`variables.yaml:pid_openfiles`; `proc.cc:320–366` iterates `/proc/<pid>/fd/` via readlink) | `proc_pidinfo(pid, PROC_PIDLISTFDS, 0, fds, size)` → array of `proc_fdinfo`; per VNODE fd: `proc_pidfdinfo(pid, fd.proc_fd, PROC_PIDFDVNODEPATHINFO, ...)` | none | 🟢 | P2 | Filter to `PROX_FDTYPE_VNODE` fds only; skip sockets/pipes. Two-step: get FD list size, then fill. |

### Linux-specific credential objects (drop)

| object | conky semantics (cite) | native macOS API | XRG ref | feasibility | priority | notes / decision |
|--------|------------------------|------------------|---------|-------------|----------|------------------|
| `pid_fsuid(pid)` | Filesystem UID (Linux credential for NFS access checks) (`variables.yaml:pid_fsuid`; `proc.cc:717–840` `Uid:` field col 4) | macOS has no separate filesystem UID concept. | none | 🔴 | — | Linux VFS-specific. Drop. |
| `pid_fsgid(pid)` | Filesystem GID (Linux NFS credential) (`variables.yaml:pid_fsgid`; `proc.cc:717–840` `Gid:` field col 4) | No macOS equivalent. | none | 🔴 | — | Linux VFS-specific. Drop. |

---

## Group: Misc system & display objects

> Sources: `../conky/doc/variables.yaml`, `../conky/src/core.cc:875–883,1275–1279,1430,1882–1889`,
> `../conky/src/output/x11.cc:1065–1095,1416–1470`, `../conky/src/data/entropy.cc:64–94`,
> `../conky/src/data/os/darwin.mm:1118–1127`, `../conky/src/data/os/linux.cc:2826–2883`.
> Summary: 15 objects — 4× 🟢, 3× 🟡, 8× 🔴.

### Entropy (Linux kernel entropy pool)

| object | conky semantics (cite) | native macOS API | XRG ref | feasibility | priority | notes / decision |
|--------|------------------------|------------------|---------|-------------|----------|------------------|
| `entropy_avail` | Bytes of entropy available in the kernel CSPRNG pool. Reads `/proc/sys/kernel/random/entropy_avail`. (`variables.yaml: entropy_avail`; `core.cc:1882–1883`; `entropy.cc:64–77`) | None — macOS merged its kernel CSPRNG into a Fortuna design (Catalina+) that deliberately does not expose pool-level state; `getentropy(2)` provides random bytes but no pool metric. `darwin.mm:1118–1120` is a stub returning error code 1 (never populates the value). | none | 🔴 | — | Drop. Stub to empty string. |
| `entropy_perc` | Entropy available as a percentage of pool size (`entropy_avail / entropy_poolsize × 100`). (`variables.yaml: entropy_perc`; `core.cc:1884–1885`; `entropy.cc:79–82`) | None — same root cause as `entropy_avail`. Pool state is not exposed on macOS. | none | 🔴 | — | Drop. |
| `entropy_poolsize` | Total kernel entropy pool size in bytes. (`variables.yaml: entropy_poolsize`; `core.cc:1886–1887`; `entropy.cc:85–88`) | None. `darwin.mm:1122–1124` is a stub returning error code 1. | none | 🔴 | — | Drop. |
| `entropy_bar` | Horizontal bar proportional to `entropy_perc`; optional height×width args. (`variables.yaml: entropy_bar`; `core.cc:1888–1889`; `entropy.cc:91–94`) | Same as `entropy_perc` — no data to drive the bar. | none | 🔴 | — | Drop. |

### X11 virtual desktops (drop)

| object | conky semantics (cite) | native macOS API | XRG ref | feasibility | priority | notes / decision |
|--------|------------------------|------------------|---------|-------------|----------|------------------|
| `desktop` | 1-based index of the X11 virtual desktop on which Conky is running; emits "Not running in X" outside X11. (`variables.yaml: desktop`; `core.cc:1277`; `x11.cc:1086–1095`, `info.x11.desktop.current` from EWMH `_NET_CURRENT_DESKTOP`) | None — the macOS Spaces index is not exposed via any public API. The private `CGSCurrentSpaceID(CGSMainConnectionID())` (SkyLight.framework) exists but is undocumented, subject to revocation, and violates the native-only constraint. | none | 🔴 | — | Drop. Stub to empty string. Private SkyLight API is a non-starter given the no-compatibility-layer requirement. |
| `desktop_name` | Name of the current X11 virtual desktop (EWMH `_NET_DESKTOP_NAMES`). (`variables.yaml: desktop_name`; `core.cc:1279`; `x11.cc:1107–1114`) | None — macOS Spaces have user-visible names but no programmatic public access. | none | 🔴 | — | Drop. |
| `desktop_number` | Total number of X11 virtual desktops (`_NET_NUMBER_OF_DESKTOPS`). (`variables.yaml: desktop_number`; `core.cc:1278`; `x11.cc:1096–1106`) | None. | none | 🔴 | — | Drop. |

### Display / monitor

| object | conky semantics (cite) | native macOS API | XRG ref | feasibility | priority | notes / decision |
|--------|------------------------|------------------|---------|-------------|----------|------------------|
| `monitor` | 0-based Xinerama screen index on which Conky is running; "Not running in X" outside X11. (`variables.yaml: monitor`; `core.cc:1275`; `x11.cc:1065–1075`, `XDefaultScreen(display)`) | `NSScreen.screens.firstIndex(of: window.screen)` → 0-based index of the `NSWindow`'s screen in `NSScreen.screens`. Fall back to 0 if window reference unavailable. | none | 🟢 | P2 | `NSScreen.screens` ordering matches Xinerama/RandR order for the active display arrangement. The window reference must be threaded through `RenderContext`. No polling needed; re-read at render time. |
| `monitor_number` | Total number of connected displays (`XScreenCount(display)`). (`variables.yaml: monitor_number`; `core.cc:1276`; `x11.cc:1075–1084`) | `NSScreen.screens.count` (AppKit). Alternatively `CGGetActiveDisplayList(0, nil, &count)` (CoreGraphics). | none | 🟢 | P2 | `NSScreen.screens` is updated by macOS when displays are connected or disconnected; no interval polling needed. Re-read at render time from the main thread. |

### Keyboard layout and LED state

| object | conky semantics (cite) | native macOS API | XRG ref | feasibility | priority | notes / decision |
|--------|------------------------|------------------|---------|-------------|----------|------------------|
| `keyboard_layout` | Current keyboard layout name from XKB group, e.g. "English (US)". (`variables.yaml: keyboard_layout`; `core.cc:882`; `x11.cc:1434–1449`, `XkbGetState` + `XkbGetKeyboard` + `XGetAtomName(display, desc->names->groups[state.group])`) | `TISCopyCurrentKeyboardInputSource()` → `TISGetInputSourceProperty(source, kTISPropertyLocalizedName)` → `CFStringRef`, e.g. "U.S." or "German". Subscribe to `kTISNotifySelectedKeyboardInputSourceChanged` (CFNotificationCenter) to invalidate cache on layout change. | none | 🟢 | P2 | Requires `Carbon.framework` (via `import Carbon`; deprecated API, but TIS symbols survive on macOS 15). Localized name is slightly shorter than XKB group names ("U.S." vs "English (US)") — acceptable semantic approximation. Cache the result and update only on the change notification; do not poll every update cycle. |
| `key_caps_lock` | "On" or "Off" indicator for Caps Lock LED (`XGetKeyboardControl.led_mask & 1`). (`variables.yaml: key_caps_lock`; `core.cc:880`; `x11.cc:1416–1421`) | `CGEventSourceFlagsState(kCGEventSourceStateCombinedSessionState, kCGEventFlagMaskAlphaShift) != 0` — queries combined keyboard state without injecting or waiting for an event. Returns a CGEventFlags bitmask; test bit `kCGEventFlagMaskAlphaShift` (0x10000). | none | 🟢 | P2 | `kCGEventSourceStateCombinedSessionState` aggregates state across all input devices in the session. Output "On"/"Off" to match Conky exactly. No entitlement or Accessibility permission required. Requires `CoreGraphics.framework`. |
| `key_num_lock` | "On" or "Off" for Num Lock LED (`led_mask & 2`). (`variables.yaml: key_num_lock`; `core.cc:879`; `x11.cc:1422–1427`) | No standard Num Lock key on Apple keyboards. External keyboards with Num Lock: `IOHIDManager` LED state via `kHIDPage_LEDs` / `kHIDUsage_LED_NumLock` usage. | none | 🟡 | P3 | Implement at P3 using `IOHIDManager` keyboard LED reporting for external keyboards that have a Num Lock key. Stub to "Off" for v1. |
| `key_scroll_lock` | "On" or "Off" for Scroll Lock LED (`led_mask & 4`). (`variables.yaml: key_scroll_lock`; `core.cc:881`; `x11.cc:1428–1433`) | No standard Scroll Lock key on Apple keyboards. External keyboards: same `IOHIDManager` path with `kHIDUsage_LED_ScrollLock`. | none | 🟡 | P3 | Same P3 path as `key_num_lock`. Stub to "Off" for v1. |

### Mouse speed

| object | conky semantics (cite) | native macOS API | XRG ref | feasibility | priority | notes / decision |
|--------|------------------------|------------------|---------|-------------|----------|------------------|
| `mouse_speed` | Mouse acceleration as `110 - threshold` where threshold comes from `XGetPointerControl`. (`variables.yaml: mouse_speed`; `core.cc:883`; `x11.cc:1451–1459`) | No public macOS API. Tracking speed is stored in the IOHIDSystem property `"HIDMouseAcceleration"` but is only accessible via private `NXPref` calls or `IORegistryEntrySetCFProperty` on the IOHIDSystem service. | none | 🔴 | — | Drop. The X11 concept (linear threshold → percentage) also has no clean semantic analog on macOS (logarithmic acceleration curve). |

### OS / distribution identity

| object | conky semantics (cite) | native macOS API | XRG ref | feasibility | priority | notes / decision |
|--------|------------------------|------------------|---------|-------------|----------|------------------|
| `distribution` | Linux distribution name from `/etc/os-release` (NAME field), fallback to `/proc/version`. (`variables.yaml: distribution`; `core.cc:1430`; `linux.cc:2826–2883`). No `darwin.mm` implementation — `print_distribution` is declared only in `linux.h`. | Remap to macOS version: `sysctlbyname("kern.osproductversion", buf, &size, nil, 0)` → e.g. "15.4.1"; prepend "macOS " to produce "macOS 15.4.1". Alternatively `ProcessInfo.processInfo.operatingSystemVersionString`. | none | 🟡 | P2 | Semantic remap: no Linux distribution name applies on macOS, but the use case (OS identification in a status overlay) is served identically. Return "macOS X.Y.Z" using the sysctl path (avoids Foundation overhead). Document the remap in release notes. |

### Summary for pid_* + cmdline_to_pid group

- **Objects in group**: 41 total (`cmdline_to_pid` + 40 `pid_*`)
- **Feasibility breakdown**: 30× 🟢 · 2× 🟡 · 9× 🔴
- **P1 objects** (core, high user demand): `cmdline_to_pid`, `pid_parent`, `pid_uid`, `pid_gid`, `pid_nice`, `pid_state`, `pid_state_short`, `pid_threads`, `pid_exe`, `pid_cmdline`, `pid_cwd`, `pid_vmsize`, `pid_vmrss`, `pid_time`, `pid_time_usermode`, `pid_time_kernelmode`
- **P2 objects**: `pid_euid`, `pid_egid`, `pid_suid`, `pid_sgid`, `pid_chroot`, `pid_priority`, `pid_thread_list`, `pid_read`, `pid_write`, `pid_environ`, `pid_environ_list`, `pid_stdin`, `pid_stdout`, `pid_stderr`, `pid_openfiles`
- **P3 objects**: `pid_vmhwm` (requires `task_for_pid-allow` entitlement)
- **Dropped** (9): `pid_vmpeak`, `pid_vmlck`, `pid_vmdata`, `pid_vmstk`, `pid_vmexe`, `pid_vmlib`, `pid_vmpte`, `pid_fsuid`, `pid_fsgid`
- **DataSource architecture**: Each `PIDObject` evaluates its PID sub-expression (`TemplateNode`) at render time, then calls the appropriate `libproc.h` function. No persistent actor needed. Per-update-cycle caching keyed on PID — sharing one `proc_pidinfo(PROC_PIDTASKALLINFO)` result across all `pid_*` objects for the same PID — is a worthwhile P2 optimization (avoids O(k) syscalls when k objects target the same PID). A `CmdlineToPIDCache` actor (shared across all `cmdline_to_pid` objects, flushed each update cycle) prevents redundant `proc_listallpids` scans.
- **Key macOS behavioral difference**: Linux `pid_stdin/stdout/stderr` resolve pipes and sockets to pseudo-paths like `pipe:[ino]` and `socket:[ino]`. macOS `proc_pidfdinfo` returns empty string for non-vnode fds. Document in release notes.

---

## Group: Audio mixer (ALSA mixer + PulseAudio)

> Sources: `../conky/doc/variables.yaml` (entries: `mixer`, `mixerbar`, `mixerl`, `mixerlbar`, `mixerr`,
> `mixerrbar`, `pa_card_active_profile`, `pa_card_name`, `pa_sink_active_port_description`,
> `pa_sink_active_port_name`, `pa_sink_description`, `pa_sink_volume`, `pa_sink_volumebar`,
> `if_mixer_mute`, `if_pa_sink_muted`, `if_pa_source_muted`, `if_pa_source_running`);
> `../conky/src/data/audio/mixer.cc:59–151` (OSS `/dev/mixer` ioctl implementation);
> `../conky/src/data/audio/mixer.h` (function declarations);
> `../conky/src/core.cc:1259–1272,2007–2042` (object registrations);
> `../conky/src/data/audio/pulseaudio.cc` + `pulseaudio.h` (PulseAudio D-Bus IPC).
>
> **Conky mixer semantics** (`mixer.cc:59–151`): opens `/dev/mixer` via OSS ioctl `MIXER_READ(i)`.
> Returns a 16-bit int: high byte = left channel [0–100], low byte = right channel [0–100].
> `mixer_get_avg = ((left) + (right)) / 2` (`mixer.cc:94–98`); `mixer_get_left = v >> 8` (`mixer.cc:100`);
> `mixer_get_right = v & 0xFF` (`mixer.cc:102`). Mute = `!mixer_get(i)` (zero volume, `mixer.cc:103`).
> No macOS implementation of `/dev/mixer` exists (OSS is Linux/BSD only; the header guard at
> `mixer.cc:39–47` confirms: `#if defined(__linux__)` or `sys/soundcard.h`).
>
> **Conky PulseAudio semantics** (`pulseaudio.cc`, `core.cc:2007–2042`): all `pa_*` objects connect to a
> PulseAudio daemon via D-Bus/socket IPC. No macOS equivalent daemon exists. All 7 `pa_*` objects are drop.
>
> **macOS CoreAudio API foundation** (for mixer remap):
> ```c
> // 1. Resolve default output device
> AudioObjectPropertyAddress sysAddr = {
>     .mSelector = kAudioHardwarePropertyDefaultOutputDevice,
>     .mScope    = kAudioObjectPropertyScopeGlobal,
>     .mElement  = kAudioObjectPropertyElementMain  // renamed from kAudioObjectPropertyElementMaster in macOS 12
> };
> AudioDeviceID deviceID;
> UInt32 propSize = sizeof(deviceID);
> AudioObjectGetPropertyData(kAudioObjectSystemObject, &sysAddr, 0, nil, &propSize, &deviceID);
>
> // 2. Volume — master (element 0), left (element 1), right (element 2)
> AudioObjectPropertyAddress volAddr = {
>     .mSelector = kAudioDevicePropertyVolumeScalar,  // returns Float32 in [0.0, 1.0]
>     .mScope    = kAudioDevicePropertyScopeOutput,
>     .mElement  = kAudioObjectPropertyElementMain    // change to 1/2 for left/right
> };
> Float32 volume;
> propSize = sizeof(volume);
> AudioObjectGetPropertyData(deviceID, &volAddr, 0, nil, &propSize, &volume);
> // Multiply by 100 for Conky-style percentage.
>
> // 3. Per-channel availability check (not all devices support stereo channel control)
> bool hasChannel = AudioObjectHasProperty(deviceID, &volAddr);  // volAddr.mElement = 1 or 2
>
> // 4. Mute state
> AudioObjectPropertyAddress muteAddr = {
>     .mSelector = kAudioDevicePropertyMute,
>     .mScope    = kAudioDevicePropertyScopeOutput,
>     .mElement  = kAudioObjectPropertyElementMain
> };
> UInt32 muted;
> AudioObjectGetPropertyData(deviceID, &muteAddr, 0, nil, &propSize, &muted);
>
> // 5. Event-driven updates (avoid polling)
> AudioObjectAddPropertyListener(deviceID, &volAddr, audioPropertyChangedCallback, contextPtr);
> AudioObjectAddPropertyListener(kAudioObjectSystemObject, &sysAddr, deviceChangedCallback, contextPtr);
> ```
> Framework: `CoreAudio.framework`; Swift import: `import CoreAudio`.
> Note: `kAudioObjectPropertyElementMain` (= 0) was `kAudioObjectPropertyElementMaster` before macOS 12.
> Use `kAudioObjectPropertyElementMain` unconditionally — it resolves to 0 at compile time on all targets.

### ALSA mixer objects → CoreAudio remap

| object | conky semantics (cite) | native macOS API | XRG ref | feasibility | priority | notes / decision |
|--------|------------------------|------------------|---------|-------------|----------|------------------|
| `mixer(device)` | Average (left+right) volume of named OSS mixer device, [0–100]. Default device "Vol". (`variables.yaml:1374–1385`; `mixer.cc:94–98,111–113`; `core.cc:1259–1260`) | `AudioObjectGetPropertyData(deviceID, kAudioDevicePropertyVolumeScalar, element=0, ...)` → Float32 × 100. `AudioVolumeDataSource` singleton actor. | none | 🟡 | P2 | Named OSS device arg has no macOS equivalent — v1 always uses the default output device and ignores the arg; document limitation. No XRG reference (XRG has no audio miner). Event-driven via `AudioObjectAddPropertyListener` — not polled each update. |
| `mixerbar(device)` | Same as `mixer` but rendered as a horizontal bar (`variables.yaml:1386–1391`; `mixer.cc:141–143`; `core.cc:1265–1266`) | Same `AudioVolumeDataSource.masterVolume` path; `barval` → `Float64(masterVolume)` fed into existing bar renderer. | none | 🟡 | P2 | Rendering reuses the existing bar primitive (`callbacks.barval` path). No new render code needed. |
| `mixerl(device)` | Left channel volume, [0–100]. (`variables.yaml:1392–1397`; `mixer.cc:100,115–117`; `core.cc:1261–1262`) | `kAudioDevicePropertyVolumeScalar` with `mElement = 1` (left channel). If `AudioObjectHasProperty` returns false for element 1 (device has no per-channel control), fall back to master volume. | none | 🟡 | P2 | Fallback to master is the correct UX — the user is asking for the left channel, and if the device is mono/combined, master is the best proxy. Log a one-time debug message when fallback is active. |
| `mixerlbar(device)` | Left channel as bar (`variables.yaml:1398–1403`; `mixer.cc:145–147`; `core.cc:1267–1268`) | Same as `mixerl` path; feeds existing bar renderer. | none | 🟡 | P2 | Same rendering reuse as `mixerbar`. |
| `mixerr(device)` | Right channel volume, [0–100]. (`variables.yaml:1404–1409`; `mixer.cc:102,119–121`; `core.cc:1263–1264`) | `kAudioDevicePropertyVolumeScalar` with `mElement = 2` (right channel). Same `AudioObjectHasProperty` fallback to master as `mixerl`. | none | 🟡 | P2 | Same fallback logic as `mixerl`. |
| `mixerrbar(device)` | Right channel as bar (`variables.yaml:1410–1415`; `mixer.cc:149–151`; `core.cc:1269–1270`) | Same as `mixerr` path; feeds existing bar renderer. | none | 🟡 | P2 | Same rendering reuse as `mixerlbar`. |

### PulseAudio data objects (drop)

| object | conky semantics (cite) | native macOS API | XRG ref | feasibility | priority | notes / decision |
|--------|------------------------|------------------|---------|-------------|----------|------------------|
| `pa_card_active_profile` | Active profile of PulseAudio default card via D-Bus IPC (`variables.yaml:1661–1662`; `core.cc:2029–2032`; `pulseaudio.cc`) | None — PulseAudio daemon required. No macOS equivalent. | none | 🔴 | — | Drop. |
| `pa_card_name` | Name of PulseAudio default card (`variables.yaml:1663–1664`; `core.cc:2033–2035`; `pulseaudio.cc`) | None. | none | 🔴 | — | Drop. Note: macOS CoreAudio device name available via `kAudioObjectPropertyName` on `AudioDeviceID` if needed for a future extension object. |
| `pa_sink_active_port_description` | Human-readable description of PulseAudio sink's active port (`variables.yaml:1665–1666`; `core.cc:2018–2021`; `pulseaudio.cc`) | None. | none | 🔴 | — | Drop. |
| `pa_sink_active_port_name` | Internal name of PulseAudio sink's active port (`variables.yaml:1667–1668`; `core.cc:2014–2017`; `pulseaudio.cc`) | None. | none | 🔴 | — | Drop. |
| `pa_sink_description` | Description of PulseAudio default sink (`variables.yaml:1669–1670`; `core.cc:2010–2013`; `pulseaudio.cc`) | None. | none | 🔴 | — | Drop. |
| `pa_sink_volume` | Volume of PulseAudio default sink, percentage (`variables.yaml:1671–1672`; `core.cc:2022–2024`; `pulseaudio.cc`) | Semantically equivalent to `mixer` on macOS (CoreAudio master output volume). However, the `pa_sink_*` namespace carries PulseAudio-specific semantics; implementing it silently as a CoreAudio alias would be confusing. | none | 🔴 | — | Drop. Users migrating from Linux should use `mixer` instead, which maps to CoreAudio. Document the migration note. |
| `pa_sink_volumebar` | Volume bar for PulseAudio default sink (`variables.yaml:1673–1674`; `core.cc:2025–2028`; `pulseaudio.cc`) | Same as `pa_sink_volume` analysis. | none | 🔴 | — | Drop. Use `mixerbar` instead. |

### Cross-references to already-mapped objects (conditionals group)

The following conditional objects from this group were mapped in the **Conditionals** group and are not re-counted here:

| object | status | mapped in |
|--------|--------|-----------|
| `if_mixer_mute` | 🟡 P3 — CoreAudio `kAudioDevicePropertyMute` on default output device | Conditionals group |
| `if_pa_sink_muted` | 🔴 — PulseAudio-only, drop | Conditionals group |
| `if_pa_source_muted` | 🔴 — PulseAudio-only, drop | Conditionals group |
| `if_pa_source_running` | 🔴 — PulseAudio-only, drop | Conditionals group |

### DataSource architecture: `AudioVolumeDataSource`

- **Type**: singleton actor (one global instance shared by all mixer objects)
- **Init**: resolve `kAudioHardwarePropertyDefaultOutputDevice` → `AudioDeviceID`; register property listeners:
  - `kAudioDevicePropertyVolumeScalar` × elements 0, 1, 2 (if available) on default output device
  - `kAudioDevicePropertyMute` element 0 on default output device
  - `kAudioHardwarePropertyDefaultOutputDevice` on `kAudioObjectSystemObject` (re-init on device switch)
- **State**: `masterVolume: Float32`, `leftVolume: Float32`, `rightVolume: Float32`, `isMuted: Bool`
- **Update cadence**: event-driven only — `AudioObjectAddPropertyListener` callback sets new values; no interval polling. The listener fires on the CoreAudio HAL dispatch thread; update the actor state from within the `@MainActor` context using a `Task.detached` + `await actor.update(...)` bridge.
- **Per-channel fallback**: on init, check `AudioObjectHasProperty(deviceID, volAddr_channel1)` and `_channel2`. If false, `leftVolume = rightVolume = masterVolume` (copy). Update both from master channel on each change event. Log once at init.
- **v1 scope**: default output device only; named device arg is ignored (log a debug message if non-empty arg is provided). v2 can enumerate `AudioDeviceID` by `kAudioObjectPropertyName` to support named devices.

### Summary for audio mixer group

- **Objects in group (new rows)**: 13 (`mixer`, `mixerbar`, `mixerl`, `mixerlbar`, `mixerr`, `mixerrbar` + `pa_card_active_profile`, `pa_card_name`, `pa_sink_active_port_description`, `pa_sink_active_port_name`, `pa_sink_description`, `pa_sink_volume`, `pa_sink_volumebar`)
- **Feasibility breakdown**: 6× 🟡 · 7× 🔴
- **P2 objects**: `mixer`, `mixerbar`, `mixerl`, `mixerlbar`, `mixerr`, `mixerrbar`
- **Dropped** (7): all `pa_*` objects — PulseAudio D-Bus IPC, no macOS equivalent
- **Cross-referenced** (not counted here): `if_mixer_mute` (🟡 P3, conditionals group), `if_pa_sink_muted`/`if_pa_source_muted`/`if_pa_source_running` (🔴, conditionals group)
- **Key architectural output**: `AudioVolumeDataSource` singleton actor with event-driven updates via CoreAudio `AudioObjectAddPropertyListener`. No polling. Per-channel fallback for devices without stereo channel control. v1 = default output device only.
- **Key migration note**: Users migrating Linux configs with `pa_sink_volume` should replace with `mixer`; `pa_sink_volumebar` → `mixerbar`. Document in migration guide.

---

## Group 16 — Text utilities & images (remaining objects)

Iteration 25. Five objects from `docs/port-map.md` "Text utilities & images" not covered in earlier iterations. None require a new DataSource actor; each is a pure-compute or single-syscall object.

| object | conky semantics (cite) | native macOS API | XRG ref | feasibility | priority | notes / decision |
|--------|------------------------|------------------|---------|-------------|----------|------------------|
| `cat(file)` | Read `file` contents and emit as literal string — **no template evaluation**. Strips trailing newline. (`variables.yaml:220`; `misc.cc:43–75`, `print_cat` calls `read_file()` → `fread()`; `core.cc:874–876`) | `try String(contentsOf: URL(fileURLWithPath: path), encoding: .utf8)` — `.trimmingCharacters(in: .newlines)` to match Conky's newline strip. For binary-safe read: `FileHandle.readDataToEndOfFile()`. | none | 🟢 | P1 | Differs from `catp` (which evaluates template markup) and `head`/`tail` (which limit to N lines). Re-reads file every update cycle — no caching by default; add a `CatObject.nextcheck` counter as P2 if profiling shows file I/O cost. Must handle file-open failure silently (emit empty string), matching `read_file()`'s error handling (`misc.cc:58–61`). |
| `to_bytes(expr)` | Evaluate `expr` as a sub-template, then parse the result as `<float><unit>` where unit is case-insensitive prefix of b/k/m/g/t; multiply by appropriate power of 1024 and emit the raw byte count. If parse fails, re-emit the original string. (`variables.yaml:2333`; `common.cc:1000–1023`; `core.cc:1894–1897`) | Evaluate sub-template via `TextTemplate.evaluate`; parse with `Scanner` or regex `(\d+\.?\d*)\s*(b\|k\|m\|g\|t)` (case-insensitive); multiply. Emit as `String(format: "%Lf", bytes)` matching Conky's `%Lf` format (long double). | none | 🟢 | P2 | `to_bytes` wraps a sub-template: `obj->sub = extract_variable_text_internal(arg)` at registration (`core.cc:1895–1896`); this means the arg is itself a template expression, not a literal. In the Swift model `ToBytes` is a `ConkyObject` whose `evaluate(data:context:)` recursively calls `TextTemplate.evaluate` on its child `TemplateNode`(s). Multiplier table: b×1, k×1024, m×1024², g×1024³, t×1024⁴ — binary (1024-based), not SI. |
| `iconv_start(from to)` | Begin character-set conversion: all text rendered between `${iconv_start FROM TO}` and the matching `${iconv_stop}` is converted from `FROM` codeset to `TO` via POSIX `iconv(3)`. Conversion is applied to already-rendered text segments. (`variables.yaml:955`; `iconv_tools.cc:109–155`; `core.cc:1506–1511`) | POSIX `iconv(3)` is fully available on macOS via `<iconv.h>` (Darwin libiconv, BSD-licensed). In the RenderContext-based model: add `iconvDescriptor: iconv_t?` field. `IconvStartNode.evaluate` opens the descriptor and sets it on the copied context. All subsequent `RenderFragment.text` values produced while `iconvDescriptor != nil` have `iconv_convert()` applied before output. `IconvStopNode.evaluate` closes the descriptor and nils it. | none | 🟡 | P3 | Low utility on macOS: virtually all system interfaces produce UTF-8; `iconv_start` is mainly useful for legacy config files reading Latin-1 / Shift-JIS / GB2312 files via `cat`/`head`/`exec`. Implement in v2 if a corpus survey finds real usage. Conky's implementation uses a global `iconv_converting` flag + `iconv_selected` index — that global-mutation pattern maps poorly to the functional RenderContext model; the correct Swift approach is to pass `iconvDescriptor` through the context struct (immutable copy-on-set) rather than mutate global state. `iconv_open` returns `(iconv_t)(-1)` on unknown codeset — emit error string to match Conky's log-and-continue behavior. |
| `iconv_stop` | End character-set conversion begun by the matching `${iconv_start}`. (`variables.yaml:962`; `iconv_tools.cc:136–155`; `core.cc:1510–1511`) | `iconv_close(descriptor)` + set `iconvDescriptor = nil` in RenderContext copy. | none | 🟡 | P3 | Parse-time pair with `iconv_start` — validated that every `iconv_start` has a matching `iconv_stop` (emit warning if EOF reached inside an open conversion). |
| `image(path, (-p x,y) (-s WxH) (-n) (-f N))` | Render image file at absolute pixel position `(x,y)`, optionally scaled to `WxH`. `-n` = bypass cache. `-f N` = flush cache every N update cycles. Images are rendered **out-of-band** (not inline with text flow) in a second pass after all text objects. Requires `BUILD_IMLIB2` + `BUILD_GUI` (X11). (`variables.yaml:1080`; `conky-imlib2.cc:41–303`, `cimlib_add_image`; `core.cc:861–864`) | `NSImage(contentsOf: URL(fileURLWithPath: path))` + `image.draw(at: CGPoint(x: x, y: y), from: .zero, operation: .sourceOver, fraction: 1.0)` inside `ConkyView.draw(_:)`. Scale: `image.draw(in: CGRect(x: x, y: y, width: w, height: h))`. Cache: `NSCache<NSString, NSImage>()` singleton keyed on path; `-n` flag = skip cache lookup and insert; `-f N` = track `updateCount % N == 0` to evict and reload. | none | 🟢 | P2 | `image` produces a `RenderFragment.image(path: String, x: Int, y: Int, w: Int?, h: Int?, noCache: Bool, flushInterval: Int)` value — separate from text fragments. `ConkyView.draw(_:)` processes all image fragments after the text layout pass (same two-pass separation as Conky's Imlib2 deferred queue). Arg parser: `"<path> (-p x,y)? (-s WxH)? (-n)? (-f N)?"` — a simple regex or option parser over the raw arg string stored in `obj->data.s` (`core.cc:862`). Y-axis convention: Conky uses X11 top-left origin; AppKit uses bottom-left — flip `y = viewHeight - y - imageHeight` when drawing (same flip required for `goto` and `offset` vertical positioning). No platform guard needed on macOS — NSImage natively decodes JPEG, PNG, TIFF, GIF, BMP without Imlib2. |
| `sysctlbyname(name)` | Print the value of the named sysctl entry. Labeled "FreeBSD only" in `variables.yaml:2196–2199` and guarded `#ifdef __FreeBSD__` in `core.cc:886–890`. Implementation in `freebsd.cc:757–781`: tries numeric read first (`u_int val[3]`), falls back to string read (`char buf[256]`); emits the first numeric value or string. | `sysctlbyname(name, &buf, &len, NULL, 0)` via `import Darwin`. Same POSIX BSD syscall, fully available on macOS — darwin.mm itself calls `sysctlbyname` internally at `darwin.mm:123`. Only the user-facing `$sysctlbyname` object is FreeBSD-gated. | none | 🟢 | P1 | **Capability gain** over Conky's macOS port: exposing `$sysctlbyname` to config authors enables arbitrary sysctl access (e.g. `${sysctlbyname hw.memsize}`, `${sysctlbyname kern.osproductversion}`). Swift implementation mirrors `freebsd.cc:769–779`: attempt int-array read with `size_t len = MemoryLayout<UInt32>.size × 3`; if that fails or buf is non-empty, attempt string read; format output. Emit empty string on error (no crash, consistent with Conky). Type detection: if the sysctlbyname call fills the numeric buffer and the string buffer is empty, emit as decimal integer; otherwise emit as string. This is a safe, read-only syscall with no entitlement requirement. |

### Summary for text utilities & images group

- **Objects in group (new rows)**: 6 (`cat`, `to_bytes`, `iconv_start`, `iconv_stop`, `image`, `sysctlbyname`)
- **Feasibility breakdown**: 4× 🟢 · 2× 🟡
- **P1 objects**: `cat`, `sysctlbyname`
- **P2 objects**: `to_bytes`, `image`
- **P3 objects**: `iconv_start`, `iconv_stop`
- **Dropped**: none — all six objects have a macOS-native path
- **Key architectural outputs**:
  - `cat`: `CatObject` — single `String(contentsOf:)` call, no actor needed
  - `to_bytes`: `ToBytesObject` — wraps a child `TemplateNode` sub-template (not a literal arg)
  - `iconv_start`/`iconv_stop`: add `iconvDescriptor: iconv_t?` to `RenderContext`; P3
  - `image`: `RenderFragment.image(...)` type — out-of-band draw pass in `ConkyView.draw(_:)`; Y-axis flip needed
  - `sysctlbyname`: capability gain vs. Conky macOS — expose fully; `SysctlByNameObject` with try-numeric-then-string pattern
- **Key notes**:
  - `sysctlbyname` is `#ifdef __FreeBSD__` in Conky but the syscall works identically on Darwin; exposing it is a safe capability gain.
  - `image` requires Y-axis coordinate flip (X11 top-left origin → AppKit bottom-left origin) — same flip needed for `goto`/`offset` vertical positioning.
  - `to_bytes` arg is a sub-template expression (evaluated recursively), not a plain string literal.

---

## Group 17: Network services & feeds

> Source entries: `../conky/doc/variables.yaml` (each object below). Object
> registrations: `../conky/src/core.cc:866–869` (mysql), `1136–1137` (sip_status),
> `1154–1190` (mail family), `1494–1499` (ical), `1500–1503` (irc), `1580–1590`
> (imap/pop3), `1806–1813` (github_notifications, rss), `1963–1999` (apcupsd),
> `2001–2004` (journal).
>
> Note on `curl`: port-map.md lists `curl` as an object in this group, but
> `variables.yaml` contains no `curl` entry. In Conky, libcurl is the underlying
> transport library (`BUILD_CURL`); `github_notifications` and `rss` are the
> user-visible objects guarded by that flag (`core.cc:1806–1814`). There is no
> standalone `$curl` display object.
>
> Note on `sip_status`: semantically a system-status object (see misc-system
> group, iter 23), but placed here because port-map.md groups it in network
> services. Parity-matrix row included here; the misc-system summary references it.

### SIP status (macOS-native)

| object | conky semantics (cite) | native macOS API | XRG ref | feasibility | priority | notes / decision |
|--------|------------------------|------------------|---------|-------------|----------|------------------|
| `sip_status(switch)` | Prints SIP (System Integrity Protection) status on macOS. No arg = "enabled"/"disabled"; numeric arg 0–9 queries a specific protection bit (kexts, task-for-pid, filesystem, debugger, dtrace, nvram, device-config, recovery-os, user-kexts). Arg "a" = detect unsupported config. (`variables.yaml:1999–2039`; `darwin.mm:1341–1511`; `core.cc:1136–1137`) | `csr_get_active_config(csr_config_t*)` weak-linked from `Security.framework`. Populates a bitmask; bit positions are in `darwin_sip.h:35–47`. Function is weakly linked (`darwin.mm:1344`); if absent (pre-El Capitan), returns "unsupported". | none | 🟢 | P2 | **Capability already in darwin.mm** — full Darwin implementation at `darwin.mm:1343–1511`. Swift port: replicate `get_sip_status()` / `print_sip_status()` using `@_silgen_name` or `@convention(c)` weak link to `csr_get_active_config`. No entitlement required (read-only kernel SIP flag). Private/undocumented API but stable since macOS 10.11 (El Capitan). Not available on App Store; fine for desktop distribution. |

### APC UPS daemon (TCP client, 15 objects)

> All 15 objects connect to the **apcupsd** daemon over TCP (default
> `localhost:3551`) using a simple proprietary text protocol. The daemon itself
> can run on macOS — apcupsd has macOS installers. Implementation:
> `../conky/src/data/hardware/apcupsd.cc:179–254`, `apcupsd.h:30`. `apcupsd` is
> the init/connection object; the remaining 14 objects share the same
> `update_apcupsd` updater (`core.cc:1963–1999`).

| object | conky semantics (cite) | native macOS API | XRG ref | feasibility | priority | notes / decision |
|--------|------------------------|------------------|---------|-------------|----------|------------------|
| `apcupsd(host port)` | Initialise connection to apcupsd daemon at `host:port`. Default `localhost:3551`. Prints nothing. (`variables.yaml:70–76`; `apcupsd.cc:179–254`; `core.cc:1963–1966`) | `Foundation.Stream`/BSD socket: `getaddrinfo` + `connect` on a background actor (`ApcupsdDataSource`). Protocol: send null-terminated commands (`"status\n"`), read length-prefixed response lines. | none | 🟡 | P3 | apcupsd daemon available for macOS (separate install). Native TCP path: BSD `socket`/`connect` or `NWConnection` (Network.framework). All 14 data objects share one `ApcupsdDataSource` actor; `apcupsd` just supplies host+port config. |
| `apcupsd_cable` | UPS cable connection type string. (`variables.yaml:77–78`) | `ApcupsdDataSource.cable` field. | none | 🟡 | P3 | Shared actor; one TCP read per update interval. |
| `apcupsd_charge` | Battery charge percentage. (`variables.yaml:79–80`) | `ApcupsdDataSource.chargePercent` | none | 🟡 | P3 | — |
| `apcupsd_lastxfer` | Reason for last transfer to battery. (`variables.yaml:81–82`) | `ApcupsdDataSource.lastTransferReason` | none | 🟡 | P3 | — |
| `apcupsd_linev` | Nominal input voltage. (`variables.yaml:83–84`) | `ApcupsdDataSource.lineVoltage` | none | 🟡 | P3 | — |
| `apcupsd_load` | Current load percentage. (`variables.yaml:85–86`) | `ApcupsdDataSource.loadPercent` | none | 🟡 | P3 | — |
| `apcupsd_loadbar` | Bar showing current load. (`variables.yaml:87–88`) | Reuses `BarRenderer` with `ApcupsdDataSource.loadPercent / 100.0`. (`core.cc:1983–1985`) | none | 🟡 | P3 | Same bar/gauge/graph render primitives as `cpubar`/`cpugauge`/`cpugraph`. No new render code. |
| `apcupsd_loadgauge` | Gauge showing current load. (`variables.yaml:89–92`) | Reuses `GaugeRenderer` with same data. (`core.cc:1989–1991`) | none | 🟡 | P3 | — |
| `apcupsd_loadgraph` | History graph of load. (`variables.yaml:93–104`) | Reuses `GraphRenderer`/`GraphObject` with same data source. (`core.cc:1986–1988`) | none | 🟡 | P3 | Graph history via `GraphObject.history` same as `cpugraph`. |
| `apcupsd_model` | UPS model string. (`variables.yaml:105–106`) | `ApcupsdDataSource.model` | none | 🟡 | P3 | — |
| `apcupsd_name` | UPS user-defined name. (`variables.yaml:107–108`) | `ApcupsdDataSource.name` | none | 🟡 | P3 | — |
| `apcupsd_status` | Current status ("ONLINE", "ONBATT", etc.). (`variables.yaml:109–110`) | `ApcupsdDataSource.status` | none | 🟡 | P3 | — |
| `apcupsd_temp` | Internal UPS temperature. (`variables.yaml:111–112`) | `ApcupsdDataSource.temperature` | none | 🟡 | P3 | — |
| `apcupsd_timeleft` | Estimated runtime on battery. (`variables.yaml:113–114`) | `ApcupsdDataSource.timeLeft` | none | 🟡 | P3 | — |
| `apcupsd_upsmode` | UPS operating mode (e.g. "Stand Alone"). (`variables.yaml:115–116`) | `ApcupsdDataSource.upsMode` | none | 🟡 | P3 | — |

### Local mail counting (14 objects — mbox/maildir)

> All 14 mail-count objects scan local mbox or maildir directories. Registration:
> `core.cc:1154–1187` — all use `parse_local_mail_args`. Conky implementation:
> `src/data/network/mail.cc` (mbox: scan `From ` separator lines and
> header flags; maildir: enumerate `cur/` and `new/` subdirectories and decode
> filename flags). These are **local file reads only** — no network, no daemon.

| object | conky semantics (cite) | native macOS API | XRG ref | feasibility | priority | notes / decision |
|--------|------------------------|------------------|---------|-------------|----------|------------------|
| `mails(mailbox interval)` | Total message count in mailbox (mbox file or maildir directory). (`variables.yaml:1274–1282`) | `Foundation.FileManager` + mbox/maildir scan. Mbox: count `From ` prefix lines. Maildir: `cur/` + `new/` file count. | none | 🟢 | P3 | Both mbox and maildir are plain filesystem layouts — no special API needed. Niche on macOS where Mail.app uses a SQLite+envelope store, but portable. |
| `new_mails(mailbox interval)` | Unread mail count. Maildir: count files in `new/` subdirectory. Mbox: count messages without `Status: R` or `Status: RO` header. (`variables.yaml:1522–1528`) | Same scan; filter on seen-flag absence. | none | 🟢 | P3 | — |
| `seen_mails` | Count of messages with the Seen flag. (`variables.yaml:1985`) | Maildir: filename contains `S` flag (e.g. `...:2,FS`). Mbox: `Status: R`. | none | 🟢 | P3 | — |
| `unseen_mails` | Count of messages without the Seen flag. (`variables.yaml:2417`) | Complement of `seen_mails`. | none | 🟢 | P3 | — |
| `flagged_mails` | Count of messages with the Flagged flag. (`variables.yaml:658`) | Maildir filename `F` flag. | none | 🟢 | P3 | — |
| `unflagged_mails` | Count of unflagged messages. (`variables.yaml:2401`) | Complement. | none | 🟢 | P3 | — |
| `forwarded_mails` | Count of messages with Passed/Forwarded flag. (`variables.yaml:694`) | Maildir filename `P` flag. | none | 🟢 | P3 | — |
| `unforwarded_mails` | Count without Forwarded flag. (`variables.yaml:2409`) | Complement. | none | 🟢 | P3 | — |
| `replied_mails` | Count of messages with Replied flag. (`variables.yaml:1934`) | Maildir filename `R` flag. | none | 🟢 | P3 | — |
| `unreplied_mails` | Count without Replied flag. (`variables.yaml:2425`) | Complement. | none | 🟢 | P3 | — |
| `draft_mails` | Count of draft messages. (`variables.yaml:498`) | Maildir filename `D` flag. | none | 🟢 | P3 | — |
| `trashed_mails` | Count of trashed messages. (`variables.yaml:2381`) | Maildir filename `T` flag. | none | 🟢 | P3 | — |
| `mboxscan(-n N -fw W -sw W mbox)` | Print summary of N most recent mbox messages with from-width and subject-width columns. (`variables.yaml:1283–1292`; `core.cc:1190`) | Parse mbox file: find last N `From ` boundaries; extract `From:` and `Subject:` headers; truncate to column widths. Pure `Foundation.FileHandle`/`String` ops. | none | 🟢 | P3 | Requires mbox format (single-file). No maildir equivalent. `mboxscan` is a human-readable "recent mail" widget — niche on macOS. |

### IMAP / POP3 (remote mail, 4 objects)

| object | conky semantics (cite) | native macOS API | XRG ref | feasibility | priority | notes / decision |
|--------|------------------------|------------------|---------|-------------|----------|------------------|
| `imap_messages(host user pass ...)` | Count of all messages in IMAP folder. Args include host, user, pass, optional `-f folder`, `-p port`, `-i interval`, `-r retries`. Default port 143, folder INBOX. (`variables.yaml:1102–1113`; `core.cc:1580–1584`) | `URLSession` does **not** support IMAP. Requires `NWConnection` (Network.framework) + TLS + hand-rolled IMAP4rev1 client (RFC 3501). Minimum: send `AUTHENTICATE`/`LOGIN`, `SELECT INBOX`, `STATUS INBOX (MESSAGES)`, `LOGOUT`. | none | 🟡 | P3 | High implementation complexity for a P3 feature. `NWConnection` with TLS is the correct macOS primitive (replaces Conky's raw `getaddrinfo`/`connect`). **Defer to v3+ or consider a thin wrapper around `imaplib`-style exec call.** Plaintext port 143 still supported in Conky; v1 can support 143 only, TLS/993 in v2. |
| `imap_unseen(host user pass ...)` | Count of unseen messages in IMAP folder. Same args as `imap_messages`. (`variables.yaml:1114–1125`; `core.cc:1583–1584`) | Same `NWConnection` + IMAP client; use `STATUS INBOX (UNSEEN)` command. | none | 🟡 | P3 | Share one IMAP connection actor with `imap_messages`; both metrics from a single `STATUS` response. |
| `pop3_unseen(host user pass ...)` | Count of unread messages in POP3 inbox. (`variables.yaml:1895–1905`; `core.cc:1586–1588`) | `NWConnection` + POP3 (RFC 1939). Minimum: `USER`/`PASS`, then `STAT` (returns total count; POP3 has no unseen concept — use total minus previously-seen count tracked locally). | none | 🟡 | P3 | POP3 has no native "unseen" concept; `pop3_unseen` in Conky tracks a delta. This per-session state complicates the actor model. Defer alongside `imap_*`. |
| `pop3_used(host user pass ...)` | Total size (MiB) of POP3 inbox. (`variables.yaml:1906–1917`; `core.cc:1589–1590`) | `STAT` response gives total message count and total octets; divide by 1048576. | none | 🟡 | P3 | Simpler than `pop3_unseen` — no state tracking needed. |

### Network feeds (3 objects)

| object | conky semantics (cite) | native macOS API | XRG ref | feasibility | priority | notes / decision |
|--------|------------------------|------------------|---------|-------------|----------|------------------|
| `rss(uri interval action ...)` | Fetch and parse RSS/Atom feed. Actions: `feed_title`, `item_title(N)`, `item_desc(N)`, `item_titles`. One background thread per URI; interval in minutes. (`variables.yaml:1942–1956`; `core.cc:1808–1813` `BUILD_RSS`; also requires `BUILD_CURL`) | `URLSession.shared.dataTask(with: url)` on a `Task.detached` background actor; `Foundation.XMLParser` or custom SAX parser for RSS 2.0 + Atom 1.0 title/description fields. Cache parsed feed in `RssFeedDataSource` actor. | none | 🟡 | P3 | Needs `com.apple.security.network.client` entitlement (standard for any internet-accessing app). RSS action dispatch: `item_title(N)` / `item_desc(N)` are index args parsed from the object arg string. One `RssFeedDataSource` actor per URI (matching Conky's one-thread-per-URI model). |
| `github_notifications` | Number of unread GitHub notifications. Requires GitHub personal access token or OAuth. (`variables.yaml:769–770`; `core.cc:1806–1807` `BUILD_CURL`) | `URLSession.shared.data(from: URL("https://api.github.com/notifications"))` with `Authorization: token <tok>` header. Parse JSON array length. | none | 🟡 | P3 | Needs `com.apple.security.network.client` entitlement. Token storage: read from config `github_token` setting or macOS Keychain. No Conky upstream darwin.mm implementation. Rate limit: GitHub REST API v3 = 60 unauthenticated / 5000 authenticated req/hour; polling at 60s with auth is well within limits. |
| `ical(number file)` | Show SUMMARY of event number `N` (0-indexed, sorted by DTSTART) from an iCal/RFC 5545 `.ics` file. Past events skipped. (`variables.yaml:945–954`; `core.cc:1494–1499` `BUILD_ICAL`; `src/data/ical.cc` uses `libical`) | Two options: (a) `EventKit.EKEventStore` for Calendar.app-integrated calendars (requires user permission grant); (b) Custom minimal RFC 5545 parser for local `.ics` files (reads `BEGIN:VEVENT`, `SUMMARY:`, `DTSTART:` lines). **Recommended v1**: custom parser for local file (no permission, matches Conky semantics of file arg). | none | 🟡 | P3 | Conky takes a file path arg, not a Calendar.app calendar name. `libical` handles full iCal parsing; custom Swift parser for v1 needs only VEVENT/SUMMARY/DTSTART. DTSTART formats: `YYYYMMDD` (date only) and `YYYYMMDDTHHmmssZ` (datetime UTC). Sort by DTSTART, skip past events, return Nth SUMMARY. |

### Other services (3 objects)

| object | conky semantics (cite) | native macOS API | XRG ref | feasibility | priority | notes / decision |
|--------|------------------------|------------------|---------|-------------|----------|------------------|
| `irc(server channel ...)` | Live IRC channel monitor — maintains persistent TCP connection to IRC server, joins channel, buffers incoming messages, displays last N lines. (`variables.yaml:1134–1143`; `core.cc:1500–1503` `BUILD_IRC`) | `NWConnection` + IRC protocol state machine (RFC 1459/2812: NICK, USER, JOIN, PRIVMSG parsing). | none | 🔴 | P3 | **Drop for v1–v3.** IRC is a full-duplex chat protocol; implementing a compliant client in a monitoring widget is disproportionate effort for a niche use case. Users who want IRC in Conky almost certainly have a dedicated IRC client. Emit stub "irc not supported" string. |
| `journal(lines type)` | Display last N lines of the systemd journal, with optional type filter (system/user/runtime/local). (`variables.yaml:1144–1155`; `core.cc:2001–2004` `BUILD_JOURNAL`) | **No systemd on macOS.** Closest analog: `log show --last Xs --style syslog` subprocess via `Foundation.Process`. | none | 🔴 | P3 | **Drop as built-in object.** The `exec`/`execi` objects (already 🟢) cover this use case: `${execi 5 log show --last 5s --style syslog \| tail -3}`. Adding a dedicated `journal` object for macOS OSLog would require complex argument parsing for subsystem/category filtering — out of scope for v1–v3. Document the `exec` workaround in migration notes. |
| `mysql(query)` | Execute SQL query against MySQL server; print first field of first row. (`variables.yaml:1510–1515`; `core.cc:866–869` `BUILD_MYSQL`; `src/data/mysql.cc` uses libmysqlclient) | No MySQL client in Foundation/AppKit. Would require bundling `libmysqlclient` (C library, GPL-licensed) or `mysql-connector-c`. | none | 🟡 | P3 | **Gated on operator decision.** If operator approves bundling `libmysqlclient`: Swift C interop via bridging header is straightforward. If not: implement as `${execi 30 mysql -u user -e 'query'}` workaround. The GPL license of libmysqlclient conflicts with a potential MIT license (ADR-0003 Option 1) — significant constraint. |

---

### Summary for network services & feeds group

- **Objects in group**: 39 total (including `sip_status` from port-map.md grouping)
  - sip_status: 1
  - apcupsd family: 15 (`apcupsd` init + 14 data objects)
  - Local mail counting: 14 (`mails`, `new_mails`, `mboxscan`, + 11 maildir-flag counts)
  - IMAP/POP3: 4
  - Network feeds: 3 (`rss`, `github_notifications`, `ical`)
  - Other: 3 (`irc`, `journal`, `mysql`)
- **Feasibility breakdown**: 14× 🟢 · 23× 🟡 · 2× 🔴
- **Dropped objects**: `irc` (IRC protocol — too complex for monitoring widget), `journal` (systemd-only — use `exec` workaround)
- **Objects requiring operator decision**: `mysql` (GPL libmysqlclient conflicts with MIT license option from ADR-0003)
- **Key notes**:
  1. `sip_status` is the only object in this group with a **complete darwin.mm implementation** (`darwin.mm:1343–1511`). Swift port is a near-direct translation using weak-linked `csr_get_active_config()`.
  2. **No standalone `$curl` object exists** in Conky — libcurl is an internal transport library; port-map.md's mention refers to the `BUILD_CURL` dependency, not a user-visible object.
  3. **Local mail objects (13 objects)** are 🟢: mbox and maildir are plain filesystem formats, fully accessible via `Foundation.FileManager` + string parsing. Niche on macOS (Mail.app uses its own store), but portable.
  4. **apcupsd** (15 objects) uses a simple proprietary TCP text protocol (`apcupsd.cc:193–214` via `getaddrinfo`/`connect`). Swift implementation: `ApcupsdDataSource` actor using `NWConnection` or BSD sockets; apcupsd daemon itself has a macOS installer.
  5. **IMAP/POP3** (4 objects): `URLSession` does not support IMAP/POP3. Requires `NWConnection` (Network.framework) + hand-rolled protocol client. High complexity for P3 — defer to v3+.
  6. **`rss`** needs `URLSession` + `XMLParser` and `com.apple.security.network.client` entitlement.
  7. **`ical`**: recommended v1 approach = custom minimal RFC 5545 parser for local `.ics` file (no Calendar permission needed). EventKit for v2 if Calendar.app integration is desired.
  8. **`github_notifications`**: GitHub API token should be stored in macOS Keychain (not plaintext config).
- **New DataSources implied**:
  - `ApcupsdDataSource` — `NWConnection` actor, one per config'd host:port
  - `LocalMailDataSource` — `FileManager` scan actor, shared across all 14 mail-count objects
  - `RssFeedDataSource` — `URLSession.dataTask` actor, one per URI
  - `GitHubNotificationsDataSource` — `URLSession.dataTask` actor
  - `IcalDataSource` — file-read + minimal RFC 5545 parser actor

---

## Group: Music players (Group 18)

> Sources: `../conky/doc/variables.yaml` (entries: all `mpd_*`, `moc_*`, `cmus_*`, `xmms2_*`,
> `audacious_*` objects; also `if_mpd_playing`, `if_xmms2_connected` from conditionals group);
> `../conky/src/core.cc:1622–1800` (object registrations, `#ifdef BUILD_MPD/MOC/CMUS/XMMS2/AUDACIOUS`);
> `../conky/src/data/audio/mpd.cc` (TCP connection to MPD daemon, `mpd_host` default "localhost",
> `mpd_port` default 6600, `mpd.cc:160–161`);
> `../conky/src/data/audio/libmpdclient.cc` (TCP + UNIX socket implementation);
> `../conky/src/data/audio/moc.cc:67–82` (IPC = `popen("mocp -i", "r")`);
> `../conky/src/data/audio/cmus.cc:69–82` (IPC = `popen("cmus-remote -Q 2>/dev/null", "r")`);
> `../conky/src/data/audio/audacious.cc:37,103–106` (D-Bus via `dbus_g_bus_get(DBUS_BUS_SESSION)`);
> `../conky/src/data/audio/xmms2.cc` (`core.cc:1713–1766 #ifdef BUILD_XMMS2`; D-Bus GLib).
>
> **IPC summary per player family**:
> - **MPD**: TCP socket to `mpd_host:mpd_port` (default `localhost:6600`) using the plain-text MPD
>   wire protocol (`mpd.cc:160–161` via `libmpdclient`). MPD is a cross-platform daemon; Homebrew
>   formula `mpd` runs on macOS. Protocol is line-based text: connect → receive `OK MPD <ver>` →
>   send command → parse lines until `OK`. No Linux-specific IPC. Swift: `NWConnection` TCP.
> - **cmus**: POSIX `popen("cmus-remote -Q", "r")` → parse key-value output (`cmus.cc:69–82`).
>   cmus has macOS Homebrew builds; `cmus-remote` CLI is identical on macOS. `Foundation.Process`
>   replaces `popen`.
> - **MOC**: POSIX `popen("mocp -i", "r")` (`moc.cc:67`). MOC is a Linux/BSD console player;
>   no macOS port exists. `mocp` binary unavailable → all 16 🔴 drop.
> - **XMMS2**: D-Bus session bus IPC via GLib (`core.cc:1713–1766`). D-Bus is not available on
>   macOS. All 19 `xmms2_*` objects → 🔴 drop.
> - **Audacious**: D-Bus IPC via `dbus_g_bus_get(DBUS_BUS_SESSION)` (`audacious.cc:103–106`).
>   All 14 `audacious_*` objects → 🔴 drop.
>
> **macOS "Now Playing" API assessment**: No public Apple API reads system-wide now-playing state
> from an arbitrary media player. `MPNowPlayingInfoCenter.default()` is write-only for the current
> app (not a system-wide read API). Private `MediaRemote.framework` (`MRMediaRemoteGetNowPlayingInfo`)
> works but is undocumented, subject to revocation, and violates the native-only constraint.
> Conclusion: no viable system-wide Now Playing remap. MPD and cmus are the only viable paths.
> Music.app integration is possible via `${exec osascript -e 'tell application "Music" to ...'}`.
>
> **Summary**: 84 objects — 35× 🟡 (MPD 19 + cmus 16, all P3) · 49× 🔴 (MOC 16 + XMMS2 19 + Audacious 14).
> **Correction to conditionals group (iter 15)**: `if_mpd_playing` was marked 🔴 there, but MPD
> runs on macOS → should be upgraded to 🟡 P3 consistent with `mpd_*` objects.

---

### MPD objects (19 objects — all 🟡 P3)

> All 19 share one `MPDDataSource` actor that runs `status` + `currentsong` commands per update.
> `mpd_bar`/`mpd_percent` reuse `BarRenderer` — zero new render code.
> `mpd_smart` = artist - title if both known; title alone if only title; filename basename otherwise.

| object | conky semantics (cite) | native macOS API | XRG ref | feasibility | priority | notes / decision |
|--------|------------------------|------------------|---------|-------------|----------|------------------|
| `mpd_artist` | Current track artist from `currentsong` `Artist:` field; max-len arg (`variables.yaml:mpd_artist`; `core.cc:1632–1633`) | `MPDDataSource` TCP query, parse `Artist:` | none | 🟡 | P3 | Requires MPD daemon (`brew install mpd`). Max-len via `mpd_set_maxlen` macro (`core.cc:1623–1629`). |
| `mpd_albumartist` | Album artist tag (`variables.yaml:mpd_albumartist`; `core.cc:1634–1635`; `AlbumArtist:` field) | Same `MPDDataSource` | none | 🟡 | P3 | |
| `mpd_album` | Album name (`variables.yaml:mpd_album`; `core.cc:1653–1654`; `Album:`) | Same | none | 🟡 | P3 | |
| `mpd_title` | Track title (`variables.yaml:mpd_title`; `core.cc:1636–1637`; `Title:`) | Same | none | 🟡 | P3 | |
| `mpd_date` | Track date/year (`variables.yaml:mpd_date`; `core.cc:1638–1639`; `Date:`) | Same | none | 🟡 | P3 | |
| `mpd_comment` | Track comment tag (`variables.yaml:mpd_comment`; `core.cc:1640–1641`; `Comment:`) | Same | none | 🟡 | P3 | |
| `mpd_track` | Track number (`variables.yaml:mpd_track`; `core.cc:1646–1647`; `Track:`) | Same | none | 🟡 | P3 | |
| `mpd_name` | Stream name for radio streams (`variables.yaml:mpd_name`; `core.cc:1648–1649`; `Name:`) | Same | none | 🟡 | P3 | Empty for local files. |
| `mpd_file` | Full file path of current track (`variables.yaml:mpd_file`; `core.cc:1650–1651`; `file:` from `currentsong`) | Same | none | 🟡 | P3 | |
| `mpd_elapsed` | Elapsed time formatted as `M:SS` (`variables.yaml:mpd_elapsed`; `core.cc:1644–1645`; `elapsed:` float from `status`) | Format elapsed seconds | none | 🟡 | P3 | `elapsed:` is a float (e.g. `42.831`). |
| `mpd_length` | Total track length as `M:SS` (`variables.yaml:mpd_length`; `core.cc:1645`; `duration:` from `status`) | Format duration seconds | none | 🟡 | P3 | |
| `mpd_percent` | Elapsed percentage `[0–100]` int (`variables.yaml:mpd_percent`; `core.cc:1652`, `mpd_percentage` callback) | `elapsed / duration × 100` | none | 🟡 | P3 | |
| `mpd_bar([h,w])` | Horizontal progress bar driven by elapsed/duration (`variables.yaml:mpd_bar`; `core.cc:1658–1659`, `mpd_barval` callback) | Reuses `BarRenderer` | none | 🟡 | P3 | Zero new render code — same pattern as `cpubar`. |
| `mpd_vol` | MPD mixer volume `[0–100]` or empty if disabled (`variables.yaml:mpd_vol`; `core.cc:1655`; `volume:` from `status`) | Parse `volume:` field; -1 → empty string | none | 🟡 | P3 | |
| `mpd_bitrate` | Bitrate in kbps (`variables.yaml:mpd_bitrate`; `core.cc:1656`; `bitrate:` from `status`) | Parse `bitrate:` field | none | 🟡 | P3 | |
| `mpd_status` | Status string (`variables.yaml:mpd_status`; `core.cc:1657`; `state:` from `status`) | `play`→"Playing", `pause`→"Paused", `stop`→"Stopped" | none | 🟡 | P3 | |
| `mpd_random` | "On"/"Off" for random mode (`variables.yaml:mpd_random`; `core.cc:1642`; `random:` from `status`) | `random: 1` → "On", `random: 0` → "Off" | none | 🟡 | P3 | |
| `mpd_repeat` | "On"/"Off" for repeat mode (`variables.yaml:mpd_repeat`; `core.cc:1643`; `repeat:` from `status`) | `repeat: 1` → "On", `repeat: 0` → "Off" | none | 🟡 | P3 | |
| `mpd_smart(max)` | Smart format: artist - title; title alone if artist empty; filename basename otherwise (`variables.yaml:mpd_smart`; `core.cc:1660–1663`, `print_mpd_smart`) | Priority string logic from cached fields | none | 🟡 | P3 | Pure string logic, no extra IPC. |

### `MPDDataSource` design sketch

```swift
// One singleton actor per host:port. All 19 mpd_* objects share it.
actor MPDDataSource {
    let host: String   // mpd_host config (default "localhost")
    let port: UInt16   // mpd_port config (default 6600)
    let password: String?  // mpd_password config

    private(set) var artist = "", albumArtist = "", album = "", title = ""
    private(set) var date = "", comment = "", track = "", name = "", file = ""
    private(set) var elapsed = 0.0, duration = 0.0, volume = -1, bitrate = 0
    private(set) var status = "Stopped", random = false, repeat_ = false

    func update() async {
        // 1. Open TCP connection via NWConnection to host:port
        // 2. Read greeting line: "OK MPD <version>"
        // 3. If password set: send "password <pwd>\n", read "OK\n"
        // 4. Send "command_list_begin\nstatus\ncurrentsong\ncommand_list_end\n"
        // 5. Parse lines until "OK" (separate status and currentsong responses)
        // 6. Close connection
    }
}
// MPD wire protocol is plain ASCII text. command_list_begin/end batches two queries
// into one TCP round-trip. libmpdclient.cc:50-91 confirms line-based read/write.
```

---

### cmus objects (16 objects — all 🟡 P3)

> IPC: `Foundation.Process` running `/usr/bin/env cmus-remote -Q`; parse key-value stdout.
> `cmus-remote -Q` output format (from `cmus.cc:69–82`):
> `status playing`, `file /path/to/track`, `duration 253`, `position 42`,
> `tag artist Name`, `tag title Name`, `tag album Name`, etc.
> One `CmusDataSource` per object instance; runs process each update cycle.

| object | conky semantics (cite) | native macOS API | XRG ref | feasibility | priority | notes / decision |
|--------|------------------------|------------------|---------|-------------|----------|------------------|
| `cmus_state` | Player state string (`variables.yaml:cmus_state`; `core.cc:1686`; `status` line) | Parse `status <state>` | none | 🟡 | P3 | Requires cmus (`brew install cmus`). |
| `cmus_file` | Current file path (`variables.yaml:cmus_file`; `core.cc:1687`; `file <path>`) | Parse `file` line | none | 🟡 | P3 | |
| `cmus_title` | Title tag (`variables.yaml:cmus_title`; `core.cc:1688`; `tag title`) | Parse `tag title` line | none | 🟡 | P3 | |
| `cmus_artist` | Artist tag (`variables.yaml:cmus_artist`; `core.cc:1689`; `tag artist`) | Parse `tag artist` line | none | 🟡 | P3 | |
| `cmus_album` | Album tag (`variables.yaml:cmus_album`; `core.cc:1690`; `tag album`) | Parse `tag album` line | none | 🟡 | P3 | |
| `cmus_date` | Date tag (`variables.yaml:cmus_date`; `core.cc:1708`; `tag date`) | Parse `tag date` line | none | 🟡 | P3 | |
| `cmus_genre` | Genre tag (`variables.yaml:cmus_genre`; `core.cc:1707`; `tag genre`) | Parse `tag genre` line | none | 🟡 | P3 | |
| `cmus_track` | Track number tag (`variables.yaml:cmus_track`; `core.cc:1706`; `tag tracknumber`) | Parse `tag tracknumber` line | none | 🟡 | P3 | |
| `cmus_aaa` | Smart format: "artist - album - title" or filename (`variables.yaml:cmus_aaa`; `core.cc:1705`) | Priority string logic from parsed fields | none | 🟡 | P3 | Pure string logic. |
| `cmus_totaltime` | Total duration formatted H:MM:SS or M:SS (`variables.yaml:cmus_totaltime`; `core.cc:1691`; `duration <secs>`) | Format `duration` integer | none | 🟡 | P3 | |
| `cmus_timeleft` | Time remaining = `duration - position` formatted (`variables.yaml:cmus_timeleft`; `core.cc:1692`) | `duration - position` | none | 🟡 | P3 | |
| `cmus_curtime` | Elapsed time formatted M:SS (`variables.yaml:cmus_curtime`; `core.cc:1693`; `position <secs>`) | Format `position` integer | none | 🟡 | P3 | |
| `cmus_percent` | Elapsed percentage `[0–100]` (`variables.yaml:cmus_percent`; `core.cc:1694`; `position/duration`) | `position / duration × 100` | none | 🟡 | P3 | |
| `cmus_progress([h,w])` | Horizontal bar driven by `cmus_percent` (`variables.yaml:cmus_progress`; `core.cc:1709`) | Reuses `BarRenderer` | none | 🟡 | P3 | Zero new render code. |
| `cmus_random` | "On"/"Off" for shuffle (`variables.yaml:cmus_random`; `core.cc:1694`; `set shuffle <bool>`) | `set shuffle true` → "On" | none | 🟡 | P3 | cmus uses "shuffle", not "random". |
| `cmus_repeat` | "On"/"Off" for repeat (`variables.yaml:cmus_repeat`; `core.cc:1704`; `set repeat <bool>`) | `set repeat true` → "On" | none | 🟡 | P3 | |

---

### MOC objects (16 objects — all 🔴 drop)

> IPC: `popen("mocp -i", "r")` (`moc.cc:67`). MOC has no macOS port; `mocp` unavailable on macOS.

| object | decision |
|--------|----------|
| `moc_state`, `moc_file`, `moc_title`, `moc_artist`, `moc_song`, `moc_album` | 🔴 Drop — `mocp` binary unavailable on macOS. |
| `moc_totaltime`, `moc_timeleft`, `moc_curtime`, `moc_totalsec`, `moc_cursec` | 🔴 Drop. |
| `moc_bitrate`, `moc_avgbitrate`, `moc_rate` | 🔴 Drop. |
| `moc_percent`, `moc_bar` | 🔴 Drop. |

---

### XMMS2 objects (19 objects — all 🔴 drop)

> IPC: D-Bus session bus via GLib (`core.cc:1713–1766 #ifdef BUILD_XMMS2`). D-Bus is Linux-only.

| object | decision |
|--------|----------|
| `xmms2_artist`, `xmms2_album`, `xmms2_title`, `xmms2_genre`, `xmms2_comment` | 🔴 Drop — D-Bus IPC, Linux only. |
| `xmms2_url`, `xmms2_tracknr`, `xmms2_bitrate`, `xmms2_date`, `xmms2_id` | 🔴 Drop. |
| `xmms2_duration`, `xmms2_elapsed`, `xmms2_size`, `xmms2_status` | 🔴 Drop. |
| `xmms2_percent`, `xmms2_bar` | 🔴 Drop. |
| `xmms2_smart`, `xmms2_playlist`, `xmms2_timesplayed` | 🔴 Drop. |

---

### Audacious objects (14 objects — all 🔴 drop)

> IPC: D-Bus session bus via GLib `dbus_g_bus_get(DBUS_BUS_SESSION)` (`audacious.cc:103–106`).
> Same constraint as XMMS2.

| object | decision |
|--------|----------|
| `audacious_status`, `audacious_title`, `audacious_filename` | 🔴 Drop — D-Bus + GLib, Linux only. |
| `audacious_length`, `audacious_length_seconds` | 🔴 Drop. |
| `audacious_position`, `audacious_position_seconds` | 🔴 Drop. |
| `audacious_bitrate`, `audacious_frequency`, `audacious_channels` | 🔴 Drop. |
| `audacious_main_volume`, `audacious_playlist_length`, `audacious_playlist_position` | 🔴 Drop. |
| `audacious_bar` | 🔴 Drop. |

---

### Summary for music players group (Group 18)

- **Objects in group**: 84 total (MPD 19 + cmus 16 + MOC 16 + XMMS2 19 + Audacious 14)
- **Feasibility breakdown**: 0× 🟢 · 35× 🟡 · 49× 🔴
- **35× 🟡 P3**: All MPD + all cmus — both require optional daemons installable via Homebrew
- **49× 🔴 drop**: MOC (no macOS binary), XMMS2 + Audacious (D-Bus IPC, Linux-only)
- **Cross-reference correction**: `if_mpd_playing` (conditionals group, iter 15) was 🔴;
  MPD runs on macOS → upgrade to 🟡 P3 consistent with `mpd_*` objects.
  `if_xmms2_connected` remains 🔴 (D-Bus, Linux-only).
- **No system-wide Now Playing remap**: no public macOS API reads now-playing from arbitrary
  apps. Private `MediaRemote.framework` violates native-only constraint.
- **New DataSources implied**:
  - `MPDDataSource` — singleton actor per host:port; `NWConnection` TCP to `localhost:6600`;
    MPD wire protocol `status` + `currentsong` batched via `command_list`
  - `CmusDataSource` — `Foundation.Process` running `cmus-remote -Q`; key-value parse;
    no new render code

---
