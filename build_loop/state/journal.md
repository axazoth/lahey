# Build loop journal

Append-only. One short entry per iteration: `[iter N] ported X via Y → done/deferred`.

(seed — no iterations yet)

[iter 1] ported swap/swapmax/swapfree/swapperc/swapbar via sysctl([CTL_VM, VM_SWAPUSAGE]) → done
[iter 2] ported downspeed/upspeed/downspeedf/upspeedf/totaldown/totalup/addr via getifaddrs NetworkSource (32-bit rollover correction) → done
[iter 3] ported fs_used/fs_free/fs_size/fs_used_perc/fs_free_perc/fs_bar/fs_type via getmntinfo DiskSource (statfs f_blocks/f_bfree/f_bavail, fs.cc:149-179) → done
[iter 4] ported kernel/sysname/nodename/machine via uname(3) UnameSource (common.cc:110-132) → done
[iter 5] ported battery/battery_percent/battery_short/battery_bar via IOPSCopyPowerSourcesInfo BatterySource (darwin.mm stubs; XRGBatteryMiner.m reference) → done
BUILD BATCH COMPLETE
[iter 6] ported processes/running_processes via sysctl([CTL_KERN, KERN_PROC, KERN_PROC_ALL]) ProcessSource (darwin.mm:291-321, 872-892) → done
[iter 7] ported freq/freq_g via CPUFreqSource (sysctl CTL_HW/HW_CPU_FREQ; AS fallback hw.perflevel0.maxfreq; emits 0 on macOS 15 AS — no public freq sysctl; darwin.mm:1087-1101) → done
[iter 8] ported diskio/diskio_read/diskio_write (P2) + diskiograph/read/write (P3) via DiskIOSource (IOKit IOBlockStorageDriver Statistics "Bytes (Read)"/"Bytes (Written)"; darwin.mm:1108-1110 was a stub; bsdDeviceName from whole-disk IOMedia child) → done
[iter 9] ported downspeedgraph/upspeedgraph via NetworkGraphObject (per-iface history dict; raw bytes/s, renderer normalises; reuses NetworkSource getifaddrs data) → done
[iter 10] ported utime/tztime via strftimeUTC (gmtime_r) + strftimeInTZ (setenv/tzset/restore); parseTZTimeArg splits "timezone [format]" (timeinfo.cc:58-123) → done
[iter 11] ported mixer/mixerbar/mixerl/mixerr/mixerlbar/mixerrbar via MixerSource (CoreAudio kAudioDevicePropertyVolumeScalar; element 0/1/2 for master/left/right; per-channel fallback to master; named device arg ignored in v1; mixer.cc:59-151 remapped) → done
[iter 12] ported cat/to_bytes/head/tail/lines/words via Foundation (String(contentsOfFile:), parseSizeToBytes sscanf-like first-char multiplier, HeadTailObject nextcheck caching + trailing-newline normalisation matching tailstring(); misc.cc:73-74, common.cc:1000-1023, tailhead.cc:42-241) → done
[iter 13] ported distribution/user_number/user_names via sysctlbyname("kern.osproductversion") + getutxent() UserSessionSource (utmpx.h POSIX; GUI sessions may not appear — only terminal/SSH write records on modern macOS) → done
BUILD BATCH COMPLETE
[iter 14] ported memwired/memactive/meminactive via host_statistics64 wire_count/active_count/inactive_count (darwin.mm:616; pages_stolen correction omitted); ported nodename_short via UnameObject(.nodenameShort) truncating at '.' → done
[iter 15] ported top/top_mem/top_time via TopSource (sysctl KERN_PROC_ALL + proc_pidinfo PROC_PIDTASKINFO; CPU% normalized to total capacity; formatTopTime cascade); ported threads via processor_set_statistics(PROCESSOR_SET_LOAD_INFO) → done
[iter 16] ported if_running/if_up/if_mounted/if_match via ProcessSource.processNames (KERN_PROC_ALL p_comm, top.cc:131-146), NetworkSource.upInterfaces (IFF_UP|IFF_RUNNING, net_stat.cc:540-562), DiskSource.mounts (darwin.mm:395-411), evaluateIfMatch (algebra.cc:243-288 compare) → done
[iter 17] ported gw_iface/gw_ip via GatewaySource (SCDynamicStore "State:/Network/Global/IPv4" → PrimaryInterface + Router; linux.cc gateway funcs have no darwin.mm stub; SystemConfiguration is the native macOS approach) → done
[iter 18] ported execbar/execgauge/execgraph via getBarNum (exec.cc:202-218 sscanf-like parse, clamp [0,100]); ExecGraphObject keyed history per-command; ported if_gw via IfGwCondition (GatewaySource.gatewayInterface non-empty; core.cc:1564 gateway_exists) → done
[iter 19] ported execibar/execigauge/execigraph via parseExeciArg interval-cache + getBarNum (exec.cc:953-985 exec_flag::interval|bar/gauge/graph; same execbarval callback; cache keyed by command) → done
[iter 20] ported pid_exe/pid_cmdline via proc_pidpath (4096-byte buffer, PROC_PIDPATHINFO_MAXSIZE) + sysctl KERN_PROCARGS2 (parse argc+exec_path+padding+argv; join with spaces; proc.cc:171-293 Linux equiv) → done
BUILD BATCH COMPLETE
[batch7] ported memory group (memwithbuffers/bar/graph, memeasyfree, memavail, buffers, cached, shmem, memdirty, memlaundry, legacymem) via MemorySource reuse + MemUnsetObject → done
[batch7] ported user_time/user_times/user_terms via UserSessionSource utmpx ut_line+ut_tv + formatSeconds → done
[iter] ported format_time via pure do_format_time grammar port (timeinfo.cc:154-315) → done
[iter] ported sysctlbyname via SysctlByNameObject (sysctlbyname(3) numeric-then-string, mirrors freebsd.cc:757-781; FreeBSD-gated in conky, capability gain on Darwin) → done
BUILD BATCH COMPLETE
[batch-8] ported pid_parent/uid/euid/gid/egid/nice/state/state_short/threads/time_usermode/time_kernelmode/time/vmsize/vmrss via proc_pidinfo(PROC_PIDTASKALLINFO) → done
[iter] ported pid_read/pid_write via proc_pid_rusage(RUSAGE_INFO_V4) ri_diskio_* → done
[iter] ported uid_name/gid_name via getpwuid/getgrgid (sub-template arg seam) → done
[iter] ported iface/addrs/v6addrs via getifaddrs (multi AF_INET/AF_INET6 collection, IPv6 scope+prefix, ordered iface list) → done
[iter] ported pid_priority via PROC_PIDTASKALLINFO pbi_nice (20+nice, man 5 proc) → done
[batch-8] ported pid_environ + pid_environ_list via sysctl KERN_PROCARGS2 env block (stop at envp NUL, exclude apple[]) → done
[batch-8] ported pid_cwd via proc_pidinfo PROC_PIDVNODEPATHINFO (pvi_cdir.vip_path) → done
[iter] ported cmdline_to_pid via sysctl(KERN_PROC_ALL) + KERN_PROCARGS2 argv join substring match → done
[batch-8] ported pid_thread_list (PROC_PIDLISTTHREADS grow-loop, NULL-sizing returns 0) + pid_openfiles (PROC_PIDLISTFDS→proc_pidfdinfo PROC_PIDFDVNODEPATHINFO, VNODE fds only, deduped) → done
[batch-8] deferred pid_vmpeak/pid_vmhwm/pid_vmdata/pid_vmstk — Linux /proc status VM fields with no faithful macOS proc_pidinfo equivalent (no peak/per-segment metrics); operator must decide stub vs drop vs remap → deferred
BUILD BATCH COMPLETE
[batch9] ported battery_status + battery_time via IOPSGetPowerSourceDescription (canonicalStatus + kIOPSTimeTo{Empty,FullCharge}Key) → done
[batch9] ported pid_stdin/pid_stdout/pid_stderr via proc_pidfdinfo(fd 0/1/2, PROC_PIDFDVNODEPATHINFO) pvip.vip_path → done
[iter] ported free_bufcache/free_cached via MemUnsetObject (linux-only fields, 0B on Darwin) → done
[batch9] ported pid_suid/pid_sgid via sysctl(KERN_PROC_PID) kp_eproc.e_pcred.p_svuid/p_svgid (proc_bsdinfo lacks saved-set ids) → done
[batch9] ported conky_version + conky_build_arch via static LaheyVersion + UnameSource (uname -sm) → done; version (DragonFly-only) → deferred
[batch-9] ported fs_bar_free via DiskBarObject(free:true) availFraction → done
[iter] ported keyboard_layout via Carbon TIS (TISCopyCurrentKeyboardInputSource + kTISPropertyLocalizedName) → done
[batch-9] ported if_mixer_mute via MixerSource.isMuted (kAudioDevicePropertyMute, fallback volume==0) → done
[iter] ported key_caps_lock via CGEventSource.flagsState(.combinedSessionState) → done
[iter] ported top_io via TopSource+proc_pid_rusage(ri_diskio_*) deltas, io_perc sort, gated by ioEnabled → done
[batch-9] ported battery_power_draw via IOPMPowerSource registry Amperage*Voltage -> done
[batch10] ported monitor + monitor_number via DisplaySource (NSScreen.screens count + index of NSScreen.main) → done
[batch10] ported read_tcp/read_udp/tcp_ping via BSD sockets (getaddrinfo+connect+poll); tcp_ping non-blocking connect timing usec/1000ms or "down" → done
[batch10] ported key_num_lock + key_scroll_lock via KeyboardLEDSource (IOHIDManager kHIDPage_LEDs element read) → done
[batch10] no faithful-native path for remaining 13 -> deferred: desktop/desktop_number/desktop_name (private CGS Spaces API), tcp_portmon (sysctl pcblist + port-range monitor + sub-item grammar; scope decision), iconv_start/iconv_stop (paired-marker parser infra), pid_chroot/fsuid/fsgid/vmexe/vmlck/vmlib/vmpte (Linux /proc-only) -> deferred
BUILD BATCH COMPLETE

[iter] ported pid_fsuid/pid_fsgid via proc_pidinfo PROC_PIDTASKALLINFO pbi_uid/pbi_gid (fs-id→effective remap) → done
[batch-11] ported tcp_portmon via sysctl net.inet.tcp.pcblist64 walk (xtcpcb64/xinpcb64), TCPS_ESTABLISHED filter + local-port range; items count/rip/lip/rport/lport/rhost/lhost/rservice/lservice (libtcp-portmon.cc:317-446) → done
[iter] ported desktop + desktop_number via private CGS Spaces API (CGSCopyManagedDisplaySpaces, dlsym) → done

[iter] deferred mouse_speed: conky object is #ifdef BUILD_X11 only (core.cc:883, no darwin.mm impl); no public macOS API (HIDMouseAcceleration via private IORegistryEntrySetCFProperty only) and X11 linear threshold has no faithful analog to macOS logarithmic accel curve → deferred (operator: drop vs stub)
BUILD BATCH COMPLETE
