// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import Foundation

/// Ties the engine together: owns the active data sources and the object
/// registry, and produces render fragments for one update tick. Mirrors Conky's
/// design where one update pass refreshes every active stat, then the text is
/// regenerated (`../conky/src/update-cb.hh`, `generate_text_internal`).
///
/// SLICE 2: registers `${time}` (no data source) and `${cpu}` (CPU source). Data
/// sources will later be activated lazily based on which objects the config
/// actually references.
final class Engine {
    let config: Config
    private let sources = DataSourceRegistry()
    private let registry: ObjectRegistry
    private let updateCounter = UpdateCounter()
    private let lua = LuaState()

    init(config: Config) {
        self.config = config

        let ncpu = max(1, ProcessInfo.processInfo.processorCount)

        let cpu = CPUSource()
        let memory = MemorySource()
        let swap = SwapSource()
        let network = NetworkSource()
        let disk = DiskSource()
        let diskIO = DiskIOSource()
        let uname = UnameSource()
        let battery = BatterySource()
        let process = ProcessSource()
        let cpuFreq = CPUFreqSource()
        let mixer = MixerSource()
        let userSession = UserSessionSource()
        let top = TopSource()
        let gateway = GatewaySource()
        let nameserverSrc = NameserverSource()
        let tcpPortMon = TCPPortMonSource()
        let keyboard = KeyboardSource()
        let capsLock = CapsLockSource()
        let keyboardLED = KeyboardLEDSource()
        let display = DisplaySource()
        let desktopSpaces = DesktopSpacesSource()
        let wireless = WirelessSource()
        let nowPlaying = NowPlayingSource()
        sources.add(cpu)
        sources.add(memory)
        sources.add(swap)
        sources.add(network)
        sources.add(disk)
        sources.add(diskIO)
        sources.add(uname)
        sources.add(battery)
        sources.add(process)
        sources.add(cpuFreq)
        sources.add(mixer)
        sources.add(userSession)
        sources.add(top)
        sources.add(gateway)
        sources.add(nameserverSrc)
        sources.add(tcpPortMon)
        sources.add(keyboard)
        sources.add(capsLock)
        sources.add(keyboardLED)
        sources.add(display)
        sources.add(desktopSpaces)
        sources.add(wireless)
        sources.add(nowPlaying)

        registry = ObjectRegistry.standard()                 // ${time}
        registry.register(CPUObject(source: cpu), as: "cpu")
        registry.register(CPUBarObject(source: cpu), as: "cpubar")
        registry.register(MemoryBarObject(source: memory), as: "membar")
        registry.register(GraphObject { cpu.usage / 100 }, as: "cpugraph")
        registry.register(GraphObject { memory.percent / 100 }, as: "memgraph")
        // loadgraph: 1-min load avg normalized by ncpu → 0..1, clamped at 1.
        // common.cc:520-524: loadgraphval returns info.loadavg[0] raw;
        // Lahey pre-normalises so the graph maps to the same 0..1 space as cpugraph.
        registry.register(GraphObject {
            var loads = [Double](repeating: 0, count: 3)
            guard getloadavg(&loads, 3) == 3 else { return 0 }
            return min(1.0, loads[0] / Double(ncpu))
        }, as: "loadgraph")
        registry.register(CPUGaugeObject(source: cpu), as: "cpugauge")
        registry.register(MemoryGaugeObject(source: memory), as: "memgauge")
        registry.register(MemoryObject(source: memory, field: .used),     as: "mem")
        registry.register(MemoryObject(source: memory, field: .total),    as: "memmax")
        registry.register(MemoryObject(source: memory, field: .free),     as: "memfree")
        registry.register(MemoryObject(source: memory, field: .percent),  as: "memperc")
        registry.register(MemoryObject(source: memory, field: .wired),    as: "memwired")
        registry.register(MemoryObject(source: memory, field: .active),   as: "memactive")
        registry.register(MemoryObject(source: memory, field: .inactive), as: "meminactive")
        // darwin.mm:619 memwithbuffers = mem; :620 memeasyfree = memfree.
        registry.register(MemoryObject(source: memory, field: .used), as: "memwithbuffers")
        registry.register(MemoryObject(source: memory, field: .free), as: "memeasyfree")
        // memwithbuffers/memmax == mem/memmax (common.cc:588), so bar/graph match membar/memgraph.
        registry.register(MemoryBarObject(source: memory), as: "memwithbuffersbar")
        registry.register(GraphObject { memory.percent / 100 }, as: "memwithbuffersgraph")
        // ── macOS-native memory breakdown (Lahey extensions; NOT Conky object names) ──
        // Conky's darwin.mm never sets cached/memavail, so the Conky-named ${cached}/
        // ${memavail} stay faithful 0B stubs below. These expose the REAL macOS figures
        // (host_statistics64) for native configs. Byte values render spaced ("66.2 GiB")
        // — these are presentation-oriented extensions, not Conky-fidelity objects.
        // Identities: memused + memcached == memusedcached;  memtotal == memmax.
        // (memusedcached is Activity Monitor's used-incl-cache; it differs from Conky's
        // ${mem}, which counts the speculative read-ahead cache as free.)
        registry.register(MemoryObject(source: memory, field: .appUsed, spaced: true),   as: "memused")
        registry.register(MemoryObject(source: memory, field: .appUsedPercent),   as: "memusedperc")
        registry.register(MemoryBarObject(source: memory) { $0.appUsedPercent / 100 }, as: "memusedbar")
        registry.register(GraphObject { memory.appUsedPercent / 100 },            as: "memusedgraph")
        registry.register(MemoryGaugeObject(source: memory) { $0.appUsedPercent / 100 }, as: "memusedgauge")
        registry.register(MemoryObject(source: memory, field: .cached, spaced: true),    as: "memcached")
        registry.register(MemoryObject(source: memory, field: .cachedPercent),    as: "memcachedperc")
        registry.register(MemoryBarObject(source: memory) { $0.cachedPercent / 100 }, as: "memcachedbar")
        registry.register(GraphObject { memory.cachedPercent / 100 },             as: "memcachedgraph")
        registry.register(MemoryGaugeObject(source: memory) { $0.cachedPercent / 100 }, as: "memcachedgauge")
        registry.register(MemoryObject(source: memory, field: .available, spaced: true), as: "memavailable")
        registry.register(MemoryObject(source: memory, field: .availablePercent), as: "memavailableperc")
        registry.register(MemoryObject(source: memory, field: .compressed, spaced: true), as: "memcompressed")
        // Spaced totals for a labelled summary row: used-incl-cache (Activity Monitor)
        // and physical RAM (== memmax). memusedcached == memused + memcached.
        registry.register(MemoryObject(source: memory, field: .usedCached, spaced: true),  as: "memusedcached")
        registry.register(MemoryObject(source: memory, field: .total, spaced: true), as: "memtotal")
        // macOS-native system signals (Lahey extensions; no Conky names).
        registry.register(MemPressureObject(source: memory),            as: "mem_pressure")
        registry.register(ThermalPressureObject(),                      as: "thermal_pressure")
        registry.register(CoreCountObject(field: .performance),         as: "cpu_perf_cores")
        registry.register(CoreCountObject(field: .efficiency),          as: "cpu_efficiency_cores")
        // Fields update_meminfo never sets on Darwin → faithfully 0B (see MemUnsetObject).
        registry.register(MemUnsetObject(), as: "memavail")
        registry.register(MemUnsetObject(), as: "buffers")
        registry.register(MemUnsetObject(), as: "cached")
        registry.register(MemUnsetObject(), as: "shmem")
        registry.register(MemUnsetObject(), as: "memdirty")
        registry.register(MemUnsetObject(), as: "memlaundry")
        registry.register(MemUnsetObject(), as: "legacymem")
        // free(1) buffers+cache / cached: set only in linux.cc:267-268, never on Darwin → 0B.
        registry.register(MemUnsetObject(), as: "free_bufcache")
        registry.register(MemUnsetObject(), as: "free_cached")
        registry.register(UptimeObject(short: false), as: "uptime")
        registry.register(UptimeObject(short: true), as: "uptime_short")
        registry.register(LoadObject(), as: "loadavg")
        registry.register(SwapObject(source: swap, field: .used), as: "swap")
        registry.register(SwapObject(source: swap, field: .total), as: "swapmax")
        registry.register(SwapObject(source: swap, field: .free), as: "swapfree")
        registry.register(SwapObject(source: swap, field: .percent), as: "swapperc")
        registry.register(SwapBarObject(source: swap), as: "swapbar")

        registry.register(DownSpeedObject(source: network), as: "downspeed")
        registry.register(UpSpeedObject(source: network), as: "upspeed")
        registry.register(DownSpeedFObject(source: network), as: "downspeedf")
        registry.register(UpSpeedFObject(source: network), as: "upspeedf")
        registry.register(TotalDownObject(source: network), as: "totaldown")
        registry.register(TotalUpObject(source: network), as: "totalup")
        registry.register(AddrObject(source: network), as: "addr")
        registry.register(AddrsObject(source: network), as: "addrs")
        registry.register(V6AddrsObject(source: network), as: "v6addrs")
        registry.register(IfaceObject(source: network), as: "iface")
        registry.register(NetworkGraphObject(source: network, field: .recv),  as: "downspeedgraph")
        registry.register(NetworkGraphObject(source: network, field: .trans), as: "upspeedgraph")
        registry.register(GwIfaceObject(source: gateway), as: "gw_iface")
        registry.register(GwIPObject(source: gateway),    as: "gw_ip")
        registry.register(NameserverObject(source: nameserverSrc), as: "nameserver")

        registry.register(WirelessObject(source: wireless, field: .essid),        as: "wireless_essid")
        registry.register(WirelessObject(source: wireless, field: .ap),           as: "wireless_ap")
        registry.register(WirelessObject(source: wireless, field: .bitrate),      as: "wireless_bitrate")
        registry.register(WirelessObject(source: wireless, field: .channel),      as: "wireless_channel")
        registry.register(WirelessObject(source: wireless, field: .freq),         as: "wireless_freq")
        registry.register(WirelessObject(source: wireless, field: .mode),         as: "wireless_mode")
        registry.register(WirelessObject(source: wireless, field: .linkQual),     as: "wireless_link_qual")
        registry.register(WirelessObject(source: wireless, field: .linkQualMax),  as: "wireless_link_qual_max")
        registry.register(WirelessObject(source: wireless, field: .linkQualPerc), as: "wireless_link_qual_perc")
        registry.register(WirelessLinkBarObject(source: wireless),                as: "wireless_link_bar")

        // Now-playing (Music / Spotify) mapped onto Conky's MPD object family.
        registry.register(MusicObject(source: nowPlaying, field: .title),       as: "mpd_title")
        registry.register(MusicObject(source: nowPlaying, field: .artist),      as: "mpd_artist")
        registry.register(MusicObject(source: nowPlaying, field: .album),       as: "mpd_album")
        registry.register(MusicObject(source: nowPlaying, field: .albumArtist), as: "mpd_albumartist")
        registry.register(MusicObject(source: nowPlaying, field: .name),        as: "mpd_name")
        registry.register(MusicObject(source: nowPlaying, field: .status),      as: "mpd_status")
        registry.register(MusicObject(source: nowPlaying, field: .smart),       as: "mpd_smart")
        registry.register(MusicObject(source: nowPlaying, field: .elapsed),     as: "mpd_elapsed")
        registry.register(MusicObject(source: nowPlaying, field: .length),      as: "mpd_length")
        registry.register(MusicObject(source: nowPlaying, field: .percent),     as: "mpd_percent")
        registry.register(MusicObject(source: nowPlaying, field: .repeatOn),    as: "mpd_repeat")
        registry.register(MusicObject(source: nowPlaying, field: .random),      as: "mpd_random")
        registry.register(MusicBarObject(source: nowPlaying),                   as: "mpd_bar")
        // No macOS equivalent via now-playing — registered so configs don't show
        // the literal token; always empty.
        for unsupported in ["mpd_file", "mpd_bitrate", "mpd_track", "mpd_date", "mpd_comment", "mpd_vol"] {
            registry.register(MusicObject(source: nowPlaying, field: .unsupported), as: unsupported)
        }
        registry.register(TCPPortMonObject(source: tcpPortMon), as: "tcp_portmon")

        registry.register(DiskObject(source: disk, field: .used), as: "fs_used")
        registry.register(DiskObject(source: disk, field: .free), as: "fs_free")
        registry.register(DiskObject(source: disk, field: .size), as: "fs_size")
        registry.register(DiskObject(source: disk, field: .usedPerc), as: "fs_used_perc")
        registry.register(DiskObject(source: disk, field: .freePerc), as: "fs_free_perc")
        registry.register(DiskBarObject(source: disk), as: "fs_bar")
        registry.register(DiskBarObject(source: disk, free: true), as: "fs_bar_free")
        registry.register(DiskTypeObject(source: disk), as: "fs_type")

        registry.register(UnameObject(source: uname, field: .kernel),        as: "kernel")
        registry.register(UnameObject(source: uname, field: .sysname),      as: "sysname")
        registry.register(UnameObject(source: uname, field: .nodename),     as: "nodename")
        registry.register(UnameObject(source: uname, field: .nodenameShort), as: "nodename_short")
        registry.register(UnameObject(source: uname, field: .machine),      as: "machine")
        registry.register(UnameObject(source: uname, field: .distribution), as: "distribution")
        registry.register(KeyboardLayoutObject(source: keyboard), as: "keyboard_layout")
        registry.register(KeyCapsLockObject(source: capsLock),     as: "key_caps_lock")
        registry.register(KeyNumLockObject(source: keyboardLED),   as: "key_num_lock")
        registry.register(KeyScrollLockObject(source: keyboardLED), as: "key_scroll_lock")
        registry.register(MonitorObject(source: display),          as: "monitor")
        registry.register(MonitorNumberObject(source: display),    as: "monitor_number")
        registry.register(DesktopObject(source: desktopSpaces),       as: "desktop")
        registry.register(DesktopNumberObject(source: desktopSpaces), as: "desktop_number")
        registry.register(ConkyVersionObject(),                    as: "conky_version")
        registry.register(ConkyBuildArchObject(source: uname),     as: "conky_build_arch")

        registry.register(UserNumberObject(source: userSession), as: "user_number")
        registry.register(UserNamesObject(source: userSession),  as: "user_names")
        registry.register(UserTermsObject(source: userSession),  as: "user_terms")
        registry.register(UserTimesObject(source: userSession),  as: "user_times")
        registry.register(UserTimeObject(source: userSession),   as: "user_time")

        registry.register(BatteryObject(source: battery),        as: "battery")
        registry.register(BatteryPercentObject(source: battery), as: "battery_percent")
        registry.register(BatteryShortObject(source: battery),   as: "battery_short")
        registry.register(BatteryStatusObject(source: battery),  as: "battery_status")
        registry.register(BatteryTimeObject(source: battery),    as: "battery_time")
        registry.register(BatteryBarObject(source: battery),     as: "battery_bar")
        registry.register(BatteryPowerDrawObject(source: battery), as: "battery_power_draw")
        // macOS-native power/condition (Lahey extensions; no Conky names).
        registry.register(PowerSourceObject(source: battery),               as: "power_source")
        registry.register(BatteryConditionObject(source: battery, field: .health), as: "battery_health")
        registry.register(BatteryConditionObject(source: battery, field: .cycles), as: "battery_cycles")

        registry.register(ProcessesObject(source: process),        as: "processes")
        registry.register(RunningProcessesObject(source: process), as: "running_processes")
        registry.register(ThreadsObject(source: process),          as: "threads")
        registry.register(RunningThreadsObject(source: process),   as: "running_threads")

        registry.register(TopObject(source: top, sortKey: .cpu),  as: "top")
        registry.register(TopObject(source: top, sortKey: .mem),  as: "top_mem")
        registry.register(TopObject(source: top, sortKey: .time), as: "top_time")
        registry.register(TopObject(source: top, sortKey: .io),   as: "top_io")

        registry.register(FreqObject(source: cpuFreq),  as: "freq")
        registry.register(FreqGObject(source: cpuFreq), as: "freq_g")

        registry.register(DiskIOObject(source: diskIO, field: .total), as: "diskio")
        registry.register(DiskIOObject(source: diskIO, field: .read),  as: "diskio_read")
        registry.register(DiskIOObject(source: diskIO, field: .write), as: "diskio_write")
        registry.register(GraphObject { diskIO.devices[""]?.totalRate ?? 0 }, as: "diskiograph")
        registry.register(GraphObject { diskIO.devices[""]?.readRate  ?? 0 }, as: "diskiograph_read")
        registry.register(GraphObject { diskIO.devices[""]?.writeRate ?? 0 }, as: "diskiograph_write")

        registry.register(MixerObject(source: mixer, channel: .master), as: "mixer")
        registry.register(MixerObject(source: mixer, channel: .left),   as: "mixerl")
        registry.register(MixerObject(source: mixer, channel: .right),  as: "mixerr")
        registry.register(MixerBarObject(source: mixer, channel: .master), as: "mixerbar")
        registry.register(MixerBarObject(source: mixer, channel: .left),   as: "mixerlbar")
        registry.register(MixerBarObject(source: mixer, channel: .right),  as: "mixerrbar")

        registry.register(ExecBarObject(),    as: "execbar")
        registry.register(ExecGaugeObject(),  as: "execgauge")
        registry.register(ExecGraphObject(),  as: "execgraph")
        registry.register(ExeciBarObject(),   as: "execibar")
        registry.register(ExeciGaugeObject(), as: "execigauge")
        registry.register(ExeciGraphObject(), as: "execigraph")

        registry.register(PidExeObject(),     as: "pid_exe")
        registry.register(PidCmdlineObject(), as: "pid_cmdline")
        registry.register(CmdlineToPidObject(), as: "cmdline_to_pid")
        registry.register(PidCwdObject(),     as: "pid_cwd")
        registry.register(PidInfoObject(field: .parent),     as: "pid_parent")
        registry.register(PidInfoObject(field: .uid),        as: "pid_uid")
        registry.register(PidInfoObject(field: .euid),       as: "pid_euid")
        registry.register(PidInfoObject(field: .gid),        as: "pid_gid")
        registry.register(PidInfoObject(field: .egid),       as: "pid_egid")
        registry.register(PidInfoObject(field: .fsuid),      as: "pid_fsuid")
        registry.register(PidInfoObject(field: .fsgid),      as: "pid_fsgid")
        registry.register(PidInfoObject(field: .nice),       as: "pid_nice")
        registry.register(PidInfoObject(field: .priority),   as: "pid_priority")
        registry.register(PidInfoObject(field: .state),      as: "pid_state")
        registry.register(PidInfoObject(field: .stateShort), as: "pid_state_short")
        registry.register(PidInfoObject(field: .threads),    as: "pid_threads")
        registry.register(PidInfoObject(field: .timeUser),   as: "pid_time_usermode")
        registry.register(PidInfoObject(field: .timeKernel), as: "pid_time_kernelmode")
        registry.register(PidInfoObject(field: .timeTotal),  as: "pid_time")
        registry.register(PidInfoObject(field: .vmsize),     as: "pid_vmsize")
        registry.register(PidInfoObject(field: .vmrss),      as: "pid_vmrss")
        registry.register(PidIOObject(field: .read),         as: "pid_read")
        registry.register(PidIOObject(field: .write),        as: "pid_write")
        // macOS-native per-process memory (Lahey extensions; NOT Conky pid_vm* names,
        // whose Linux segment/peak/locked fields have no faithful proc_pidinfo source).
        registry.register(PidFootprintObject(field: .footprint), as: "pid_footprint")
        registry.register(PidFootprintObject(field: .peak),      as: "pid_footprint_peak")
        registry.register(PidFootprintObject(field: .wired),     as: "pid_wired")
        registry.register(PidSavedIDObject(field: .suid),    as: "pid_suid")
        registry.register(PidSavedIDObject(field: .sgid),    as: "pid_sgid")
        registry.register(PidEnvironObject(),     as: "pid_environ")
        registry.register(PidEnvironListObject(), as: "pid_environ_list")
        registry.register(PidThreadListObject(),  as: "pid_thread_list")
        registry.register(PidOpenFilesObject(),   as: "pid_openfiles")
        registry.register(PidStdinObject(),       as: "pid_stdin")
        registry.register(PidStdoutObject(),      as: "pid_stdout")
        registry.register(PidStderrObject(),      as: "pid_stderr")

        registry.register(ReadTCPObject(), as: "read_tcp")
        registry.register(ReadUDPObject(), as: "read_udp")
        registry.register(TCPPingObject(), as: "tcp_ping")

        registry.register(CatObject(), as: "cat")
        registry.register(ToBytesObject(), as: "to_bytes")
        registry.register(LinesObject(), as: "lines")
        registry.register(WordsObject(), as: "words")
        registry.register(HeadTailObject(mode: .head), as: "head")
        registry.register(HeadTailObject(mode: .tail), as: "tail")
        registry.register(SysctlByNameObject(), as: "sysctlbyname")

        let scroll = ScrollObject()
        registry.register(scroll, as: "scroll")
        scroll.registry = registry   // inject back-ref for ${...} sub-template in text portion

        // Text objects whose argument is itself conky.text: evaluate it as a
        // sub-template, then transform. Each needs the same registry back-ref.
        let lowercase = TextTransformObject(transform: asciiLowercased)
        let uppercase = TextTransformObject(transform: asciiUppercased)
        let startcase = TextTransformObject(transform: asciiStartcase)
        let rstrip = TextTransformObject(transform: asciiRstrip)
        let eval = EvalObject()
        let catp = CatpObject()
        let combine = CombineObject()
        let execp = ExecpObject()
        let execpi = ExecpiObject()
        for obj in [lowercase, uppercase, startcase, rstrip] { obj.registry = registry }
        eval.registry = registry
        catp.registry = registry
        combine.registry = registry
        execp.registry = registry
        execpi.registry = registry
        let texeci = TexeciObject(parseOutput: false)
        let texecpi = TexeciObject(parseOutput: true)
        texecpi.registry = registry
        registry.register(texeci, as: "texeci")
        registry.register(texecpi, as: "texecpi")
        registry.register(lowercase, as: "lowercase")
        registry.register(uppercase, as: "uppercase")
        registry.register(startcase, as: "startcase")
        registry.register(rstrip, as: "rstrip")
        registry.register(eval, as: "eval")
        registry.register(catp, as: "catp")
        registry.register(combine, as: "combine")
        registry.register(execp, as: "execp")
        registry.register(execpi, as: "execpi")

        // uid_name/gid_name: argument is conky.text (POSIX getpwuid/getgrgid).
        let uidName = UidNameObject()
        let gidName = GidNameObject()
        uidName.registry = registry
        gidName.registry = registry
        registry.register(uidName, as: "uid_name")
        registry.register(gidName, as: "gid_name")

        registry.registerCondition(IfRunningCondition(source: process), as: "if_running")
        registry.registerCondition(IfUpCondition(source: network),      as: "if_up")
        registry.registerCondition(IfMountedCondition(source: disk),    as: "if_mounted")
        registry.registerCondition(IfMatchCondition(),                  as: "if_match")
        registry.registerCondition(IfGwCondition(source: gateway),      as: "if_gw")
        registry.registerCondition(IfMixerMuteCondition(source: mixer),  as: "if_mixer_mute")

        registry.register(ColorObject(), as: "color")
        registry.register(OutlineColorObject(), as: "outlinecolor")
        registry.register(ShadeColorObject(), as: "shadecolor")
        for slot in 0..<config.colors.count {
            registry.register(PaletteColorObject(index: slot, palette: config.colors), as: "color\(slot)")
        }
        for slot in 0..<config.fontTemplates.count {
            registry.register(FontPaletteObject(index: slot, palette: config.fontTemplates), as: "font\(slot)")
        }

        for slot in 0..<config.templates.count {
            let template = TemplateObject(body: config.templates[slot])
            template.registry = registry
            registry.register(template, as: "template\(slot)")
        }

        // Update-count objects, sharing one counter (incremented each tick).
        registry.register(UpdatesObject(counter: updateCounter), as: "updates")
        let noUpdate = NoUpdateObject()
        noUpdate.registry = registry
        registry.register(noUpdate, as: "no_update")
        let blink = BlinkObject(counter: updateCounter)
        blink.registry = registry
        registry.register(blink, as: "blink")
        registry.registerCondition(IfUpdatenrCondition(counter: updateCounter), as: "if_updatenr")
        // updatereset = max if_updatenr argument across the template (set once,
        // matching Conky's parse-time set_updatereset).
        updateCounter.resetPeriod = IfUpdatenrCondition.resetPeriod(in: config.text)

        // Lua scripting (${lua}, lua_load). Load the configured scripts, then
        // register the lua objects against the shared interpreter.
        if let lua {
            for path in config.luaLoad { lua.loadFile(path) }
            registry.register(LuaObject(lua: lua, mode: .text),  as: "lua")
            let luaParse = LuaObject(lua: lua, mode: .parse)
            luaParse.registry = registry
            registry.register(luaParse,                          as: "lua_parse")
            registry.register(LuaObject(lua: lua, mode: .bar),   as: "lua_bar")
            registry.register(LuaObject(lua: lua, mode: .gauge), as: "lua_gauge")
            registry.register(LuaObject(lua: lua, mode: .graph), as: "lua_graph")
        }
    }

    /// Refresh all data sources, then evaluate the template into render fragments.
    func tick() -> [RenderFragment] {
        updateCounter.value += 1                 // Conky total_updates++ (conky.cc:765)
        sources.refreshAll()
        return TextTemplate(source: config.text).evaluate(registry: registry)
    }
}
