# Planning backlog

Queue of planning leads. The loop picks the highest-value not-done item each
iteration, handles ONE, marks it done, and adds any new leads it discovers.
Status: `[ ]` todo · `[~]` in progress · `[x]` done.

## High priority (do first)
- [x] **ADR-0001 perf spike spec.** Full spec written in `decisions.md` and
      `PLAN.md §5`. Two artifacts (Conky text-console + Swift/AppKit spike),
      four metrics (CPU%, wakeups/s, energy impact, RSS), explicit pass criteria.
      Recommendation: Option 1 (fresh Swift), conditional on spike results.
      ⚠️ REQUIRES OPERATOR ACTION to actually build and measure.
- [x] **ADR-0002 config survey.** Surveyed all 4 shipped configs + `config_settings.yaml`
      + `lua.yaml`. Evidence written to `decisions.md § ADR-0002`. Summary: config
      format is always Lua, but typical configs use only static table literal +
      long string literal — Lua-subset parser covers these without a VM. Recommendation:
      Option 3 (native format v1 + conkyrc shim using Lua-subset parser, then embed
      Lua 5.4 in v2 for full compat). Config settings taxonomy written (core/X11-drop/
      defer tiers). ⚠️ REQUIRES OPERATOR: corpus survey to validate 80% coverage claim.
      Status: SUPPORTED-pending-corpus.
- [x] **Parity matrix: layout/formatting group.** 26 objects fully mapped in
      `parity-matrix.md`. 25× 🟢, 1× 🟡 (blink). RenderContext struct shape
      identified as foundational arch output. All citations from `variables.yaml`
      + `core.cc` + `template.cc`.
- [x] **Parity matrix: CPU group.** 18 objects mapped in `parity-matrix.md`. 12× 🟢,
      3× 🟡 (freq/freq_g/running_processes), 3× 🔴 (cpugovernor/freq2/running_threads).
      Key APIs: `host_processor_info(PROCESSOR_CPU_LOAD_INFO)`, `getloadavg()`,
      `processor_set_statistics(PROCESSOR_SET_LOAD_INFO)`, `proc_pidinfo(PROC_PIDTASKINFO)`.
      Apple Silicon freq note: `HW_CPU_FREQ` returns 0; use `hw.perflevel0.maxfreq`.
      All four `top_*` variants share one `TopProcessDataSource` pass.

## Medium priority
- [x] **Spec RenderContext + TextTemplate engine shape.** Full spec written in
      `PLAN.md §2.1`. Covers: 4-phase pipeline (parse→evaluate→measure→draw),
      `RenderContext` struct (6 fields, all cited), `RenderFragment` enum replacing
      Conky's SPECIAL_CHAR+sidecar model, `ConkyObject` protocol, two-pass per-line
      algorithm for `alignr`/`alignc` using `CTLineGetTypographicBounds`, and
      subsystem boundary diagram. Key citations: `conky.cc:620–672,929,935,1144–1549`,
      `specials.h:43–70`, `text_object.h:111–129`, `template.cc:164–243`.
      New leads: `ObjectState` dict for scroll/blink, font-metrics empirical check.
- [x] **Spec DesktopWindow placement.** Full spec written in `PLAN.md §2.2`. Covers:
      9-position alignment grid → `NSScreen.visibleFrame` computation; window type →
      `NSWindowLevel` + `NSWindowCollectionBehavior` mapping (`desktop` = desktopWindowLevel
      + canJoinAllSpaces+stationary, `override` → unsupported/fall back); window hints →
      macOS properties; XRG transparent-window pattern (clearColor + opaque=false +
      alphaValue=0.99); draggable/snap-to-edge for `alignment=none`; LSUIElement=true
      agent-app model; sizing (min/max width/height). Key new finding: `NSScreen.visibleFrame`
      is the correct workarea analog (excludes menu bar + Dock). Sources: `gui.cc:106–138`,
      `conky.cc:328–329,883–907`, `config_settings.yaml:338–352,457–492`,
      `XRGGraphWindow.m:77,133–134,151–152,276–284,901–913,960,1051–1100`,
      `XRG-Info.plist:48`.
      ⚠️ REQUIRES OPERATOR: test desktop window level on macOS 14+ (5 checks in PLAN.md §2.2).
- [x] **`ObjectState` dict design.** Full spec written in `PLAN.md §2.4`. Conclusion:
      no separate dict needed — `BlinkObject`, `ScrollObject`, and `GraphObject` are
      Swift classes (reference types) stored in `TemplateNode.dataObject(ConkyObject)`.
      The class instance IS the stable identity; mutable properties (`visible`, `start`,
      `wait`, `history`) persist across update cycles because only the reference is
      copied when the value-type `TemplateNode` is copied. Key Conky findings: (1) blink's
      `static int visible` is shared across ALL blink instances — per-instance `visible`
      is the correct Swift fix; (2) scroll's `start` counts byte offsets in Conky —
      Swift uses Unicode scalar offsets instead; (3) `graph_data` lives on `special_node`
      with auto-scaling via `scale`/`scaled` fields.
      Sources: `common.cc:844–861`, `scroll.cc:78–203`, `specials.h:75–97`, `variables.yaml`.
- [x] **Spec TextTemplate grammar.** Full grammar spec written in `PLAN.md §2.3`.
      7 directive families enumerated with citations. v1/v2 scope table finalized.
      Key findings: (1) template expansion is a pre-pass (template.cc:166–243), not
      an object type; (2) `#RRGGBB` bare shorthand triggers at `core.cc:408` — special
      case in tokenizer, not in `construct_text_object`; (3) brace nesting counts
      brl/brr to handle `${if_match ${cpu} > 50}` style (`core.cc:2148–2157`);
      (4) env-var lookup precedes object dispatch (`core.cc:2179–2185`); (5) unknown
      objects emit literal `${name}` passthrough (`core.cc:2219–2223`); (6) `scroll`
      and `combine` deferred to P2 pending `ObjectState` dict design.
      New leads: named-color table scope (v1 ~100 names vs. v2 full 750), `ObjectState`
      dict design (still open — needed for `scroll` and `blink`).
- [x] **Study `../conky/src/data/os/` Darwin code** — Effectively superseded: darwin.mm
      was cited in 10+ parity-matrix iterations (iters 1, 4, 6, 7, 8, 9, 10, 12, 21, 26).
      Every section surveyed: CPU (`darwin.mm:218–256`), memory (`darwin.mm:431–630`),
      network (`darwin.mm:639–768`), disk stub (`darwin.mm:1108–1110`), battery stubs
      (`darwin.mm:1012–1028,1113–1115`), thermal stubs (`darwin.mm:1007,1031`),
      time (`darwin.mm:369–382`), SIP (`darwin.mm:1341–1511`). No residual leads.
- [x] **Parity matrix: remaining groups** (umbrella lead from early loop) — All individual
      group leads have been completed and marked [x] above. All 18 port-map.md groups have
      parity-matrix rows. Umbrella lead is fully resolved.
- [x] **Parity matrix: pid_* + cmdline_to_pid group.** All 41 objects mapped in
      `parity-matrix.md`. 30× 🟢, 2× 🟡, 9× 🔴. Key findings: (1) ALL pid_* objects in
      Conky are 100% Linux `/proc/<pid>/`-based (`proc.cc` — no Darwin paths exist);
      (2) macOS libproc.h covers most fields: `proc_pidinfo(PROC_PIDTASKALLINFO)` provides
      parent/uid/gid/nice/state/threads/vmsize/vmrss/cpu-time in one call; (3) `proc_pid_rusage
      (RUSAGE_INFO_V4)` provides I/O byte counters (macOS 10.9+); (4) `sysctl(KERN_PROCARGS2)`
      is the macOS approach for cmdline and environ (mirrors how `ps` works on macOS);
      (5) 9 Linux-only objects dropped: 7 vm segment fields (VmPeak/Lck/Data/Stk/Exe/Lib/PTE
      — no macOS public API), 2 fs credential fields (fsuid/fsgid — NFS concept, no macOS equiv);
      (6) `pid_vmhwm` is 🟡 P3 (requires `task_for_pid-allow` entitlement, restricted).
      DataSource: no persistent actor; per-object `libproc.h` call at render time + per-update
      PID-keyed cache as P2 opt. Sources: `proc.cc:1–991`, `proc.h`, `core.cc:1287–1422`,
      `variables.yaml` (cmdline_to_pid + pid_chroot through pid_write).
- [x] **Parity matrix: misc system objects.** 15 objects mapped. 4× 🟢, 3× 🟡, 8× 🔴.
      Key findings: (1) all 4 entropy objects are 🔴 — macOS Fortuna CSPRNG deliberately
      hides pool state; `darwin.mm:1118–1124` confirms stubs; (2) all 3 desktop/virtual-
      desktop objects are 🔴 — X11 EWMH only, private SkyLight API is not an option;
      (3) `monitor`/`monitor_number` are 🟢 P2 via `NSScreen.screens` (AppKit); (4)
      `keyboard_layout` is 🟢 P2 via `TISCopyCurrentKeyboardInputSource()` +
      `kTISPropertyLocalizedName` (Carbon.framework) + change notification; (5)
      `key_caps_lock` is 🟢 P2 via `CGEventSourceFlagsState(kCGEventSourceStateCombinedSessionState,
      kCGEventFlagMaskAlphaShift)` — no entitlement needed; (6) `key_num_lock`/`key_scroll_lock`
      are 🟡 P3 — no standard key on Apple keyboards, IOHIDManager for external keyboards;
      (7) `mouse_speed` is 🔴 — private IOHIDSystem property only, and X11 threshold concept
      has no macOS analog; (8) `distribution` is 🟡 P2 remap — `sysctlbyname("kern.osproductversion")`
      → "macOS X.Y.Z". Sources: `core.cc:875–883,1275–1279,1430,1882–1889`,
      `x11.cc:1065–1095,1416–1470`, `entropy.cc:64–94`, `darwin.mm:1118–1127`,
      `linux.cc:2826–2883`, `variables.yaml`.
- [x] **Parity matrix: audio mixer group.** 13 new rows in `parity-matrix.md`.
      6× 🟡 (mixer family — CoreAudio `kAudioDevicePropertyVolumeScalar` remap, element 0/1/2 for
      master/left/right, fallback to master if per-channel not supported); 7× 🔴 (all `pa_*` — PulseAudio
      D-Bus daemon, no macOS equivalent). `if_mixer_mute` + `if_pa_*` cross-referenced from conditionals
      group (not re-counted). `AudioVolumeDataSource` singleton actor: event-driven via
      `AudioObjectAddPropertyListener`, no polling; re-init on `kAudioHardwarePropertyDefaultOutputDevice`
      change. v1 = default output device only (named arg ignored). `mixerbar/l/r` reuse existing bar
      renderer — no new render code. Sources: `mixer.cc:59–151`, `mixer.h`, `core.cc:1259–1272,2007–2042`,
      `variables.yaml:1374–1415,1661–1674`.
- [x] **Parity matrix: network services & feeds group.** 39 objects mapped in
      `parity-matrix.md` (Group 17). 14× 🟢 · 23× 🟡 · 2× 🔴. Key findings:
      (1) no standalone `$curl` object exists — libcurl is an internal transport
      library, not a user-visible Conky object; (2) `sip_status` is 🟢 P2 with a
      complete `darwin.mm:1343–1511` implementation using weak-linked
      `csr_get_active_config()`; (3) all 13 local mail-count objects are 🟢 —
      mbox/maildir are plain filesystem formats; (4) `irc` and `journal` are 🔴
      drop (IRC too complex for a widget, systemd-only); (5) `mysql` gated on
      operator license decision (libmysqlclient is GPL, conflicts with MIT ADR-0003
      option); (6) IMAP/POP3 require `NWConnection` + hand-rolled protocol clients
      — high complexity for P3, defer to v3+; (7) `rss`/`github_notifications`/`ical`
      are 🟡 P3 via `URLSession`+`XMLParser`/JSON. Sources: `core.cc:866,1136,1154–1190,
      1494–1503,1580–1590,1806–1813,1963–1999,2001–2004`, `apcupsd.cc:179–254`,
      `darwin.mm:1341–1511`, `variables.yaml`.
- [x] **Parity matrix: music players group.** 84 objects mapped in `parity-matrix.md` (Group 18).
      0× 🟢 · 35× 🟡 · 49× 🔴. Key findings: (1) MPD (19 objects) is 🟡 P3 — cross-platform TCP
      daemon runs on macOS via `brew install mpd`; `MPDDataSource` uses `NWConnection` + MPD wire
      protocol `status`+`currentsong` commands; (2) cmus (16 objects) is 🟡 P3 — macOS Homebrew
      build exists; `Foundation.Process("cmus-remote -Q")` is POSIX-identical; (3) MOC (16 objects)
      is 🔴 drop — no macOS port, `mocp` binary unavailable; (4) XMMS2 (19) + Audacious (14) are
      🔴 drop — D-Bus session bus IPC (`audacious.cc:103–106`, `core.cc:1713–1766`), Linux-only;
      (5) No public macOS API reads system-wide now-playing from arbitrary apps — private
      `MediaRemote.framework` violates native-only constraint; (6) `if_mpd_playing` in conditionals
      group (iter 15) was 🔴 — correction: should be 🟡 P3 (MPD runs on macOS). New DataSources:
      `MPDDataSource`, `CmusDataSource`. Sources: `mpd.cc:160–161`, `cmus.cc:69–82`, `moc.cc:67`,
      `audacious.cc:103–106`, `core.cc:1622–1800`, `variables.yaml`.
- [x] **Parity matrix: memory group.** 28 objects fully mapped in `parity-matrix.md`.
      19× 🟢, 4× 🟡 (`legacymem`, `buffers`, `cached`, `memavail`), 5× 🔴 (Linux/FreeBSD-specific).
      Key APIs: `host_statistics64(HOST_VM_INFO64)`, `sysctl(HW_MEMSIZE)`, `sysctl(VM_SWAPUSAGE)`.
      Key findings: (1) `pages_stolen` correction required for accurate `wire_count`/`memwired`;
      (2) `memwithbuffers = mem` on macOS; (3) FreeBSD-guarded `memactive`/`meminactive`/`memwired`
      are freely available via `HOST_VM_INFO64` and should be exposed without the guard;
      (4) `MemoryDataSource` needs only 3 Mach/sysctl calls per update.
      Sources: `darwin.mm:431–630`, `XRGMemoryMiner.m:82–123`, `core.cc:696–701,1193–1257,1470–1483`.
- [x] **Parity matrix: network group.** 21 objects mapped in `parity-matrix.md`. 14× 🟢,
      3× 🟡 (`addrs`, `v6addrs`, `wireless_freq`), 4× 🔴 (`wireless_link_*` × 4).
      Key APIs: `getifaddrs()` → `struct if_data` (`ifi_ibytes`/`ifi_obytes`) for all
      speed/total/address objects; `CoreWLAN` (`CWInterface`) for wireless.
      Key findings: (1) `wireless_ap/bitrate/essid/mode` labeled "Linux only" in docs but
      fully implemented in `darwin.mm` via CoreWLAN; (2) `wireless_link_qual*` zeroed on
      Darwin — no CoreWLAN equivalent; (3) `wireless_ap` clarification needed: `hardwareAddress`
      (interface MAC) vs `bssid` (AP MAC); (4) `wireless_freq` coarse (band only) pending
      SDK check. Two `⚠️ REQUIRES OPERATOR ACTION` items added (bssid vs hardwareAddress;
      CWChannel.centerFrequency in macOS 13+).
      Sources: `darwin.mm:639–768`, `XRGNetMiner.m:187–233`, `core.cc:514–544,843–852,1078–1087,1513–1544`, `variables.yaml`.
- [x] **Parity matrix: disk group.** 17 objects mapped in `parity-matrix.md`. 8× 🟢
      (all `fs_*` via `statfs(2)` + `f_fstypename`), 6× 🟡 (`diskio*` — needs IOKit,
      Conky has darwin.mm stub at darwin.mm:1108–1110), 1× 🟡 P3 (`hddtemp` remap to
      IOKit SMART/SMC), 2× 🔴 (`disk_protect`, `ioscheduler` — Linux-only, drop).
      Key finding: `update_diskio()` is a stub on darwin; no XRG disk miner exists.
      IOKit `IOBlockStorageDriver` statistics is the correct native approach.
      Sources: `darwin.mm:1108–1110`, `diskio.h:36–60`, `diskio.cc:139–157`, `fs.cc:137–166`,
      `fs.h:36–44`, `core.cc:739–751,1002–1017`, `variables.yaml`.
      ⚠️ REQUIRES OPERATOR: `ioreg -l -c IOBlockStorageDriver` to confirm IOKit stat key names.
- [x] **Parity matrix: battery group.** 10 objects mapped in `parity-matrix.md`. 8× 🟢,
      1× 🟡 (`battery_power_draw` — IOKit semi-private Amperage+Voltage for watts), 2× 🔴
      (`apm_battery_life`/`apm_battery_time` — FreeBSD/OpenBSD only, drop). Key finding:
      all darwin battery functions are stubs (`darwin.mm:1012–1028, 1113–1115`); XRG is the
      sole native reference. Two-layer API: public `IOPSCopyPowerSourcesInfo()` for all
      status/percent/time values; IOKit `IOPMPowerSource` registry for Amperage+Voltage
      (watts). `pb_battery` confirmed 🟢 P2 — Apple-specific legacy object, same data
      source, different status-string formatter.
- [x] **Parity matrix: thermal/sensor group.** 26 objects mapped in `parity-matrix.md`. All 26×
      🔴 (Linux-only hardware interfaces: ACPI, sysfs hwmon/I2C/platform, Dell i8k, IBM ThinkPad,
      Apple PPC adt746x, Sony laptop). Conky's darwin.mm has only stubs (`darwin.mm:1007,1031`).
      Key finding: XRG has TWO thermal paths — Intel (SMCInterface via IOKit `AppleSMC`, APSL-licensed,
      `XRGTemperatureMiner.m:81`; SMCSensors.fanValues for fan speed) and Apple Silicon
      (IOHIDEventSystem with `kHIDUsage_AppleVendor_TemperatureSensor`, `XRGAppleSiliconSensorMiner.m:50–88`).
      Proposed three macOS-native extension objects: `cpu_temp`, `fan_speed(N)`, `fan_count` (all 🟡 P2-P3).
      ⚠️ REQUIRES OPERATOR: verify Apple Silicon fan speed API (`IOServiceGetMatchingService("AppleSMC")`
      on AS hardware vs. IOHIDEventSystem fan usage page).
- [x] **`wireless_ap` bssid vs hardwareAddress clarification.** Resolved (iter 21):
      `darwin.mm:648` uses `[interface hardwareAddress]` — a semantic bug (returns adapter
      own MAC, not AP BSSID). Swift implementation must use `CWInterface.bssid` (AP MAC,
      available macOS 10.7+). macOS 10.15+ requires location permission + wifi-info
      entitlement for BSSID access. Parity-matrix row and network summary both updated.
- [x] **Parity matrix: GPU group.** All 4 conky objects + 28 sub-attributes mapped.
      6× 🟢 (gpuutil/memused/memfree/memmax/memutil/modelname via IOKit kIOAcceleratorClassName),
      4× 🟡 (gputemp/fanspeed/fanlevel delegate to ThermalDataSource; driverversion needs
      operator IOKit check), 18× 🔴 (all clock freqs, perf levels, membwutil, videoutil,
      pcieutil, gputempthreshold, ambienttemp, imagequality — no public macOS API).
      Key finding: nvidiabar/nvidiagauge/nvidiagraph reuse bar/gauge/graph renderers with
      zero GPU-specific rendering code. GPUDataSource design mirrors XRGGPUMiner.m pattern.
      Sources: `darwin.mm` (zero GPU code), `XRGGPUMiner.m:136–265`, `variables.yaml:1541–1652`,
      `core.cc:1913–1959`.
      Two ⚠️ REQUIRES OPERATOR ACTION items: (1) `ioreg -l -c IOAccelerator | grep -i version`
      for driverversion keys; (2) `ioreg -l -c IOAccelerator | grep -i utiliz` for videoutil.
- [x] **Parity matrix: time & date group.** 7 objects mapped in `parity-matrix.md`. All 7×
      🟢. P0: `time`, `utime`, `tztime`, `uptime`, `uptime_short`. P1: `format_time`.
      P3: `updates`. Key findings: (1) use `strftime()` via Swift `import Darwin` for v1
      format-code parity — no strftime→ICU conversion needed; (2) `uptime` must use
      `sysctl(CTL_KERN, KERN_BOOTTIME)` not `ProcessInfo.systemUptime` (sleep-time
      semantics differ); (3) `tztime` can replicate Conky's `setenv`/`tzset` approach
      in v1, migrate to `Foundation.TimeZone` in v2; (4) `format_time` depends on
      `times_in_seconds=true` config setting. `user_names/user_terms/user_time/user_times`
      are Linux-only (`core.cc:1549` `#if __linux__`) — added to separate users/sysinfo lead.
      Sources: `timeinfo.cc`, `darwin.mm:369–382`, `common.cc:378–424`, `core.cc:1485–1548`.
- [x] **Parity matrix: users & system-info group.** 15 objects mapped. 9× 🟢 (sysname,
      kernel, machine, nodename, nodename_short, conky_version, conky_build_arch, uid_name,
      gid_name — all POSIX/uname(2)/compile-time), 5× 🟡 (user_names/number/terms/time/times —
      utmpx.h available in macOS 15.4 SDK but runtime behavior in modern launchd sessions
      unknown), 1× 🔴 (version — DragonFly only, drop). Key findings: (1) `user_*` are
      `#if defined(__linux__)` in Conky but macOS `utmpx.h` provides identical `getutxent()`/
      `getutxline()` API with `USER_PROCESS=7`, `ut_name`, `ut_line`, `ut_tv.tv_sec`; (2)
      uid_name/gid_name use POSIX `getpwuid()`/`getgrgid()` — no platform guard in Conky,
      directly portable; (3) conky_version is a compile-time constant, never polled.
      Sources: `common.cc:110–111,612–641`, `data/user.cc:39–81`, `data/users.cc:38–230`,
      `core.cc:1149–1150,1285–1286,1384–1386,1484,1549–1572`, `variables.yaml`, macOS
      `MacOSX15.4.sdk/usr/include/utmpx.h`.
      ⚠️ REQUIRES OPERATOR ACTION: run `getutxent()` snippet in Terminal.app + SSH to verify
      macOS utmpx database is populated; if always empty, downgrade user_* from 🟡 to 🔴.
- [x] **Parity matrix: exec/lua group.** 17 objects mapped. 12× 🟢 (all exec objects —
      pure POSIX `fork/exec` via `Foundation.Process`), 5× 🟡 (all lua objects — ADR-0002
      v2 prerequisite, require embedded Lua 5.4 VM). Key findings: (1) all 12 exec objects
      share one `ExecDataSource` actor with three variation axes (interval, threaded,
      output-rendering); (2) `execp`/`texecpi`/`lua_parse` share recursive
      `TextTemplate.evaluate` path — depth guard required; (3) execp output-hash caching
      (`exec.cc:233–248`) worth replicating in Swift to avoid idle re-parse overhead;
      (4) `texeci` non-blocking model maps cleanly to Swift `Task.detached` + actor isolation;
      (5) Lua `conky_` prefix rule (`llua.h:40`, `llua.cc:413–418`) must be preserved exactly.
      Sources: `variables.yaml`, `exec.cc`, `exec.h`, `llua.cc`, `llua.h`, `core.cc:919–1001,1815–1869`.

## Low priority / later
- [x] **ADR-0003 name brainstorm** + license analysis. Name recommendation: **Vigil** (alternatives: Argus, Sentinel). License: MIT if Option 1; GPL-3.0 if Option 2. Evidence: Conky is GPL-3.0 (`../conky/COPYING`, `../conky/LICENSE.md`); XRG is GPL-2.0 (`../XRG/LICENSE`); BSD license is historical Torsmo-only. Fresh Swift rewrite = license-free choice. Full evidence + operator spot-check items in `decisions.md § ADR-0003`. `PLAN.md §1` updated.
- [x] **Roadmap Phase detail breakdowns.** Full 5-phase roadmap written into
      `PLAN.md §4`. Each phase has an explicit entry gate, per-task breakdown
      with API citations, and verifiable success criteria. Synthesized from
      parity matrix (all 12 major groups), subsystem specs (§2.1–2.3), and
      ADR recommendations (§1). Key gates: Phase 0→1 gated on ADR-0001 spike;
      Phase 4→5 gated on ADR-0003 name decision. Three Phase 4 ⚠️ OPERATOR
      items carried forward from individual parity-matrix iterations.
- [x] **Parity matrix: text-utils group (layout/formatting objects).** Audited (iter 21).
      `lowercase`, `uppercase`, `startcase`, `rstrip`, `lines`, `words`, `scroll`,
      `combine`, `blink`, `hr`, `stippled_hr`, `eval`, `templateN` were all already in
      the matrix (layout/formatting group, iter 3). Three omissions filled: added `head`,
      `tail`, `catp` rows to parity-matrix.md File-reading utilities section. `head`/`tail`
      🟢 P1 (POSIX fgets/fread with nextcheck caching + FIFO; `tailhead.cc:154–165`);
      `catp` 🟢 P2 (file read + recursive TextTemplate.evaluate; `misc.cc:77–87`).
- [x] **Parity matrix: text utilities & images group (remaining objects).** 6 objects mapped
      in `parity-matrix.md` (Group 16). 4× 🟢, 2× 🟡, 0× 🔴. Key findings: (1) `cat` is
      `fread()`-only with no template evaluation — differs from `catp`, `head`, `tail`;
      (2) `to_bytes` wraps a sub-template (arg is `extract_variable_text_internal(arg)`, not a
      literal); (3) `iconv_start`/`iconv_stop` map POSIX `iconv(3)` (available on macOS) to a
      `iconvDescriptor: iconv_t?` field on `RenderContext` — P3, low utility on macOS; (4) `image`
      produces `RenderFragment.image(...)` for out-of-band draw pass with Y-axis flip (X11 top-left
      → AppKit bottom-left); (5) `sysctlbyname` is a capability gain — `#ifdef __FreeBSD__` in
      Conky but `sysctlbyname(3)` works identically on Darwin; expose it. Sources: `misc.cc:43–75`,
      `common.cc:1000–1023`, `iconv_tools.cc:109–155`, `conky-imlib2.cc:301–303`,
      `freebsd.cc:757–781`, `core.cc:862–890,1894–1897`, `variables.yaml:220,955,962,1080,2196,2333`.
- [ ] **Parity matrix: feeds/music/mixer groups.** RSS/Atom (`rss`), MPD music player
      objects, ALSA mixer objects — low value until v2+ roadmap is planned; mostly 🔴 drops.
- [x] **Spec DesktopWindow placement.** (duplicate — see medium priority section, marked done)
- [x] **Parity matrix: conditionals group.** 17 objects mapped. 9× 🟢 (`else`,
      `endif`, `if_empty`, `if_match`, `if_existing`, `if_mounted`, `if_running`,
      `if_up`, `if_updatenr`), 2× 🟡 (`if_gw` → SystemConfiguration, `if_mixer_mute`
      → CoreAudio), 6× 🔴 (`if_mpd_playing`, `if_pa_*` × 3, `if_smapi_bat_installed`,
      `if_xmms2_connected` — Linux/daemon-specific, drop). Key architectural finding:
      `else`/`endif` are parse-time markers consumed by a `push_ifblock`-equivalent
      stack — not present in the final `TemplateNode` tree. `if_empty`/`if_match`
      require recursive `TextTemplate.evaluate` from within `ConkyConditional.test(data:)`.
      Sources: `text_object.cc:90–181`, `core.cc:854–860,1107–1147,1520–1566`,
      `common.cc:713–761`, `algebra.cc:42–258`, `net_stat.cc:529–570`, `darwin.mm:395–411`.
