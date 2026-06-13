# Port map — Conky object → native macOS source (parity matrix, SEED)

> **The detailed, completed matrix now lives in `docs/parity-matrix.md`** —
> per-object feasibility, native API, XRG reference, and priority. This file
> remains the grouped high-level overview.

Conky exposes **429 documented objects** (counted from
`../conky/doc/variables.yaml`). This file is a **seed**: it groups them and
points each group at the native macOS API that should back it, plus the XRG
reference where one exists. The planning loop (`ralph/`) fills in the
per-object detail (feasible? native API? priority? notes), and an operator
promotes the result here.

Legend — **Feasibility**: 🟢 native API exists · 🟡 partial / needs work ·
🔴 Linux-specific, likely drop or stub · ⚪ TBD. **Priority**: P0 (skeleton),
P1 (core), P2 (rich), P3 (long tail).

> Source of truth for object names/semantics: `../conky/doc/variables.yaml`.
> Source of truth for config settings: `../conky/doc/config_settings.yaml`.

## Layout & formatting objects  — P0/P1
`alignc alignr color colorN font fontN goto offset voffset hr stippled_hr tab
 outlinecolor shadecolor shadecolor blink lowercase uppercase startcase
 lines words rstrip scroll combine eval template/templateN`
- **Source:** none (pure rendering/template directives). Implemented in
  `TextTemplate` + `Renderer`. 🟢 P0–P1.

## CPU  — P1
`cpu cpubar cpugauge cpugraph cpugovernor loadavg loadgraph freq freq2 freq_g
 processes running_processes running_threads threads`
- **Native:** `host_processor_info` / `host_statistics` (Mach) for per-core
  load; `sysctl hw.cpufrequency`/`hw.ncpu`; `getloadavg(3)`; `proc_listpids`.
- **XRG ref:** `Data Miners/XRGCPUMiner.m`. 🟢

## Memory  — P1
`mem memmax memperc membar memgauge memgraph memfree memavail memwired
 memactive meminactive memdirty memlaundry memeasyfree buffers cached
 shmem swap swapmax swapperc swapbar swapfree legacymem free_bufcache
 free_cached memwithbuffers* memdirty`
- **Native:** `host_statistics64(HOST_VM_INFO64)` (`vm_statistics64`),
  `sysctl vm.swapusage`, `xsw_usage`.
- **XRG ref:** `Data Miners/XRGMemoryMiner.m`. 🟢 (some Linux-only fields 🔴)

## Network  — P1
`addr addrs addrs v6addrs downspeed downspeedf downspeedgraph upspeed upspeedf
 upspeedgraph totaldown totalup iface gw_iface gw_ip if_up if_gw nameserver
 wireless_* tcp_ping tcp_portmon read_tcp read_udp`
- **Native:** `getifaddrs(3)`, `sysctl net.route`/`PF_ROUTE` for throughput,
  CoreWLAN (`CWInterface`) for wireless, `SCNetworkReachability` /
  Network.framework, `route` table for gateway.
- **XRG ref:** `Data Miners/XRGNetMiner.m`. 🟢/🟡

## Disk / filesystem  — P1/P2
`fs_bar fs_free fs_free_perc fs_size fs_type fs_used fs_used_perc diskio
 diskio_read diskio_write diskiograph* disk_protect ioscheduler laptop_mode`
- **Native:** `statfs(2)`/`getmntinfo(3)` for fs; IOKit (`IOBlockStorageDriver`
  statistics) for disk I/O.
- **XRG ref:** `Graph Views/XRGDiskView.m`. 🟢 fs / 🟡 diskio (`ioscheduler`,
  `laptop_mode`, `disk_protect` are Linux 🔴)

## Battery / power  — P2
`battery battery_bar battery_percent battery_power_draw battery_short
 battery_status battery_time apm_* pb_battery`
- **Native:** IOKit `IOPSCopyPowerSourcesInfo` / `IOPMCopyBatteryInfo`.
- **XRG ref:** `Data Miners/XRGBatteryMiner.m`. 🟢 (`apm_*` 🔴)

## Thermal / sensors / fans  — P2
`acpitemp acpifan acpiacadapter adt746xcpu adt746xfan hddtemp hwmon hwmonbar
 i2c i2cbar i8k_* ibm_* sony_fanspeed platform platformbar voltage_mv
 voltage_v smapi* temperature`
- **Native:** SMC keys via IOKit (`AppleSMC`), `IOReport`/`IOHIDEventSystem`
  for temps & fans on Apple Silicon.
- **XRG ref:** `Data Miners/XRGTemperatureMiner.m`. 🟡 (many are Linux/ThinkPad
  hardware-specific 🔴; map to the closest native sensor)

## GPU  — P2
`nvidia nvidiabar nvidiagauge nvidiagraph`
- **Native:** IOKit `IOAccelerator` / `IORegistry` GPU stats; Metal device
  query. NVIDIA-specific names → generic GPU on Apple hardware.
- **XRG ref:** `Data Miners/XRGGPUMiner.m`. 🟡

## Processes / "top"  — P2
`top top_io top_mem top_time pid_* cmdline_to_pid uptime uptime_short
 user_names user_number user_terms user_time user_times`
- **Native:** `proc_pidinfo`/`libproc`, `sysctl kern.proc`, `utmpx` for users.
- **XRG ref:** `Data Miners/XRGProcessMiner.m`. 🟢/🟡 (per-pid `pid_vm*` fields
  partly Linux `/proc`-shaped 🔴)

## Time / date / misc system  — P0/P1
`time tztime utime format_time uptime* kernel machine nodename nodename_short
 sysname distribution platform conky_version conky_build_arch version
 entropy_* desktop* monitor* keyboard_layout key_* mouse_speed updates
 no_update if_updatenr`
- **Native:** `Date`/`strftime`, `uname(3)`, `sysctl kern.*`,
  `SecRandomCopyBytes` (entropy), CoreGraphics for displays/monitors,
  `TISCopyCurrentKeyboardLayoutInputSource`. 🟢 (some 🔴)

## Exec / scripting / Lua  — P1
`exec execi execp execpi execbar execgauge execgraph execibar execigauge
 execigraph texeci texecpi lua lua_parse lua_bar lua_gauge lua_graph`
- **Native:** `Process`/`posix_spawn` for exec; embedded Lua for `lua*`
  (gated on ADR-0002). 🟢 exec / ⚪ lua (decision-dependent)

## Network services & feeds  — P3
`curl rss imap_* pop3_* mails mboxscan *_mails github_notifications ical irc
 journal mysql sip_status apcupsd_*`
- **Native:** URLSession (curl/rss/github), mail via IMAP/POP over URLSession
  or libetpan. Many are niche. 🟡/⚪ P3.

## Music players  — P3 (likely drop or reduce)
`mpd_* xmms2_* audacious_* cmus_* moc_*`
- These target Linux media players. macOS equivalent: Music.app /
  `nowplaying`/MediaRemote, or drop. 🔴 mostly → 🟡 if remapped to macOS Now
  Playing. Low priority.

## Audio mixer  — P2/P3
`mixer mixerbar mixerl mixerlbar mixerr mixerrbar if_mixer_mute
 pa_* (PulseAudio) if_pa_*`
- **Native:** CoreAudio (`AudioObjectGetPropertyData`) for volume/mute.
  PulseAudio-specific names → CoreAudio. 🟡 (`pa_*` Linux 🔴)

## Conditionals & flow  — P1
`if_empty if_existing if_match if_mounted if_running if_up if_gw if_smapi*
 if_mpd_playing if_xmms2_connected if_mixer_mute if_pa_* else endif`
- **Source:** evaluated in `TextTemplate`; predicates backed by the relevant
  data source. 🟢 core conditionals / 🔴 player- and Linux-specific ones.

## Text utilities & images  — P2
`cat catp head tail lines words to_bytes iconv_start iconv_stop image
 sysctlbyname format_time gid_name uid_name`
- **Native:** Foundation string/file APIs; `image` → NSImage/CoreGraphics;
  `sysctlbyname` → direct `sysctlbyname(3)` passthrough. 🟢

---

### How to use this during the port
1. The loop expands a group into a per-object table row (name, native API,
   feasibility, priority, notes) citing `variables.yaml` and the XRG miner.
2. Linux-only objects get an explicit decision: **stub** (return empty/`n/a`),
   **remap** (closest native equivalent), or **drop** (document it).
3. Priorities feed `ROADMAP.md` phase ordering.
