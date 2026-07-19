# Lahey — object port progress

> **GENERATED from `PROGRESS.jsonl` — do not edit by hand.** Run `python3 scripts/regen_progress.py` to refresh.

**246 tracked** — ✅ done 231 · ⏭️ deferred 15

Status legend: ✅ done  🟡 partial  ⬜ todo  ⏭️ deferred  🚧 blocked

## battery

| object | status | pri | native API | note |
|---|---|---|---|---|
| `battery` | ✅ done | P2 | IOPSCopyPowerSourcesInfo (kIOPSIsChargingKey + state) | BatterySource; darwin.mm:1012-1015 stub; status+percent string |
| `battery_bar` | ✅ done | P2 | IOPSCopyPowerSourcesInfo (kIOPSCurrentCapacityKey) | BatterySource; darwin.mm:1026-1028 stub |
| `battery_percent` | ✅ done | P2 | IOPSCopyPowerSourcesInfo (kIOPSCurrentCapacityKey) | BatterySource; darwin.mm:1017-1020 stub |
| `battery_power_draw` | ✅ done | P3 | IOPMPowerSource registry Amperage(mA)*Voltage(mV)/1e6 | watts %.1f; public IOPS lacks voltage so read IOPMPowerSource registry Amperage+Voltage (XRGBatteryMiner.m:74-108), abs() unsigned; linux scale linux.cc:2417 |
| `battery_short` | ✅ done | P2 | IOPSCopyPowerSourcesInfo (kIOPSIsChargingKey + state) | BatterySource; C/D/F/N/E codes; common.cc:818-821 |
| `battery_status` | ✅ done | P3 | IOPS kIOPSPowerSourceStateKey + IsChargingKey | extend BatterySource: charging/discharging/charged/not present string; darwin uses IOPowerSources (battery.cc remapped) | DONE: extended BatterySource via IOPSGetPowerSourceDescription (canonicalStatus + kIOPSTimeTo{Empty,FullCharge}Key) |
| `battery_time` | ✅ done | P3 | IOPS kIOPSTimeToEmptyKey / kIOPSTimeToFullChargeKey (minutes) | extend BatterySource: time remaining h:mm; -1 = calculating; charged shows nothing | DONE: extended BatterySource via IOPSGetPowerSourceDescription (canonicalStatus + kIOPSTimeTo{Empty,FullCharge}Key) |

## color

| object | status | pri | native API | note |
|---|---|---|---|---|
| `outlinecolor` | ✅ done | P3 | ObjectValue.outlineColor -> NSAttributedString strokeColor | core.cc:1458 new_outline; renderer applies negative strokeWidth (-2) so text is filled+outlined; nil arg clears |
| `shadecolor` | ✅ done | P3 | ObjectValue.shadeColor -> NSShadow | core.cc:1451 new_shadecolor; renderer applies NSShadow offset (1,-1) in shade color to subsequent text runs; nil arg clears |

## conditional

| object | status | pri | native API | note |
|---|---|---|---|---|
| `if_gw` | ✅ done | P2 | reuse GatewaySource (default route exists) | IfGwCondition; !gatewayInterface.isEmpty; core.cc:1564 gateway_exists → !!gw_info.count (linux.cc:447-450) |
| `if_match` | ✅ done | P2 | evaluateIfMatch (Foundation string ops); algebra.cc:243-288 | IfMatchCondition; sub-template eval + compare; <,>,<=,>=,==,!= on Double or quoted strings |
| `if_mixer_mute` | ✅ done | P3 | MixerSource mute via kAudioDevicePropertyMute | done; IfMixerMuteCondition; MixerSource.isMuted via kAudioDevicePropertyMute (default output), fallback volume==0; core.cc:1271 mixer.cc:103 |
| `if_mounted` | ✅ done | P2 | getmntinfo (reuse DiskSource.mounts); darwin.mm:395-411 | IfMountedCondition; checks DiskSource.mounts[path] != nil |
| `if_running` | ✅ done | P1 | sysctl KERN_PROC_ALL p_comm names (ProcessSource.processNames); top.cc:131-146 | IfRunningCondition; processNames Set<String> populated in ProcessSource.refresh() |
| `if_up` | ✅ done | P1 | getifaddrs IFF_UP|IFF_RUNNING (NetworkSource.upInterfaces); net_stat.cc:540-562 | IfUpCondition; upInterfaces Set<String> tracked per-tick in NetworkSource.refresh() |
| `if_updatenr` | ✅ done | P3 | UpdateCounter value/resetPeriod | common.cc updatenr_iftest: total % updatereset == N-1; updatereset = max if_updatenr arg precomputed from template at Engine init (matches set_updatereset parse-time) |

## cpu

| object | status | pri | native API | note |
|---|---|---|---|---|
| `cpu` | ✅ done | P1 | host_processor_info(PROCESSOR_CPU_LOAD_INFO) | total only; per-core cpuN todo |
| `cpubar` | ✅ done | P2 | host_processor_info |  |
| `cpugauge` | ✅ done | P2 | host_processor_info |  |
| `cpugraph` | ✅ done | P2 | host_processor_info |  |
| `loadavg` | ✅ done | P1 | getloadavg(3) |  |
| `loadgraph` | ✅ done | P2 | getloadavg(3) / ProcessInfo.processorCount | GraphObject; 1-min load normalized by ncpu → 0..1 clamped; common.cc:520-524 |
| `freq2` | ⏭️ deferred | P4 | per-core MHz | Intel Power Gadget (GetIAFrequency / BUILD_IPGFREQ; darwin.mm:1060-1076) — discontinued by Intel 2023, Intel-only, no Apple Silicon equivalent. Matrix:122 = Drop/stub N/A. OPERATOR: drop or stub N/A. |

## cpufreq

| object | status | pri | native API | note |
|---|---|---|---|---|
| `freq` | ✅ done | P2 | sysctl CTL_HW/HW_CPU_FREQ; AS fallback: sysctlbyname hw.perflevel0.maxfreq | CPUFreqSource; emits 0 on macOS 15 AS (no public freq sysctl exposed); darwin.mm:1087-1101 |
| `freq_g` | ✅ done | P2 | sysctl CTL_HW/HW_CPU_FREQ; AS fallback: sysctlbyname hw.perflevel0.maxfreq | CPUFreqSource; hz/1e9 with %.2f format; darwin.mm:1098 |

## disk

| object | status | pri | native API | note |
|---|---|---|---|---|
| `fs_bar` | ✅ done | P2 | statfs(2) | reuses usedFraction; fs.cc:258 |
| `fs_bar_free` | ✅ done | P3 | DiskSource freePerc -> .bar | bar of FREE space (inverse of fs_bar); reuse DiskBarObject with free fraction |
| `fs_free` | ✅ done | P1 | statfs(2) f_bavail | f_bavail*f_bsize (non-root available); fs.cc:152 |
| `fs_free_perc` | ✅ done | P2 | statfs(2) | f_bavail/f_blocks; fs.cc:268 |
| `fs_size` | ✅ done | P1 | statfs(2) f_blocks*f_bsize | fs.cc:150 |
| `fs_type` | ✅ done | P2 | statfs(2) f_fstypename | macOS branch fs.cc:169-179 |
| `fs_used` | ✅ done | P1 | statfs(2) f_blocks/f_bfree | DiskSource via getmntinfo; arg is mountpoint (default /); fs.cc:149-158 |
| `fs_used_perc` | ✅ done | P1 | statfs(2) | (f_blocks-f_bfree)/f_blocks; fs.cc:272 |

## diskio

| object | status | pri | native API | note |
|---|---|---|---|---|
| `diskio` | ✅ done | P2 | IOKit IOBlockStorageDriver Statistics (Bytes Read+Written) delta | DiskIOSource; darwin.mm:1108-1110 was a stub; bsdDeviceName via whole-disk IOMedia child (Whole=true); aggregate under key "" |
| `diskio_read` | ✅ done | P2 | IOKit IOBlockStorageDriver 'Bytes (Read)' delta | DiskIOSource; same IOKit pass as diskio |
| `diskio_write` | ✅ done | P2 | IOKit IOBlockStorageDriver 'Bytes (Written)' delta | DiskIOSource; same IOKit pass as diskio |
| `diskiograph` | ✅ done | P3 | IOKit (reuse DiskIOSource) | GraphObject sampling diskIO.devices[""].totalRate; aggregate only |
| `diskiograph_read` | ✅ done | P3 | IOKit (reuse DiskIOSource) | GraphObject sampling diskIO.devices[""].readRate |
| `diskiograph_write` | ✅ done | P3 | IOKit (reuse DiskIOSource) | GraphObject sampling diskIO.devices[""].writeRate |

## display

| object | status | pri | native API | note |
|---|---|---|---|---|
| `desktop` | ✅ done | P4 | private CGS active space index | Ported via private CGS Spaces API (CGSMainConnectionID + CGSCopyManagedDisplaySpaces, dlsym-resolved, graceful headless fallback). Main display's Space list: index=current Space 1-based, count=Space count. Operator-adopted private API per re-seed. |
| `desktop_number` | ✅ done | P4 | private CGS CGSCopyManagedDisplaySpaces count | Ported via private CGS Spaces API (CGSMainConnectionID + CGSCopyManagedDisplaySpaces, dlsym-resolved, graceful headless fallback). Main display's Space list: index=current Space 1-based, count=Space count. Operator-adopted private API per re-seed. |
| `monitor` | ✅ done | P3 | NSScreen index containing the window | conky: monitor conky runs on. Native macOS IS the display server (never 'Not running in X'); report index of NSScreen the DesktopWindow is on (0-based) | DONE: DisplaySource via NSScreen (count=screens.count; index=firstIndex(of: NSScreen.main)); core.cc:1275-1276 / x11.cc:1065-1084 |
| `monitor_number` | ✅ done | P3 | NSScreen.screens.count | number of monitors; NSScreen.screens.count | DONE: DisplaySource via NSScreen (count=screens.count; index=firstIndex(of: NSScreen.main)); core.cc:1275-1276 / x11.cc:1065-1084 |
| `desktop_name` | ⏭️ deferred | P4 | Space name (none -- Spaces unnamed) | macOS Spaces are unnamed by default; even the private CGS API yields no user-facing name. OPERATOR DECIDE: stub (empty/index string) vs drop (unregister). |

## exec

| object | status | pri | native API | note |
|---|---|---|---|---|
| `execbar` | ✅ done | P2 | reuse runShell (Exec.swift); parse numeric stdout 0..100 -> .bar | ExecBarObject; getBarNum (exec.cc:202-218): sscanf-like parse, clamp [0,100], 0.0 on failure; fraction = barnum/100 |
| `execgauge` | ✅ done | P2 | reuse runShell; numeric stdout -> .gauge | ExecGaugeObject; same getBarNum as execbar (exec.cc:964 same execbarval callback) |
| `execgraph` | ✅ done | P2 | reuse runShell; numeric stdout -> .graph (stateful history) | ExecGraphObject final class; history keyed by command; capacity=60 default; exec.cc:973-978 |
| `execibar` | ✅ done | P3 | reuse runShell + interval cache (like ExeciObject) -> .bar | exec.cc:953-985: interval|bar/gauge/graph; same execbarval get_barnum; parseExeciArg cache keyed by command |
| `execigauge` | ✅ done | P3 | reuse runShell + interval cache -> .gauge | exec.cc:953-985: interval|bar/gauge/graph; same execbarval get_barnum; parseExeciArg cache keyed by command |
| `execigraph` | ✅ done | P3 | reuse runShell + interval cache -> .graph | exec.cc:953-985: interval|bar/gauge/graph; same execbarval get_barnum; parseExeciArg cache keyed by command |
| `execp` | ✅ done | P2 | runShell + render output as sub-template | exec.cc:230-257 fill_p with obj->parse: command output fed through extract_variable_text_internal+generate_text_internal; ExecpObject registry back-ref |
| `execpi` | ✅ done | P2 | interval-cached runShell + render output as sub-template | execp + interval cache; raw output cached per command, re-parsed each tick so inner ${time} stays live (exec.cc:230-257) |
| `texeci` | ✅ done | P3 | background DispatchQueue runShell + interval cache | core.cc:988 texeci obj->thread=true parse=false; TexeciObject runs command async so a slow command never stalls the tick; returns cached output each tick |
| `texecpi` | ✅ done | P3 | texeci + render output as sub-template | core.cc:995 texecpi thread=true parse=true; TexeciObject(parseOutput:true) renders cached output via registry back-ref like execpi |

## format

| object | status | pri | native API | note |
|---|---|---|---|---|
| `color` | ✅ done | P0 | n/a (render directive) |  |
| `colorN` | ✅ done | P1 | n/a (render directive) | color0..color9 palette |

## lua

| object | status | pri | native API | note |
|---|---|---|---|---|
| `lua` | ✅ done | P2 | embedded Lua (system liblua via pkg-config) + LuaState | ADR-0002 v2: call conky_<fn>(args) -> string; lua_load loads scripts; matches conky llua.cc convention (conky_<name> functions). Lua is a build dep (brew install lua), same as conky's find_package(Lua REQUIRED). lua_*_hook draw callbacks (Cairo/X11) not ported. |
| `lua_bar` | ✅ done | P2 | embedded Lua (system liblua via pkg-config) + LuaState | ADR-0002 v2: call conky_<fn> -> 0..100 -> bar; lua_load loads scripts; matches conky llua.cc convention (conky_<name> functions). Lua is a build dep (brew install lua), same as conky's find_package(Lua REQUIRED). lua_*_hook draw callbacks (Cairo/X11) not ported. |
| `lua_gauge` | ✅ done | P2 | embedded Lua (system liblua via pkg-config) + LuaState | ADR-0002 v2: call conky_<fn> -> 0..100 -> gauge; lua_load loads scripts; matches conky llua.cc convention (conky_<name> functions). Lua is a build dep (brew install lua), same as conky's find_package(Lua REQUIRED). lua_*_hook draw callbacks (Cairo/X11) not ported. |
| `lua_graph` | ✅ done | P2 | embedded Lua (system liblua via pkg-config) + LuaState | ADR-0002 v2: call conky_<fn> -> 0..100 -> graph; lua_load loads scripts; matches conky llua.cc convention (conky_<name> functions). Lua is a build dep (brew install lua), same as conky's find_package(Lua REQUIRED). lua_*_hook draw callbacks (Cairo/X11) not ported. |
| `lua_parse` | ✅ done | P2 | embedded Lua (system liblua via pkg-config) + LuaState | ADR-0002 v2: call conky_<fn> then render result as conky.text; lua_load loads scripts; matches conky llua.cc convention (conky_<name> functions). Lua is a build dep (brew install lua), same as conky's find_package(Lua REQUIRED). lua_*_hook draw callbacks (Cairo/X11) not ported. |

## memory

| object | status | pri | native API | note |
|---|---|---|---|---|
| `buffers` | ✅ done | P3 | constant 0 on darwin | darwin.mm never sets info.buffers (no buffered-mem concept on macOS) -> faithfully 0B |
| `cached` | ✅ done | P3 | constant 0 on darwin | darwin.mm never sets info.cached -> faithfully 0B (macOS has no separate page cache stat here) |
| `free_bufcache` | ✅ done | P3 | constant 0 on darwin (MemUnsetObject) | Set only in linux.cc:267-268; Darwin update_meminfo never populates -> MemUnsetObject() -> 0B. Registered in Engine.swift. |
| `free_cached` | ✅ done | P3 | constant 0 on darwin (MemUnsetObject) | Set only in linux.cc:267-268; Darwin update_meminfo never populates -> MemUnsetObject() -> 0B. Registered in Engine.swift. |
| `legacymem` | ✅ done | P3 | MemorySource.usedBytes (check darwin) | free(1)-style used memory; darwin.mm does not set info.legacymem explicitly -> if unset defaults 0; verify vs common.cc, DEFER if fidelity unclear |
| `mem` | ✅ done | P1 | host_statistics64 + sysctl HW_MEMSIZE |  |
| `memactive` | ✅ done | P2 | host_statistics64 active_count * pagesize | MemorySource.activeBytes; darwin.mm:616 |
| `memavail` | ✅ done | P3 | constant 0 on darwin | darwin.mm update_meminfo never sets info.memavail (Linux /proc/meminfo only) -> faithfully 0 -> humanBytes(0)=0B |
| `membar` | ✅ done | P2 | host_statistics64 |  |
| `memdirty` | ✅ done | P3 | constant 0 on darwin | darwin.mm never sets info.memdirty (Linux only) -> faithfully 0B |
| `memeasyfree` | ✅ done | P2 | MemorySource.freeBytes | darwin.mm:620 info.memeasyfree = info.memfree = memmax-mem = free_count*pagesize; identical to ${memfree} |
| `memfree` | ✅ done | P1 | host_statistics64 |  |
| `memgauge` | ✅ done | P2 | host_statistics64 |  |
| `memgraph` | ✅ done | P2 | host_statistics64 |  |
| `meminactive` | ✅ done | P2 | host_statistics64 inactive_count * pagesize | MemorySource.inactiveBytes; darwin.mm:616 |
| `memlaundry` | ✅ done | P3 | constant 0 on darwin | darwin.mm never sets info.memlaundry (FreeBSD only) -> faithfully 0B |
| `memmax` | ✅ done | P1 | sysctl HW_MEMSIZE |  |
| `memperc` | ✅ done | P1 | host_statistics64 |  |
| `memwired` | ✅ done | P2 | host_statistics64 wire_count * pagesize | MemorySource.wiredBytes; pages_stolen correction omitted (no IOKit call); darwin.mm:534 |
| `memwithbuffers` | ✅ done | P2 | MemorySource.usedBytes | darwin.mm:619 info.memwithbuffers = info.mem; on macOS identical to ${mem}. humanBytes(used) |
| `memwithbuffersbar` | ✅ done | P3 | reuse membar -> .bar(percent/100) | darwin.mm:619 memwithbuffers==mem so fraction == mem fraction; render like membar |
| `memwithbuffersgraph` | ✅ done | P3 | reuse memgraph history -> .graph | darwin.mm:619 memwithbuffers==mem; same percent history as memgraph |
| `shmem` | ✅ done | P3 | constant 0 on darwin | darwin.mm never sets info.shmem (Linux only) -> faithfully 0B |

## mixer

| object | status | pri | native API | note |
|---|---|---|---|---|
| `mixer` | ✅ done | P2 | CoreAudio kAudioDevicePropertyVolumeScalar on default output device | MixerSource; element 0 = master; named-device arg ignored in v1 |
| `mixerbar` | ✅ done | P2 | CoreAudio (reuse MixerSource) | volume as bar; fraction = masterVolume/100 |
| `mixerl` | ✅ done | P3 | CoreAudio per-channel VolumeScalar (channel 1) | left channel; fallback to master if device has no stereo control |
| `mixerlbar` | ✅ done | P3 | CoreAudio (reuse MixerSource) | left channel bar |
| `mixerr` | ✅ done | P3 | CoreAudio per-channel VolumeScalar (channel 2) | right channel; fallback to master |
| `mixerrbar` | ✅ done | P3 | CoreAudio (reuse MixerSource) | right channel bar |

## music

| object | status | pri | native API | note |
|---|---|---|---|---|
| `mpd_album` | ✅ done | P3 | NowPlayingSource (Music/Spotify via Apple Events) | macOS now-playing mapped onto conky MPD family; ScriptingBridge to Music/Spotify (only if running, no launch); needs one-time Automation permission; MediaRemote avoided (restricted macOS 15.4+) |
| `mpd_albumartist` | ✅ done | P3 | NowPlayingSource (Music/Spotify via Apple Events) | macOS now-playing mapped onto conky MPD family; ScriptingBridge to Music/Spotify (only if running, no launch); needs one-time Automation permission; MediaRemote avoided (restricted macOS 15.4+) |
| `mpd_artist` | ✅ done | P3 | NowPlayingSource (Music/Spotify via Apple Events) | macOS now-playing mapped onto conky MPD family; ScriptingBridge to Music/Spotify (only if running, no launch); needs one-time Automation permission; MediaRemote avoided (restricted macOS 15.4+) |
| `mpd_bar` | ✅ done | P3 | NowPlayingSource (Music/Spotify via Apple Events) | macOS now-playing mapped onto conky MPD family; ScriptingBridge to Music/Spotify (only if running, no launch); needs one-time Automation permission; MediaRemote avoided (restricted macOS 15.4+) |
| `mpd_bitrate` | ✅ done | P4 | registered empty (no macOS equivalent) | no faithful macOS now-playing equivalent (file path/bitrate/track#/date/comment/player volume) -> registered returning empty so configs don't show the literal token |
| `mpd_comment` | ✅ done | P4 | registered empty (no macOS equivalent) | no faithful macOS now-playing equivalent (file path/bitrate/track#/date/comment/player volume) -> registered returning empty so configs don't show the literal token |
| `mpd_date` | ✅ done | P4 | registered empty (no macOS equivalent) | no faithful macOS now-playing equivalent (file path/bitrate/track#/date/comment/player volume) -> registered returning empty so configs don't show the literal token |
| `mpd_elapsed` | ✅ done | P3 | NowPlayingSource (Music/Spotify via Apple Events) | macOS now-playing mapped onto conky MPD family; ScriptingBridge to Music/Spotify (only if running, no launch); needs one-time Automation permission; MediaRemote avoided (restricted macOS 15.4+) |
| `mpd_file` | ✅ done | P4 | registered empty (no macOS equivalent) | no faithful macOS now-playing equivalent (file path/bitrate/track#/date/comment/player volume) -> registered returning empty so configs don't show the literal token |
| `mpd_length` | ✅ done | P3 | NowPlayingSource (Music/Spotify via Apple Events) | macOS now-playing mapped onto conky MPD family; ScriptingBridge to Music/Spotify (only if running, no launch); needs one-time Automation permission; MediaRemote avoided (restricted macOS 15.4+) |
| `mpd_name` | ✅ done | P3 | NowPlayingSource (Music/Spotify via Apple Events) | macOS now-playing mapped onto conky MPD family; ScriptingBridge to Music/Spotify (only if running, no launch); needs one-time Automation permission; MediaRemote avoided (restricted macOS 15.4+) |
| `mpd_percent` | ✅ done | P3 | NowPlayingSource (Music/Spotify via Apple Events) | macOS now-playing mapped onto conky MPD family; ScriptingBridge to Music/Spotify (only if running, no launch); needs one-time Automation permission; MediaRemote avoided (restricted macOS 15.4+) |
| `mpd_random` | ✅ done | P3 | NowPlayingSource (Music/Spotify via Apple Events) | macOS now-playing mapped onto conky MPD family; ScriptingBridge to Music/Spotify (only if running, no launch); needs one-time Automation permission; MediaRemote avoided (restricted macOS 15.4+) |
| `mpd_repeat` | ✅ done | P3 | NowPlayingSource (Music/Spotify via Apple Events) | macOS now-playing mapped onto conky MPD family; ScriptingBridge to Music/Spotify (only if running, no launch); needs one-time Automation permission; MediaRemote avoided (restricted macOS 15.4+) |
| `mpd_smart` | ✅ done | P3 | NowPlayingSource (Music/Spotify via Apple Events) | macOS now-playing mapped onto conky MPD family; ScriptingBridge to Music/Spotify (only if running, no launch); needs one-time Automation permission; MediaRemote avoided (restricted macOS 15.4+) |
| `mpd_status` | ✅ done | P3 | NowPlayingSource (Music/Spotify via Apple Events) | macOS now-playing mapped onto conky MPD family; ScriptingBridge to Music/Spotify (only if running, no launch); needs one-time Automation permission; MediaRemote avoided (restricted macOS 15.4+) |
| `mpd_title` | ✅ done | P3 | NowPlayingSource (Music/Spotify via Apple Events) | macOS now-playing mapped onto conky MPD family; ScriptingBridge to Music/Spotify (only if running, no launch); needs one-time Automation permission; MediaRemote avoided (restricted macOS 15.4+) |
| `mpd_track` | ✅ done | P4 | registered empty (no macOS equivalent) | no faithful macOS now-playing equivalent (file path/bitrate/track#/date/comment/player volume) -> registered returning empty so configs don't show the literal token |
| `mpd_vol` | ✅ done | P4 | registered empty (no macOS equivalent) | no faithful macOS now-playing equivalent (file path/bitrate/track#/date/comment/player volume) -> registered returning empty so configs don't show the literal token |

## network

| object | status | pri | native API | note |
|---|---|---|---|---|
| `addr` | ✅ done | P2 | getifaddrs AF_INET sockaddr | first AF_INET address per iface; 'No Address' if unassigned (darwin.mm:733-734) |
| `addrs` | ✅ done | P3 | getifaddrs all AF_INET addrs of iface | all IPv4 addresses for interface, comma/space sep (works like addr); extend NetworkSource |
| `curl` | ✅ done | P3 | URLSession.dataTask (async) + interval cache | ccurl_thread.cc: ${curl uri (interval_min)}; default 15min (cc:209); URLSession is natively async so tick never blocks; cached body per url; non-positive interval -> 1s floor |
| `downspeed` | ✅ done | P1 | getifaddrs if_data.ifi_ibytes (delta/interval) | NetworkSource; 32-bit rollover correction (darwin.mm:742-762) |
| `downspeedf` | ✅ done | P2 | getifaddrs | %.1f KiB format |
| `downspeedgraph` | ✅ done | P2 | getifaddrs (reuse NetworkSource) | NetworkGraphObject; per-iface history dict; raw bytes/s stored, renderer normalises; arg is iface name |
| `gw_iface` | ✅ done | P2 | SCDynamicStore State:/Network/Global/IPv4 PrimaryInterface | GatewaySource; SCDynamicStoreCopyValue('State:/Network/Global/IPv4')['PrimaryInterface']; N/A if no gateway |
| `gw_ip` | ✅ done | P2 | SCDynamicStore State:/Network/Global/IPv4 Router | GatewaySource; same SCDynamicStore dict['Router']; N/A if no gateway |
| `iface` | ✅ done | P3 | getifaddrs interface names by 1-based index | net_stat.cc: ${iface N} -> Nth interface name; extend NetworkSource ordered iface list |
| `nameserver` | ✅ done | P3 | /etc/resolv.conf parse (String(contentsOfFile:)) | NameserverSource; arg=index (default 0); empty string if out-of-range; net_stat.cc:616-641 |
| `read_tcp` | ✅ done | P3 | BSD socket connect + non-blocking recv | args (host) port; default localhost; connect TCP, read available bytes, show; read_tcp.cc:tcp_portmon-adjacent; new ReadSocket helper | DONE: ReadTCPObject via getaddrinfo+socket+connect+poll(POLLIN,1s)+recv; faithful to read_tcpip.cc:158-222 |
| `read_udp` | ✅ done | P3 | BSD socket SOCK_DGRAM sendto/recv | args (host) port; default localhost; UDP read available bytes | DONE: ReadUDPObject via SOCK_DGRAM getaddrinfo+connect+write(0)+poll(POLLIN,1s)+recv; read_tcpip.cc:158-226 |
| `stock` | ✅ done | P3 | URLSession async + modern quote JSON (Yahoo v8 chart, keyless) | modern keyless port: Yahoo v8 chart JSON (query1.finance.yahoo.com/v8/finance/chart/<sym>) -> chart.result[0].meta; StockObject async URLSession (non-blocking) cache per symbol 5min; maps price/high/low/open/volume/52wk/currency/symbol/exchange/change/changep; legacy Yahoo codes with no v8 equivalent (bid/ask/MAs) -> empty |
| `tcp_ping` | ✅ done | P3 | TCP connect() timing in microseconds | args host (port); microseconds to get TCP connect reply; gettimeofday around connect() | DONE: TCPPingObject via non-blocking connect+poll(POLLOUT,10s)+getsockopt(SO_ERROR); gettimeofday usec/1000 ms or 'down'; read_tcpip.cc:113-156 |
| `tcp_portmon` | ✅ done | P4 | sysctl net.inet.tcp.pcblist parse | Native: sysctl net.inet.tcp.pcblist64 walk (xinpgen/xtcpcb64/xinpcb64), keep TCPS_ESTABLISHED; per-object local-port range filter. Items count/rip/lip/rport/lport/rhost/lhost/rservice/lservice. libtcp-portmon.cc:317-446 semantics. |
| `totaldown` | ✅ done | P2 | getifaddrs ifi_ibytes cumulative | accumulates recv deltas since start (darwin.mm:746-762) |
| `totalup` | ✅ done | P2 | getifaddrs ifi_obytes cumulative | accumulates trans deltas since start |
| `upspeed` | ✅ done | P1 | getifaddrs if_data.ifi_obytes (delta) | NetworkSource; same rollover correction |
| `upspeedf` | ✅ done | P2 | getifaddrs | %.1f KiB format |
| `upspeedgraph` | ✅ done | P2 | getifaddrs (reuse NetworkSource) | NetworkGraphObject; same as downspeedgraph but transSpeed |
| `v6addrs` | ✅ done | P3 | getifaddrs all AF_INET6 addrs of iface | IPv6 addrs; flags -n netmask -s scope (G/H/L/S); scope from address prefix; args parse order: flags then iface |

## pid

| object | status | pri | native API | note |
|---|---|---|---|---|
| `cmdline_to_pid` | ✅ done | P3 | sysctl KERN_PROC_ALL + KERN_PROCARGS2 substring match | sysctl(KERN_PROC_ALL) enumerate pids (ascending) + KERN_PROCARGS2 argv join substring match; normalize arg (collapse spaces, strip trailing) |
| `pid_cmdline` | ✅ done | P3 | sysctl KERN_PROCARGS2(pid) | PidCmdlineObject; parse argc+exec_path+padding+argv[0..n-1]; join with spaces; proc.cc:171-193 Linux equiv |
| `pid_cwd` | ✅ done | P3 | proc_pidinfo PROC_PIDVNODEPATHINFO -> pvi_cdir.vip_path | proc_pidinfo PROC_PIDVNODEPATHINFO -> pvi_cdir.vip_path |
| `pid_egid` | ✅ done | P3 | sysctl KERN_PROC_PID -> e_ucred.cr_groups[0] | effective gid |
| `pid_environ` | ✅ done | P3 | sysctl KERN_PROCARGS2 parse env block (after argv) | KERN_PROCARGS2 env block parsed past argv, stopping at the envp NULL terminator so apple[] strings are excluded (Objects.swift pidEnviron). pid_environ uppercases the queried name like conky. |
| `pid_environ_list` | ✅ done | P3 | sysctl KERN_PROCARGS2 parse env names | KERN_PROCARGS2 env block parsed past argv, stopping at the envp NULL terminator so apple[] strings are excluded (Objects.swift pidEnviron). pid_environ uppercases the queried name like conky. |
| `pid_euid` | ✅ done | P3 | sysctl KERN_PROC_PID -> e_ucred.cr_uid | effective uid |
| `pid_exe` | ✅ done | P3 | proc_pidpath(pid) | PidExeObject; 4096-byte buffer (PROC_PIDPATHINFO_MAXSIZE); returns empty on invalid pid; proc.cc:285-292 Linux equiv |
| `pid_fsgid` | ✅ done | P4 | proc_pidinfo PROC_PIDTASKALLINFO pbi_gid (== egid) | Remapped: macOS has no fs gid; on the normal path Linux fsgid tracks egid, so PidInfoObject.fsgid returns the effective gid (pbi_gid, same source as pid_egid). Comment documents the remap. |
| `pid_fsuid` | ✅ done | P4 | proc_pidinfo PROC_PIDTASKALLINFO pbi_uid (== euid) | Remapped: macOS has no fs uid; on the normal path Linux fsuid tracks euid, so PidInfoObject.fsuid returns the effective uid (pbi_uid, same source as pid_euid). Comment documents the remap. |
| `pid_gid` | ✅ done | P3 | sysctl KERN_PROC_PID -> e_pcred.p_rgid | real gid |
| `pid_nice` | ✅ done | P3 | sysctl KERN_PROC_PID -> kp_proc.p_nice | nice value |
| `pid_openfiles` | ✅ done | P3 | proc_pidinfo PROC_PIDLISTFDS + PROC_PIDFDVNODEPATHINFO | proc_pidinfo(PROC_PIDLISTFDS)+proc_pidfdinfo(PROC_PIDFDVNODEPATHINFO), VNODE fds only, '; '-joined |
| `pid_parent` | ✅ done | P3 | sysctl KERN_PROC_PID -> e_ppid | parent pid |
| `pid_priority` | ✅ done | P3 | sysctl KERN_PROC_PID -> kp_proc.p_priority | priority = 20 + nice (man 5 proc / NICE_TO_PRIO); reuses PROC_PIDTASKALLINFO pbi_nice. Matrix 20-nice has inverted sign. |
| `pid_read` | ✅ done | P3 | proc_pid_rusage -> ri_diskio_bytesread | bytes read; rusage_info_v2+ |
| `pid_sgid` | ✅ done |  | sysctl KERN_PROC_PID -> kp_eproc.e_pcred.p_svgid | saved set gid; kinfo_proc p_svgid (proc.cc:719-805 sgid = 3rd Gid: field) |
| `pid_state` | ✅ done | P3 | sysctl KERN_PROC_PID -> kp_proc.p_stat map | SRUN->Running SSLEEP->Sleeping SSTOP->Stopped SZOMB->Zombie SIDL->Idle |
| `pid_state_short` | ✅ done | P3 | sysctl KERN_PROC_PID -> kp_proc.p_stat -> RSDZTW char | single char: SRUN->R SSLEEP->S SSTOP->T SZOMB->Z SIDL->I |
| `pid_stderr` | ✅ done | P3 | proc_pidfdinfo fd 2 PROC_PIDFDVNODEPATHINFO | proc_pidfdinfo(fd, PROC_PIDFDVNODEPATHINFO) pvip.vip_path; empty for non-vnode (pipe/socket) fds vs Linux pseudo-paths |
| `pid_stdin` | ✅ done | P3 | proc_pidfdinfo fd 0 PROC_PIDFDVNODEPATHINFO | proc_pidfdinfo(fd, PROC_PIDFDVNODEPATHINFO) pvip.vip_path; empty for non-vnode (pipe/socket) fds vs Linux pseudo-paths |
| `pid_stdout` | ✅ done | P3 | proc_pidfdinfo fd 1 PROC_PIDFDVNODEPATHINFO | proc_pidfdinfo(fd, PROC_PIDFDVNODEPATHINFO) pvip.vip_path; empty for non-vnode (pipe/socket) fds vs Linux pseudo-paths |
| `pid_suid` | ✅ done |  | sysctl KERN_PROC_PID -> kp_eproc.e_pcred.p_svuid | saved set uid; proc_bsdinfo lacks it so read kinfo_proc via sysctl (proc.cc:719-805 suid = 3rd Uid: field) |
| `pid_thread_list` | ✅ done | P3 | proc_pidinfo PROC_PIDLISTTHREADS | proc_pidinfo(PROC_PIDLISTTHREADS) -> uint64 TIDs, comma-joined |
| `pid_threads` | ✅ done | P3 | proc_pidinfo PROC_PIDTASKINFO -> pti_threadnum | thread count of process |
| `pid_time` | ✅ done | P3 | pti_total_user + pti_total_system | sum of user+kernel mode seconds |
| `pid_time_kernelmode` | ✅ done | P3 | proc_pidinfo PROC_PIDTASKINFO -> pti_total_system (ns) | kernel-mode CPU seconds |
| `pid_time_usermode` | ✅ done | P3 | proc_pidinfo PROC_PIDTASKINFO -> pti_total_user (ns) | user-mode CPU seconds; pti_total_user is nanoseconds -> /1e9 |
| `pid_uid` | ✅ done | P3 | sysctl KERN_PROC_PID -> kinfo_proc kp_eproc.e_pcred.p_ruid | proc.cc real uid; macOS kinfo_proc has e_pcred.p_ruid/p_rgid; faithful native |
| `pid_vmrss` | ✅ done | P3 | proc_pidinfo PROC_PIDTASKINFO -> pti_resident_size | resident set size; humanBytes |
| `pid_vmsize` | ✅ done | P3 | proc_pidinfo PROC_PIDTASKINFO -> pti_virtual_size | virtual memory size; humanBytes |
| `pid_write` | ✅ done | P3 | proc_pid_rusage -> ri_diskio_byteswritten | bytes written |
| `pid_chroot` | ⏭️ deferred | P4 | no faithful macOS per-process root-dir read | Linux /proc/<pid>/root. macOS has no faithful per-process root-directory read (proc_pidinfo exposes nothing equivalent; only a process's OWN root is knowable). OPERATOR DECIDE: stub (empty) vs drop. |
| `pid_vmdata` | ⏭️ deferred | P4 | no faithful macOS equivalent via proc_pidinfo | Linux VmData (data-segment size). macOS proc_pidinfo has no per-segment breakdown; would require walking mach_vm_region and classifying segments (not faithful). OPERATOR DECIDE: stub vs drop. |
| `pid_vmexe` | ⏭️ deferred | P4 | no faithful macOS equivalent via proc_pidinfo | Linux /proc/<pid>/status VmExe (text-segment size). macOS proc_pidinfo has no per-segment breakdown; a faithful value would require walking mach_vm_region and classifying segments (not faithful, and task_for_pid-gated for arbitrary pids). Matches deferred pid_vmdata. OPERATOR DECIDE: stub vs drop. |
| `pid_vmhwm` | ⏭️ deferred | P4 | no faithful macOS equivalent via proc_pidinfo | Linux VmHWM (peak resident set). macOS proc_pidinfo gives only current pti_resident_size. A true peak needs task_info(MACH_TASK_BASIC_INFO).resident_size_max (requires task_for_pid privilege, unavailable for arbitrary pids); proc_pid_rusage.ri_lifetime_max_phys_footprint is peak phys_footprint, a different accounting than RSS. Both subtly wrong. OPERATOR DECIDE: stub vs drop vs remap (accept phys_footprint peak). **ADDRESSED 2026-06-19 — Lahey-native `${pid_footprint_peak}` (ri_lifetime_max_phys_footprint); Conky name stays deferred (not a faithful RSS peak).** |
| `pid_vmlck` | ⏭️ deferred | P4 | no faithful macOS equivalent via proc_pidinfo | Linux VmLck (locked/wired memory). macOS exposes no per-process locked-memory counter via proc_pidinfo. OPERATOR DECIDE: stub vs drop. **ADDRESSED 2026-06-19 — Lahey-native `${pid_wired}` (proc_pid_rusage.ri_wired_size); Conky name stays deferred.** |
| `pid_vmlib` | ⏭️ deferred | P4 | no faithful macOS equivalent via proc_pidinfo | Linux VmLib (shared-library mapped size). macOS proc_pidinfo has no per-segment breakdown to isolate library mappings. OPERATOR DECIDE: stub vs drop. |
| `pid_vmpeak` | ⏭️ deferred | P4 | no faithful macOS equivalent via proc_pidinfo | Linux procfs VmPeak (peak virtual size). macOS proc_pidinfo(PROC_PIDTASKINFO) exposes only the current pti_virtual_size; no high-water-mark. OPERATOR DECIDE: stub (empty) vs drop (unregister) vs remap. **PARTIALLY ADDRESSED 2026-06-19 — Lahey-native `${pid_footprint_peak}` gives a peak-memory high-water mark (phys footprint, not VSZ); Conky name stays deferred.** |
| `pid_vmpte` | ⏭️ deferred | P4 | no faithful macOS equivalent via proc_pidinfo | Linux VmPTE (page-table-entries size). macOS exposes no per-process page-table accounting via proc_pidinfo. OPERATOR DECIDE: stub vs drop. |
| `pid_vmstk` | ⏭️ deferred | P4 | no faithful macOS equivalent via proc_pidinfo | Linux VmStk (stack-segment size). macOS proc_pidinfo has no per-segment breakdown; no faithful equivalent. OPERATOR DECIDE: stub vs drop. |

## positioning

| object | status | pri | native API | note |
|---|---|---|---|---|
| `stippled_hr` | ✅ done | P3 | ObjectValue.stippledHr; NSBezierPath setLineDash | specials.cc:701-737 scan_stippled_hr/new_stippled_hr; args space height width; space=dash period height=thickness width=0->full edge; clamps >=1 |
| `tab` | ✅ done | P3 | ObjectValue.tab; renderer advances cursor to next stop | specials.cc:870-897 scan_tab/new_tab + conky.cc TAB case w=width-(cur-start)%width; default width 10 start 0; lone arg is start |

## process

| object | status | pri | native API | note |
|---|---|---|---|---|
| `processes` | ✅ done | P1 | sysctl [CTL_KERN, KERN_PROC, KERN_PROC_ALL] count | ProcessSource; total = length/sizeof(kinfo_proc); darwin.mm:291-321 |
| `running_processes` | ✅ done | P1 | sysctl KERN_PROC_ALL; count p_stat == SRUN | ProcessSource; reuses same sysctl call; darwin.mm:872-892 |
| `threads` | ✅ done | P2 | processor_set_statistics(PROCESSOR_SET_LOAD_INFO) thread_count (darwin.mm:191-199) | extended ProcessSource; PROCESSOR_SET_LOAD_INFO_COUNT=4 (sizeof struct / sizeof natural_t) |

## render

| object | status | pri | native API | note |
|---|---|---|---|---|
| `image` | ✅ done | P2 | NSImage(contentsOfFile) + ObjectValue.image(ImageSpec) | imlib2.cc scan_image grammar: path (-p x,y) (-s WxH) (-n) (-f int); NSImage decodes natively (no Imlib2); inline images flow at cursor, -p images drawn absolutely via drawAbsoluteImages(); cached by path; -n/-f accepted+ignored |

## session

| object | status | pri | native API | note |
|---|---|---|---|---|
| `user_terms` | ✅ done | P3 | extend UserSessionSource: utmpx ut_line list | variables.yaml user_terms: consoles in use; ut_line per USER_PROCESS record |
| `user_time` | ✅ done | P3 | extend UserSessionSource: utmpx ut_line + ut_tv login time | variables.yaml user_time console: duration that console's user logged in; now - login_time humanized (format_seconds_short style) |
| `user_times` | ✅ done | P3 | extend UserSessionSource: all login durations | variables.yaml user_times: list how long each user logged in; space/line separated durations |

## swap

| object | status | pri | native API | note |
|---|---|---|---|---|
| `swap` | ✅ done | P1 | sysctl vm.swapusage (xsw_usage) | SwapSource via sysctl([CTL_VM, VM_SWAPUSAGE]) |
| `swapbar` | ✅ done | P2 | sysctl vm.swapusage |  |
| `swapfree` | ✅ done | P1 | sysctl vm.swapusage |  |
| `swapmax` | ✅ done | P1 | sysctl vm.swapusage |  |
| `swapperc` | ✅ done | P1 | sysctl vm.swapusage |  |

## system

| object | status | pri | native API | note |
|---|---|---|---|---|
| `conky_build_arch` | ✅ done | P3 | uname machine (UnameSource) | core.cc:842 BUILD_ARCH = uname -sm (cmake/Conky.cmake:190-193); ConkyBuildArchObject = sysname+" "+machine via UnameSource. |
| `conky_version` | ✅ done | P3 | static Lahey version constant | core.cc:841 plain VERSION macro; emits LaheyVersion constant (0.1.0). ConkyVersionObject. |
| `distribution` | ✅ done | P2 | sysctlbyname(kern.osproductversion) → 'macOS X.Y.Z' | remapped from Linux /etc/os-release; prepended 'macOS '; added to UnameSource as static field |
| `gid_name` | ✅ done | P3 | getgrgid(gid).gr_name | group name for gid |
| `key_caps_lock` | ✅ done | P3 | NSEvent.modifierFlags .capsLock | CapsLockSource via CGEventSource.flagsState(.combinedSessionState) & .maskAlphaShift; emits On/Off (x11.cc:1414) |
| `key_num_lock` | ✅ done | P3 | IOKit HID kHIDUsage_LED_NumLock element | KeyboardLEDSource via IOHIDManager (kHIDPage_GenericDesktop/Keyboard match), reads kHIDPage_LEDs NumLock element value; On/Off (output/x11.cc:1422-1431). Apple keyboards lack the key -> Off, read faithfully for external keyboards. |
| `key_scroll_lock` | ✅ done | P3 | IOKit HID kHIDUsage_LED_ScrollLock element | KeyboardLEDSource via IOHIDManager (kHIDPage_GenericDesktop/Keyboard match), reads kHIDPage_LEDs ScrollLock element value; On/Off (output/x11.cc:1422-1431). Apple keyboards lack the key -> Off, read faithfully for external keyboards. |
| `keyboard_layout` | ✅ done | P3 | TISCopyCurrentKeyboardInputSource + kTISPropertyLocalizedName | Carbon TIS (Foundation/Carbon); native; xsys.cc:get_xkb_layout remapped |
| `running_threads` | ✅ done | P4 | proc_pidinfo PROC_PIDLISTTHREADS+PROC_PIDTHREADINFO over SRUN procs | extend ProcessSource; count TH_STATE_RUNNING threads across runnable procs per conky update_running_threads (darwin.mm:788-828). darwin.mm passes a loop index as PROC_PIDTHREADINFO arg (a thread id) — we enumerate real tids via PROC_PIDLISTTHREADS. Other users' procs skip w/o root. |
| `sysctlbyname` | ✅ done | P3 | sysctlbyname(name,...) native | SysctlByNameObject mirrors freebsd.cc:757-781 byte-for-byte: numeric read into u_int[3] first, string fallback into char[256], emit string if non-empty else val[0] as decimal; empty arg -> message, unknown name -> empty. Short-string (<=12B) numeric quirk preserved. FreeBSD-gated in conky; capability gain on Darwin per parity-matrix. |
| `uid_name` | ✅ done | P3 | getpwuid(uid).pw_name | username for uid |
| `updates` | ✅ done | P3 | Engine UpdateCounter.value | common.cc print_updates get_total_updates(); per-engine UpdateCounter incremented each tick (conky.cc:765 total_updates++) |
| `user_names` | ✅ done | P3 | utmpx getutxent (ut_user) | UserSessionSource; space-joined names; same GUI caveat as user_number |
| `user_number` | ✅ done | P2 | utmpx getutxent (count USER_PROCESS) | UserSessionSource; GUI sessions may not appear (only terminal/SSH write utmpx records on modern macOS) |
| `mouse_speed` | ⏭️ deferred | P4 | IOKit HIDParameter kIOHIDPointerAccelerationKey | No Darwin backend in conky (mouse_speed is #ifdef BUILD_X11 only, core.cc:883; no entry in darwin.mm). No public macOS API: tracking speed lives in IOHIDSystem property HIDMouseAcceleration, reachable only via private IORegistryEntrySetCFProperty. Semantics also do not map: X11 exposes a linear threshold (110-threshold via XGetPointerControl) while macOS uses a logarithmic acceleration curve, so no faithful percentage analog exists. OPERATOR DECISION: drop (recommended by parity-matrix.md) vs stub. Deferring rather than faking a non-faithful value. |
| `version` | ⏭️ deferred | P4 | DragonFly only | DragonFly-only git version (variables.yaml:1533). No Darwin analogue; operator: drop or alias to conky_version. |

## text

| object | status | pri | native API | note |
|---|---|---|---|---|
| `blink` | ✅ done | P3 | UpdateCounter parity + render arg (sub-template seam) | common.cc print_blink alternates text/blanks per render; Lahey keys on update-count parity (visible on odd ticks), blanks to equal width to avoid layout jump |
| `cat` | ✅ done | P2 | String(contentsOfFile:) (Foundation) | CatObject; arg = file path; misc.cc:73-74 |
| `catp` | ✅ done | P3 | read file + render contents as sub-template | misc.cc:77-87 print_catp: read_file then single evaluate(); differs from ${cat} which emits bytes verbatim |
| `combine` | ✅ done | P3 | render two sub-templates + column merge | combine.cc:42-189 parse_combine_arg (two $-var spans, depth-0 end when next<48) + print_combine (var2 lines right of var1, padded to widest var1 line, sep = chars between) |
| `eval` | ✅ done | P3 | render arg as sub-template twice | common.cc print_evaluate: evaluate() called twice; EvalObject double-render so $$->$ from pass1 resolves in pass2 |
| `fontN` | ✅ done | P3 | config.fontTemplates[N] -> .font(spec) | core.cc:810-837 OBJ(fontN) scan_font(font_template[N]); FontPaletteObject like colorN; empty template resets to default; ConkyrcParser parses font_templateN |
| `format_time` | ✅ done | P3 | pure: parse seconds + custom format grammar | Ported faithfully: do_format_time grammar (timeinfo.cc:154-315). Pure parser, native. Conky gates on times_in_seconds config (not yet modeled in Lahey). |
| `head` | ✅ done | P2 | read first N lines (Foundation) | HeadTailObject(.head); parseHeadTailArg; nextcheck caching; tailhead.cc:154-161 |
| `lines` | ✅ done | P3 | count newlines in a file (Foundation) | LinesObject; reduce counting '\n'; tailhead.cc:193-212 |
| `lowercase` | ✅ done | P3 | render arg as sub-template + ASCII tolower | misc.cc:103-109 print_lowercase: evaluate() then byte-wise tolower; TextTransformObject with registry back-ref (ScrollObject pattern) |
| `no_update` | ✅ done | P3 | render arg once + cache (sub-template seam) | common.cc scan_no_update evaluates arg once at parse time; NoUpdateObject renders+caches per arg on first tick, frozen thereafter |
| `rstrip` | ✅ done | P3 | render arg as sub-template + drop trailing isspace | misc.cc:119-128 strip_trailing_whitespace: evaluate() then trim trailing C-isspace bytes |
| `scroll` | ✅ done | P2 | stateful text window (Foundation) | ScrollObject final class; state keyed by arg string (supports multiple uses); sub-template via TextTemplate+renderPlainText (weak registry injected by Engine); scroll.cc:parse_scroll_arg+print_scroll; direction left/right/wait; step; wait_arg |
| `startcase` | ✅ done | P3 | render arg as sub-template + ASCII titlecase per word | misc.cc:89-101 print_startcase: first non-space of each isspace-delimited word upper, rest lower |
| `tail` | ✅ done | P2 | read last N lines (Foundation) | HeadTailObject(.tail); same caching; strip trailing \n (tailstring normalisation); tailhead.cc:162-165 |
| `templateN` | ✅ done | P2 | config.templates[N] + \\N arg substitution + render as sub-template | template.cc:44-162 handle_template/backslash_escape: ${templateN args} fills \1..\9 from space-split args (\ escapes), \\->\ \ ->space \n->newline, then evaluate; TemplateObject registry back-ref; conkyrc templateN parsed by ConkyrcParser |
| `to_bytes` | ✅ done | P2 | string parse (Foundation) | parseSizeToBytes(): sscanf-like number+unit parse; first-char multiplier (b/k/m/g/t); common.cc:1000-1023 |
| `uppercase` | ✅ done | P3 | render arg as sub-template + ASCII toupper | misc.cc:111-117 print_uppercase: evaluate() then byte-wise toupper; ASCII-only to match C toupper |
| `words` | ✅ done | P3 | count whitespace-separated tokens in a file (Foundation) | WordsObject; inWord state machine matching C isspace(); tailhead.cc:214-241 |
| `iconv_start` | ⏭️ deferred | P4 | libiconv / String re-encoding -- needs paired-marker parser | DECISION won't-implement (N/A on macOS): Lahey is Unicode end-to-end (config UTF-8 -> Swift String -> Core Text). Conky's byte-codeset region conversion is a no-op/lossy round-trip with no faithful meaning on a Unicode text stack; the macOS display layer is always Unicode. Kept as a recognized no-op so existing configs don't error. |
| `iconv_stop` | ⏭️ deferred | P4 | paired with iconv_start | DECISION won't-implement (N/A on macOS): Lahey is Unicode end-to-end (config UTF-8 -> Swift String -> Core Text). Conky's byte-codeset region conversion is a no-op/lossy round-trip with no faithful meaning on a Unicode text stack; the macOS display layer is always Unicode. Kept as a recognized no-op so existing configs don't error. |

## time

| object | status | pri | native API | note |
|---|---|---|---|---|
| `time` | ✅ done | P0 | strftime + sysctl kern.boottime |  |
| `tztime` | ✅ done | P2 | strftime with TZ env var | TZTimeObject + strftimeInTZ; arg: 'timezone [format]'; setenv/tzset/restore (timeinfo.cc:58-123) |
| `uptime` | ✅ done | P1 | sysctl kern.boottime |  |
| `uptime_short` | ✅ done | P1 | sysctl kern.boottime |  |
| `utime` | ✅ done | P2 | strftime + gmtime_r | UTimeObject + strftimeUTC; default format %F %T (timeinfo.cc:90-95) |

## top

| object | status | pri | native API | note |
|---|---|---|---|---|
| `top` | ✅ done | P2 | sysctl KERN_PROC_ALL + proc_pidinfo PROC_PIDTASKINFO; TopSource; sort by CPU delta (darwin.mm:1211-1295) | arg type rank (name/pid/cpu/mem/mem_res/mem_vsize/time/uid/user); CPU% normalized to total capacity (top_cpu_separate=false); formatTopTime cascade (top.cc:417-451) |
| `top_io` | ✅ done | P3 | TopSource + proc_pid_rusage(RUSAGE_INFO_V4) ri_diskio_* deltas; io_perc = 100*(dr+dw)/sum |  |
| `top_mem` | ✅ done | P2 | TopSource (reuse), sort by RSS; mem% = rss/memmax_kB/10 (top.cc:488-501) | same TopSource; different sort key |
| `top_time` | ✅ done | P3 | TopSource (reuse), sort by totalCentis; format_time cascade (top.cc:417-451) | same TopSource; totalCentis = pti_total_user+system via mach_timebase_info (darwin_top_helpers.cc:62-79) |

## uname

| object | status | pri | native API | note |
|---|---|---|---|---|
| `kernel` | ✅ done | P1 | uname(3) release | UnameSource; common.cc:612-615 |
| `machine` | ✅ done | P1 | uname(3) machine | UnameSource; common.cc:617-620 |
| `nodename` | ✅ done | P1 | uname(3) nodename | UnameSource; common.cc:622-625 |
| `nodename_short` | ✅ done | P3 | uname(3) nodename truncated at first '.' | UnameObject(.nodenameShort); components(separatedBy:".").first; reuses UnameSource |
| `sysname` | ✅ done | P1 | uname(3) sysname | UnameSource; common.cc:639-642 |

## wireless

| object | status | pri | native API | note |
|---|---|---|---|---|
| `wireless_ap` | ✅ done | P3 | CoreWLAN CWWiFiClient/CWInterface | native macOS port of Linux-only conky wireless_*: BSSID (Location-gated); WirelessSource; ssid/bssid need Location auth on Sonoma+ |
| `wireless_bitrate` | ✅ done | P3 | CoreWLAN CWWiFiClient/CWInterface | native macOS port of Linux-only conky wireless_*: transmitRate Mb/s; WirelessSource; ssid/bssid need Location auth on Sonoma+ |
| `wireless_channel` | ✅ done | P3 | CoreWLAN CWWiFiClient/CWInterface | native macOS port of Linux-only conky wireless_*: wlanChannel.channelNumber; WirelessSource; ssid/bssid need Location auth on Sonoma+ |
| `wireless_essid` | ✅ done | P3 | CoreWLAN CWWiFiClient/CWInterface | native macOS port of Linux-only conky wireless_*: SSID (Location-gated); WirelessSource; ssid/bssid need Location auth on Sonoma+ |
| `wireless_freq` | ✅ done | P3 | CoreWLAN CWWiFiClient/CWInterface | native macOS port of Linux-only conky wireless_*: channel->GHz; WirelessSource; ssid/bssid need Location auth on Sonoma+ |
| `wireless_link_bar` | ✅ done | P3 | CoreWLAN CWWiFiClient/CWInterface | native macOS port of Linux-only conky wireless_*: RSSI%->bar; WirelessSource; ssid/bssid need Location auth on Sonoma+ |
| `wireless_link_qual` | ✅ done | P3 | CoreWLAN CWWiFiClient/CWInterface | native macOS port of Linux-only conky wireless_*: RSSI->0-100; WirelessSource; ssid/bssid need Location auth on Sonoma+ |
| `wireless_link_qual_max` | ✅ done | P3 | CoreWLAN CWWiFiClient/CWInterface | native macOS port of Linux-only conky wireless_*: constant 100; WirelessSource; ssid/bssid need Location auth on Sonoma+ |
| `wireless_link_qual_perc` | ✅ done | P3 | CoreWLAN CWWiFiClient/CWInterface | native macOS port of Linux-only conky wireless_*: RSSI->%; WirelessSource; ssid/bssid need Location auth on Sonoma+ |
| `wireless_mode` | ✅ done | P3 | CoreWLAN CWWiFiClient/CWInterface | native macOS port of Linux-only conky wireless_*: interfaceMode Managed/Ad-Hoc/Master; WirelessSource; ssid/bssid need Location auth on Sonoma+ |

