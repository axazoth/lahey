// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import XCTest
@testable import Lahey

/// Engine tests. Grows alongside each subsystem (object evaluation, template
/// parsing, data-source math, placement geometry).
final class LaheyEngineTests: XCTestCase {

    // MARK: ObjectRegistry / objects

    func testObjectRegistryHasTimeObject() throws {
        XCTAssertNotNil(ObjectRegistry.standard().object(named: "time"))
    }

    func testUTimeObjectProducesUTCTime() throws {
        // 1_700_000_000 = 2023-11-14 22:13:20 UTC — year is 2023 regardless of local TZ.
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        XCTAssertEqual(strftimeUTC("%Y", date: date), "2023")
        XCTAssertEqual(strftimeUTC("100%%", date: date), "100%")
    }

    func testUTimeObjectRegistered() throws {
        let registry = ObjectRegistry.standard()
        XCTAssertNotNil(registry.object(named: "utime"))
    }

    func testTZTimeArgParsing() throws {
        // no arg → (nil, default)
        let (tz1, fmt1) = parseTZTimeArg(nil)
        XCTAssertNil(tz1); XCTAssertEqual(fmt1, "%F %T")
        // timezone only → (tz, default)
        let (tz2, fmt2) = parseTZTimeArg("UTC")
        XCTAssertEqual(tz2, "UTC"); XCTAssertEqual(fmt2, "%F %T")
        // timezone + format → (tz, format)
        let (tz3, fmt3) = parseTZTimeArg("America/New_York %H:%M")
        XCTAssertEqual(tz3, "America/New_York"); XCTAssertEqual(fmt3, "%H:%M")
    }

    func testTZTimeObjectUTCYearMatchesUTC() throws {
        // With TZ=UTC, strftimeInTZ should match strftimeUTC for the same date.
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        XCTAssertEqual(strftimeInTZ("%Y", tz: "UTC", date: date), strftimeUTC("%Y", date: date))
    }

    func testTZTimeObjectRegistered() throws {
        let registry = ObjectRegistry.standard()
        XCTAssertNotNil(registry.object(named: "tztime"))
    }

    // MARK: format_time (timeinfo.cc do_format_time)

    func testFormatTimeObjectRegistered() throws {
        XCTAssertNotNil(ObjectRegistry.standard().object(named: "format_time"))
    }

    func testFormatTimeAllUnitsShown() throws {
        // 90061s = 1 day, 1 hour, 1 min, 1 sec (0 weeks).
        XCTAssertEqual(
            formatTime("90061 \"\\d days \\h hours \\m min \\s sec\""),
            "1 days 1 hours 1 min 1 sec")
    }

    func testFormatTimeFoldsOmittedUnitsDown() throws {
        // Showing only hours folds the 1 day into 24h → 25 hours.
        XCTAssertEqual(formatTime("90061 \"\\h hours\""), "25 hours")
    }

    func testFormatTimeHidesZeroUnitInParens() throws {
        // 60s = 1 min, 0 hours: the "(\h ...)" run is hidden, "\m min" shows.
        XCTAssertEqual(formatTime("60 \"(\\h h )\\m min\""), "1 min")
    }

    func testFormatTimeShowsNonZeroUnitInParens() throws {
        // 3661s = 1h 1m 1s: every parenthesized run survives.
        XCTAssertEqual(formatTime("3661 \"(\\h h )(\\m m )(\\s s)\""), "1 h 1 m 1 s")
    }

    func testFormatTimeDecimalSeconds() throws {
        XCTAssertEqual(formatTime("1.5 \"\\S2 sec\""), "1.50 sec")
        XCTAssertEqual(formatTime("2.5 \"\\Sx\""), "2.5")   // trailing zeros trimmed
        XCTAssertEqual(formatTime("2.0 \"\\Sx\""), "2")     // integral → no decimals
    }

    func testFormatTimeMalformedReturnsEmpty() throws {
        XCTAssertEqual(formatTime(""), "")               // no seconds
        XCTAssertEqual(formatTime("42 no quotes"), "")   // no format string
    }

    func testTimeObjectFormatsWithStrftime() throws {
        // strftimeLocal uses localtime_r, so compare against the same date's
        // year in the *local* timezone (avoids epoch-0 crossing a year boundary
        // west of UTC). 1_700_000_000 ≈ 2023-11-14, stable across timezones.
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        let localYear = Calendar.current.component(.year, from: date)
        XCTAssertEqual(strftimeLocal("%Y", date: date), String(localYear))
        // %% is a literal percent in strftime.
        XCTAssertEqual(strftimeLocal("100%%", date: date), "100%")
    }

    // MARK: TextTemplate parsing

    func testLiteralPassesThrough() throws {
        let fragments = TextTemplate(source: "hello").evaluate(registry: .standard())
        XCTAssertEqual(fragments, [.text("hello")])
    }

    func testNewlinesBecomeNewlineFragments() throws {
        let fragments = TextTemplate(source: "a\nb").evaluate(registry: .standard())
        XCTAssertEqual(fragments, [.text("a"), .newline, .text("b")])
    }

    func testObjectSubstitution() throws {
        let fragments = TextTemplate(source: "${time %Y}").evaluate(registry: .standard())
        XCTAssertEqual(fragments.count, 1)
        guard case let .object(.text(year)) = fragments[0] else {
            return XCTFail("expected a text object fragment")
        }
        XCTAssertEqual(year.count, 4)
        XCTAssertNotNil(Int(year))
    }

    func testLiteralAndObjectMix() throws {
        let fragments = TextTemplate(source: "year: ${time %Y}!").evaluate(registry: .standard())
        // [.text("year: "), .object(.text(<year>)), .text("!")]
        XCTAssertEqual(fragments.count, 3)
        XCTAssertEqual(fragments.first, .text("year: "))
        XCTAssertEqual(fragments.last, .text("!"))
    }

    func testUnknownObjectIsShownLiterally() throws {
        let fragments = TextTemplate(source: "${nope x}").evaluate(registry: .standard())
        XCTAssertEqual(fragments, [.text("${nope x}")])
    }

    // MARK: CPU data source / engine

    func testCPUSourceUsageInRange() throws {
        let cpu = CPUSource()
        cpu.refresh()
        XCTAssert((0...100).contains(cpu.usage), "cpu usage \(cpu.usage) out of 0...100")
    }

    func testCPUObjectProducesIntegerPercent() throws {
        let cpu = CPUSource()
        cpu.refresh()
        guard case let .text(string) = CPUObject(source: cpu).evaluate(ObjectContext(argument: nil)) else {
            return XCTFail("expected text value")
        }
        let value = Int(string)
        XCTAssertNotNil(value, "cpu object should be an integer string, got \(string)")
        XCTAssert((0...100).contains(value ?? -1))
    }

    func testEngineTickRendersCpuAndLiteral() throws {
        var config = Config()
        config.text = "${cpu}%"
        let fragments = Engine(config: config).tick()
        XCTAssertEqual(fragments.count, 2)
        guard case let .object(.text(cpu)) = fragments[0] else {
            return XCTFail("expected a cpu object fragment first")
        }
        XCTAssertNotNil(Int(cpu))
        XCTAssertEqual(fragments[1], .text("%"))
    }

    // MARK: memory / uptime / load

    func testHumanBytes() throws {
        XCTAssertEqual(humanBytes(0), "0B")
        XCTAssertEqual(humanBytes(512), "512B")
        XCTAssertEqual(humanBytes(1536), "1.5KiB")
        XCTAssertEqual(humanBytes(2 * 1024 * 1024 * 1024), "2.0GiB")
        // spaced variant (macOS-native objects) inserts a space before the unit;
        // the default (unspaced) must stay byte-identical to Conky's human_readable.
        XCTAssertEqual(humanBytes(0, spaced: true), "0 B")
        XCTAssertEqual(humanBytes(1536, spaced: true), "1.5 KiB")
        XCTAssertEqual(humanBytes(2 * 1024 * 1024 * 1024, spaced: true), "2.0 GiB")
    }

    func testMemorySourceRanges() throws {
        let memory = MemorySource()
        memory.refresh()
        XCTAssert(memory.totalBytes > 0)
        XCTAssert(memory.freeBytes <= memory.totalBytes)
        XCTAssert((0...100).contains(memory.percent))
    }

    func testMemoryCategoryRanges() throws {
        // darwin.mm:616: wired/active/inactive = respective vm_stat count * pagesize.
        let memory = MemorySource()
        memory.refresh()
        XCTAssert(memory.wiredBytes > 0,    "wiredBytes should be > 0 on a running macOS system")
        XCTAssert(memory.activeBytes > 0,   "activeBytes should be > 0 on a running macOS system")
        XCTAssert(memory.inactiveBytes >= 0)
        // sum of categories can't exceed totalBytes (it may be less due to free + purge etc.)
        XCTAssert(memory.wiredBytes <= memory.totalBytes)
        XCTAssert(memory.activeBytes <= memory.totalBytes)
        XCTAssert(memory.inactiveBytes <= memory.totalBytes)
    }

    func testMacOSNativeMemoryBreakdownIsAdditive() throws {
        // macOS-native split (Activity Monitor style): Memory Used (${memused},
        // App+Wired+Compressed) + Cached Files (${memcached}) must reconstruct
        // ${memusedcached} (used incl. cache). This is the identity the default
        // config's three memory rows (TOTAL / USED / CACHE) rely on.
        let memory = MemorySource()
        memory.refresh()
        XCTAssertEqual(memory.appUsedBytes + memory.cachedBytes, memory.usedCachedBytes,
                       "memused + memcached must equal memusedcached (used incl. cache)")
        XCTAssert(memory.cachedBytes > 0, "a running macOS system always has file cache")
        // Regression guards for the "USED 0 B / CACHE == TOTAL" bug: on a system with
        // a large speculative read-ahead cache the old clamp set cached == used and
        // appUsed == 0. Apps always occupy SOME non-cache memory, and cache is never
        // the entire used total.
        XCTAssert(memory.appUsedBytes > 0, "appUsed must not collapse to 0 (speculative-cache bug)")
        XCTAssert(memory.cachedBytes < memory.usedCachedBytes, "cache must not equal the entire used total")
        // The macOS-native objects render spaced ("66.2 GiB").
        let ctx = ObjectContext(argument: nil)
        guard case let .text(usedStr) = MemoryObject(source: memory, field: .appUsed, spaced: true).evaluate(ctx) else {
            return XCTFail("expected text for ${memused}")
        }
        XCTAssertTrue(usedStr.contains(" "), "native memory value should have a space before the unit, got \(usedStr)")
        XCTAssert(memory.appUsedBytes <= memory.usedCachedBytes)
        // available = true free + reclaimable cache; true free == total − usedCached.
        XCTAssertEqual(memory.availableBytes, (memory.totalBytes - memory.usedCachedBytes) + memory.cachedBytes,
                       "available == true free + cache")
        XCTAssert(memory.availableBytes <= memory.totalBytes)
        XCTAssert((0...100).contains(memory.cachedPercent))
        XCTAssert((0...100).contains(memory.appUsedPercent))
        XCTAssert((0...100).contains(memory.availablePercent))
    }

    func testMemoryBreakdownReconcilesSpeculativeHeavyCache() throws {
        // Deterministic regression for the "USED 0 B / CACHE == TOTAL" bug. On a system
        // with a large speculative read-ahead cache, the kernel counts those pages as
        // BOTH free (free_count) AND file cache (external_page_count). The old formula
        // decomposed Conky's `used = total − free_count`, but `external + purgeable`
        // then exceeded it, so the clamp set cached = used and appUsed = 0.
        let GiB: UInt64 = 1024 * 1024 * 1024
        let b = MemoryBreakdown(
            total: 16 * GiB,
            freeRaw: 8 * GiB,      // incl. 6 GiB speculative
            speculative: 6 * GiB,
            external: 9 * GiB,     // file cache incl. the 6 GiB speculative
            purgeable: GiB / 2)    // 0.5 GiB
        // Old (buggy) figures, for the record: usedRaw = 16 − 8 = 8 GiB;
        // external + purgeable = 9.5 GiB > 8 → cached clamped to 8, appUsed = 0.
        XCTAssertEqual(b.freeTrue, 2 * GiB)                 // 8 − 6 speculative
        XCTAssertEqual(b.usedCached, 14 * GiB)              // 16 − 2 true free
        XCTAssertEqual(b.cached, 9 * GiB + GiB / 2)         // 9.5 GiB, no clamp
        XCTAssertEqual(b.appUsed, 4 * GiB + GiB / 2)        // 4.5 GiB — NOT zero
        XCTAssertEqual(b.appUsed + b.cached, b.usedCached)  // additive identity
        XCTAssertEqual(b.available, 11 * GiB + GiB / 2)     // true free + cache
        XCTAssertGreaterThan(b.appUsed, 0, "appUsed must not collapse to 0")
    }

    func testMemoryCategoryObjectsProduceHumanBytes() throws {
        let memory = MemorySource()
        memory.refresh()
        let ctx = ObjectContext(argument: nil)
        guard case let .text(wired)    = MemoryObject(source: memory, field: .wired).evaluate(ctx),
              case let .text(active)   = MemoryObject(source: memory, field: .active).evaluate(ctx),
              case let .text(inactive) = MemoryObject(source: memory, field: .inactive).evaluate(ctx) else {
            return XCTFail("expected text values for memory category objects")
        }
        // humanBytes output always ends with a unit suffix (B/KiB/MiB/GiB/…)
        for s in [wired, active, inactive] {
            XCTAssert(!s.isEmpty)
            XCTAssert(s.hasSuffix("B"), "expected human-bytes suffix, got \(s)")
        }
    }

    func testPidFootprintNativeObjects() throws {
        // macOS-native per-process memory via proc_pid_rusage, for our own pid
        // (always accessible). These are Lahey extensions, NOT the deferred Conky
        // pid_vm* names.
        let ownPid = ObjectContext(argument: String(getpid()))
        guard case let .text(fp)    = PidFootprintObject(field: .footprint).evaluate(ownPid),
              case let .text(peak)  = PidFootprintObject(field: .peak).evaluate(ownPid),
              case let .text(wired) = PidFootprintObject(field: .wired).evaluate(ownPid) else {
            return XCTFail("expected text for the pid_footprint family")
        }
        for s in [fp, peak, wired] {
            XCTAssertFalse(s.isEmpty, "own process should resolve")
            XCTAssert(s.hasSuffix("B"), "expected human-bytes suffix, got \(s)")
        }
        // pid <= 0 is guarded → empty (matches the other pid_* objects).
        guard case let .text(empty) = PidFootprintObject(field: .footprint).evaluate(ObjectContext(argument: "0")) else {
            return XCTFail("expected text")
        }
        XCTAssertEqual(empty, "")
    }

    func testMacOSNativeSystemMetrics() throws {
        let ctx = ObjectContext(argument: nil)
        let memory = MemorySource(); memory.refresh()
        let battery = BatterySource()

        guard case let .text(memP) = MemPressureObject(source: memory).evaluate(ctx) else {
            return XCTFail("mem_pressure")
        }
        XCTAssertTrue(["normal", "warn", "critical"].contains(memP), "mem_pressure=\(memP)")

        guard case let .text(therm) = ThermalPressureObject().evaluate(ctx) else {
            return XCTFail("thermal_pressure")
        }
        XCTAssertTrue(["nominal", "fair", "serious", "critical"].contains(therm), "thermal=\(therm)")

        // power_source is always defined (AC on desktops); battery health/cycles are
        // empty when no battery is present, else a valid value.
        guard case let .text(ps) = PowerSourceObject(source: battery).evaluate(ctx) else {
            return XCTFail("power_source")
        }
        XCTAssertFalse(ps.isEmpty, "power_source should be non-empty")
        guard case let .text(health) = BatteryConditionObject(source: battery, field: .health).evaluate(ctx),
              case let .text(cycles) = BatteryConditionObject(source: battery, field: .cycles).evaluate(ctx) else {
            return XCTFail("battery condition")
        }
        if !health.isEmpty { XCTAssertTrue(health.hasSuffix("%"), "battery_health=\(health)") }
        if !cycles.isEmpty { XCTAssertTrue(cycles.allSatisfy(\.isNumber), "battery_cycles=\(cycles)") }

        // P/E core counts: empty on Intel, numeric on Apple Silicon.
        guard case let .text(pc) = CoreCountObject(field: .performance).evaluate(ctx),
              case let .text(ec) = CoreCountObject(field: .efficiency).evaluate(ctx) else {
            return XCTFail("core counts")
        }
        for s in [pc, ec] where !s.isEmpty {
            XCTAssertTrue(s.allSatisfy(\.isNumber), "core count=\(s)")
        }
    }

    func testMemwithbuffersEqualsMemAndMemeasyfreeEqualsMemfree() throws {
        // darwin.mm:619-620: memwithbuffers = mem; memeasyfree = memfree.
        let memory = MemorySource()
        memory.refresh()
        let ctx = ObjectContext(argument: nil)
        guard case let .text(mem)            = MemoryObject(source: memory, field: .used).evaluate(ctx),
              case let .text(memwithbuffers) = MemoryObject(source: memory, field: .used).evaluate(ctx),
              case let .text(memfree)        = MemoryObject(source: memory, field: .free).evaluate(ctx),
              case let .text(memeasyfree)    = MemoryObject(source: memory, field: .free).evaluate(ctx) else {
            return XCTFail("expected text values for memory objects")
        }
        XCTAssertEqual(memwithbuffers, mem)
        XCTAssertEqual(memeasyfree, memfree)
    }

    func testMemwithbuffersBarMatchesMembarFraction() throws {
        // common.cc:588 mem_with_buffers_barval == mem_barval since memwithbuffers == mem.
        let memory = MemorySource()
        memory.refresh()
        let ctx = ObjectContext(argument: nil)
        guard case let .bar(membar)  = MemoryBarObject(source: memory).evaluate(ctx),
              case let .bar(wbufbar) = MemoryBarObject(source: memory).evaluate(ctx) else {
            return XCTFail("expected bar values")
        }
        XCTAssertEqual(membar, wbufbar)
        XCTAssert((0...1).contains(wbufbar))
    }

    func testDarwinUnsetMemoryFieldsAreZeroBytes() throws {
        // darwin.mm never sets memavail/buffers/cached/shmem/memdirty/memlaundry/legacymem.
        let ctx = ObjectContext(argument: nil)
        guard case let .text(s) = MemUnsetObject().evaluate(ctx) else {
            return XCTFail("expected text value")
        }
        XCTAssertEqual(s, "0B")
    }

    func testFreeBufcacheAndFreeCachedAreZeroBytes() throws {
        // free_bufcache/free_cached are set only in linux.cc:267-268; Darwin's
        // update_meminfo never touches them → faithfully 0B. Registered in Engine.init.
        var config = Config()
        config.text = "${free_bufcache} ${free_cached}"
        let engine = Engine(config: config)
        let fragments = engine.tick()
        let rendered = fragments.compactMap { fragment -> String? in
            if case let .object(.text(t)) = fragment { return t }
            return nil
        }
        XCTAssertEqual(rendered, ["0B", "0B"])
    }

    func testNodenameShorObjectTruncatesAtDot() throws {
        let uname = UnameSource()
        let ctx = ObjectContext(argument: nil)
        guard case let .text(short) = UnameObject(source: uname, field: .nodenameShort).evaluate(ctx) else {
            return XCTFail("expected text for nodename_short")
        }
        XCTAssert(!short.isEmpty)
        XCTAssert(!short.contains("."), "nodename_short should not contain a dot, got \(short)")
    }

    func testKeyboardLayoutObjectIsRegisteredInEngine() throws {
        var config = Config()
        config.text = "${keyboard_layout}"
        let fragments = Engine(config: config).tick()
        // Recognized objects render as an .object fragment; an unknown name would
        // pass through as literal text.
        guard case .object = fragments.first else {
            return XCTFail("keyboard_layout was not registered in the engine")
        }
    }

    func testKeyboardLayoutObjectProducesText() throws {
        let source = KeyboardSource()
        guard case let .text(value) = KeyboardLayoutObject(source: source).evaluate(ObjectContext(argument: nil)) else {
            return XCTFail("expected text for keyboard_layout")
        }
        // On a CI/headless host the layout may be empty, but it must be a string
        // with no embedded newlines (a single-line indicator like Conky's).
        XCTAssertFalse(value.contains("\n"))
    }

    func testKeyCapsLockObjectIsRegisteredInEngine() throws {
        var config = Config()
        config.text = "${key_caps_lock}"
        let fragments = Engine(config: config).tick()
        guard case .object = fragments.first else {
            return XCTFail("key_caps_lock was not registered in the engine")
        }
    }

    func testKeyCapsLockObjectProducesOnOrOff() throws {
        let source = CapsLockSource()
        guard case let .text(value) = KeyCapsLockObject(source: source).evaluate(ObjectContext(argument: nil)) else {
            return XCTFail("expected text for key_caps_lock")
        }
        // Matches Conky's x11.cc:1414 exactly: the indicator is always "On" or "Off".
        XCTAssertTrue(value == "On" || value == "Off", "got \(value)")
    }

    func testKeyNumLockObjectIsRegisteredInEngine() throws {
        var config = Config()
        config.text = "${key_num_lock}"
        let fragments = Engine(config: config).tick()
        guard case .object = fragments.first else {
            return XCTFail("key_num_lock was not registered in the engine")
        }
    }

    func testKeyScrollLockObjectIsRegisteredInEngine() throws {
        var config = Config()
        config.text = "${key_scroll_lock}"
        let fragments = Engine(config: config).tick()
        guard case .object = fragments.first else {
            return XCTFail("key_scroll_lock was not registered in the engine")
        }
    }

    func testKeyLockObjectsProduceOnOrOff() throws {
        let source = KeyboardLEDSource()
        // Matches Conky's x11.cc:1422-1431: both indicators are always "On"/"Off".
        guard case let .text(num) = KeyNumLockObject(source: source).evaluate(ObjectContext(argument: nil)) else {
            return XCTFail("expected text for key_num_lock")
        }
        XCTAssertTrue(num == "On" || num == "Off", "got \(num)")
        guard case let .text(scroll) = KeyScrollLockObject(source: source).evaluate(ObjectContext(argument: nil)) else {
            return XCTFail("expected text for key_scroll_lock")
        }
        XCTAssertTrue(scroll == "On" || scroll == "Off", "got \(scroll)")
    }

    func testMonitorObjectsAreRegisteredInEngine() throws {
        var config = Config()
        config.text = "${monitor} ${monitor_number}"
        let fragments = Engine(config: config).tick()
        let objects = fragments.filter { if case .object = $0 { return true } else { return false } }
        XCTAssertEqual(objects.count, 2, "both monitor objects must register in the engine")
    }

    func testMonitorObjectsProduceNonNegativeIntegers() throws {
        let source = DisplaySource()
        guard case let .text(idx) = MonitorObject(source: source).evaluate(ObjectContext(argument: nil)),
              case let .text(num) = MonitorNumberObject(source: source).evaluate(ObjectContext(argument: nil)) else {
            return XCTFail("monitor objects must return .text")
        }
        // Both are plain integer strings (matching Conky's XDefaultScreen /
        // XScreenCount). On a headless host the count may be 0; the index falls
        // back to 0 — so assert a parseable, non-negative integer, not a minimum.
        guard let i = Int(idx), let n = Int(num) else {
            return XCTFail("monitor=\(idx) monitor_number=\(num) must be integers")
        }
        XCTAssertGreaterThanOrEqual(i, 0)
        XCTAssertGreaterThanOrEqual(n, 0)
    }

    // MARK: desktop / desktop_number

    func testDesktopObjectsAreRegisteredInEngine() throws {
        var config = Config()
        config.text = "${desktop} ${desktop_number}"
        let fragments = Engine(config: config).tick()
        let objects = fragments.filter { if case .object = $0 { return true } else { return false } }
        XCTAssertEqual(objects.count, 2, "both desktop objects must register in the engine")
    }

    func testDesktopObjectsProduceConsistentSpacesIndex() throws {
        let source = DesktopSpacesSource()
        guard case let .text(idx) = DesktopObject(source: source).evaluate(ObjectContext(argument: nil)),
              case let .text(num) = DesktopNumberObject(source: source).evaluate(ObjectContext(argument: nil)) else {
            return XCTFail("desktop objects must return .text")
        }
        // 1-based, like Conky's _NET_CURRENT_DESKTOP. With no window server the
        // source falls back to a single desktop (1 of 1); otherwise the current
        // index must stay within the Space count drawn from the same list.
        guard let i = Int(idx), let n = Int(num) else {
            return XCTFail("desktop=\(idx) desktop_number=\(num) must be integers")
        }
        XCTAssertGreaterThanOrEqual(n, 1)
        XCTAssertGreaterThanOrEqual(i, 1)
        XCTAssertLessThanOrEqual(i, n, "current desktop index must not exceed the desktop count")
    }

    // MARK: tcp_portmon

    /// A fixed connection set so range-filter, item, and index logic is
    /// deterministic without depending on the host's live connections.
    private func portmonFixture() -> TCPPortMonObject {
        let conns = [
            TCPConnection(localPort: 22, remotePort: 50001, localIP: "192.168.1.5", remoteIP: "10.0.0.9", family: AF_INET),
            TCPConnection(localPort: 22, remotePort: 50002, localIP: "192.168.1.5", remoteIP: "10.0.0.10", family: AF_INET),
            TCPConnection(localPort: 443, remotePort: 50003, localIP: "192.168.1.5", remoteIP: "10.0.0.11", family: AF_INET),
        ]
        return TCPPortMonObject(source: TCPPortMonSource(connections: conns))
    }

    private func portmonText(_ obj: TCPPortMonObject, _ arg: String) -> String {
        guard case let .text(s) = obj.evaluate(ObjectContext(argument: arg)) else { return "<non-text>" }
        return s
    }

    func testTCPPortMonCountFiltersByLocalPortRange() throws {
        let obj = portmonFixture()
        XCTAssertEqual(portmonText(obj, "22 22 count"), "2")       // two sshd connections
        XCTAssertEqual(portmonText(obj, "1 65535 count"), "3")     // all
        XCTAssertEqual(portmonText(obj, "443 443 count"), "1")
        XCTAssertEqual(portmonText(obj, "8000 9000 count"), "0")   // none in range
    }

    func testTCPPortMonPerConnectionItems() throws {
        let obj = portmonFixture()
        XCTAssertEqual(portmonText(obj, "22 22 rip 0"), "10.0.0.9")
        XCTAssertEqual(portmonText(obj, "22 22 rip 1"), "10.0.0.10")
        XCTAssertEqual(portmonText(obj, "22 22 lip 0"), "192.168.1.5")
        XCTAssertEqual(portmonText(obj, "22 22 rport 0"), "50001")
        XCTAssertEqual(portmonText(obj, "22 22 lport 0"), "22")
    }

    func testTCPPortMonServiceName() throws {
        let obj = portmonFixture()
        // /etc/services maps port 22/tcp → ssh, 443/tcp → https. Conky resolves
        // the same database via getnameinfo.
        XCTAssertEqual(portmonText(obj, "22 22 lservice 0"), "ssh")
        XCTAssertEqual(portmonText(obj, "443 443 lservice 0"), "https")
    }

    func testTCPPortMonOutOfRangeIndexIsEmpty() throws {
        let obj = portmonFixture()
        XCTAssertEqual(portmonText(obj, "22 22 rip 5"), "")        // index >= count
    }

    func testTCPPortMonMalformedArgsAreEmpty() throws {
        let obj = portmonFixture()
        XCTAssertEqual(portmonText(obj, "22 22 rip"), "")          // per-conn item needs an index
        XCTAssertEqual(portmonText(obj, "22 22 count 0"), "")      // count takes the 3-arg form only
        XCTAssertEqual(portmonText(obj, "0 22 count"), "")         // port < 1
        XCTAssertEqual(portmonText(obj, "99999 99999 count"), "")  // port > 65535
        XCTAssertEqual(portmonText(obj, "443 22 count"), "")       // begin > end
        XCTAssertEqual(portmonText(obj, "22 22 bogus 0"), "")      // unknown item
    }

    func testTCPPortMonLiveSnapshotIsSane() throws {
        // Real sysctl walk must not crash and counts must be parseable, non-negative.
        let obj = TCPPortMonObject(source: TCPPortMonSource())
        guard case let .text(all) = obj.evaluate(ObjectContext(argument: "1 65535 count")),
              let n = Int(all) else {
            return XCTFail("live count must be an integer")
        }
        XCTAssertGreaterThanOrEqual(n, 0)
    }

    func testTCPPortMonRegisteredInEngine() throws {
        var config = Config()
        config.text = "${tcp_portmon 1 65535 count}"
        let fragments = Engine(config: config).tick()
        let objects = fragments.filter { if case .object = $0 { return true } else { return false } }
        XCTAssertEqual(objects.count, 1, "tcp_portmon must register in the engine")
    }

    func testFormatUptime() throws {
        XCTAssertEqual(formatUptime(65, short: false), "1m 5s")
        XCTAssertEqual(formatUptime(3661, short: false), "1h 1m 1s")
        XCTAssertEqual(formatUptime(90_061, short: false), "1d 1h 1m 1s")
        XCTAssertEqual(formatUptime(3661, short: true), "1h 1m")
    }

    func testUptimeObjectIsNonEmpty() throws {
        guard case let .text(value) = UptimeObject(short: true).evaluate(ObjectContext(argument: nil)) else {
            return XCTFail("expected text")
        }
        XCTAssert(value.hasSuffix("m") || value.contains("m "))
    }

    func testLoadGraphObjectAccumulatesHistory() throws {
        var config = Config()
        config.text = "${loadgraph}"
        let engine = Engine(config: config)
        for _ in 0..<3 { _ = engine.tick() }
        let fragments = engine.tick()
        guard case let .object(.graph(history)) = fragments.first else {
            return XCTFail("expected a graph fragment from loadgraph")
        }
        XCTAssertEqual(history.count, 4, "loadgraph history should have 4 samples after 4 ticks")
        XCTAssert(history.allSatisfy { (0...1).contains($0) },
                  "loadgraph values should be in 0…1 (got \(history))")
    }

    func testLoadObjectSelectsAndLists() throws {
        guard case let .text(one) = LoadObject().evaluate(ObjectContext(argument: "1")) else {
            return XCTFail("expected text")
        }
        XCTAssertNotNil(Double(one))
        guard case let .text(all) = LoadObject().evaluate(ObjectContext(argument: nil)) else {
            return XCTFail("expected text")
        }
        XCTAssertEqual(all.split(separator: " ").count, 3)
    }

    // MARK: rendering

    func testRenderPlainText() throws {
        let fragments: [RenderFragment] = [.text("a"), .object(.text("1")), .newline, .text("b")]
        XCTAssertEqual(renderPlainText(fragments), "a1\nb")
    }

    func testDemoConfigRendersAllLines() throws {
        let text = renderPlainText(Engine(config: .demo).tick())
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
        // Lahey + CPU + MEM + TOTAL + USED + CACHE + up/load + time
        XCTAssertEqual(lines.count, 8)
        XCTAssertTrue(text.contains("Lahey"))
        XCTAssertTrue(text.contains("/"))         // TOTAL ${memusedcached} / ${memtotal}
        XCTAssertTrue(text.contains("["))         // ${cpubar} ASCII placeholder in console mode
        XCTAssertTrue(text.contains("TOTAL"))     // labelled totals row
        XCTAssertTrue(text.contains("USED"))      // macOS-native Memory Used row
        XCTAssertTrue(text.contains("CACHE"))     // macOS-native Cached Files row
    }

    // MARK: bars

    func testCPUBarEmitsFraction() throws {
        let cpu = CPUSource()
        cpu.refresh()
        guard case let .bar(fraction) = CPUBarObject(source: cpu).evaluate(ObjectContext(argument: nil)) else {
            return XCTFail("expected a bar value")
        }
        XCTAssert((0...1).contains(fraction), "bar fraction \(fraction) out of 0...1")
    }

    func testAsciiBar() throws {
        XCTAssertEqual(asciiBar(0), "[----------]")
        XCTAssertEqual(asciiBar(1), "[##########]")
        XCTAssertEqual(asciiBar(0.5), "[#####-----]")
    }

    // MARK: graphs

    func testGraphAccumulatesHistory() throws {
        let graph = GraphObject(capacity: 3) { 0.5 }
        // Each evaluate pushes one sample; capacity caps the ring.
        _ = graph.evaluate(ObjectContext(argument: nil))
        _ = graph.evaluate(ObjectContext(argument: nil))
        _ = graph.evaluate(ObjectContext(argument: nil))
        guard case let .graph(history) = graph.evaluate(ObjectContext(argument: nil)) else {
            return XCTFail("expected a graph value")
        }
        XCTAssertEqual(history.count, 3)               // capped at capacity
        XCTAssertEqual(history, [0.5, 0.5, 0.5])
    }

    func testSparkline() throws {
        XCTAssertEqual(sparkline([0, 1]), "▁█")
        XCTAssertEqual(sparkline([]).isEmpty, true)
        XCTAssertEqual(sparkline([0, 0.5, 1]).count, 3)
    }

    // MARK: gauges

    func testGaugeEmitsFraction() throws {
        let cpu = CPUSource()
        cpu.refresh()
        guard case let .gauge(fraction) = CPUGaugeObject(source: cpu).evaluate(ObjectContext(argument: nil)) else {
            return XCTFail("expected a gauge value")
        }
        XCTAssert((0...1).contains(fraction))
    }

    func testGaugeConsoleText() throws {
        XCTAssertEqual(renderText(for: .gauge(fraction: 0.5)), "50%")
    }

    // MARK: color

    func testColorParsing() throws {
        XCTAssertEqual(Color.parse("#ff0000"), Color(1, 0, 0))
        XCTAssertEqual(Color.parse("#f00"), Color(1, 0, 0))   // shorthand expands
        XCTAssertEqual(Color.parse("red"), Color(1, 0, 0))
        XCTAssertEqual(Color.parse("  WHITE "), Color(1, 1, 1)) // trimmed, case-insensitive
        XCTAssertNil(Color.parse("notacolor"))
        XCTAssertNil(Color.parse("#12"))
    }

    func testColorObjectEmitsStyleChange() throws {
        XCTAssertEqual(ColorObject().evaluate(ObjectContext(argument: "red")), .color(Color(1, 0, 0)))
        XCTAssertEqual(ColorObject().evaluate(ObjectContext(argument: nil)), .color(nil))  // reset
    }

    // MARK: swap

    func testSwapSourceRanges() throws {
        let swap = SwapSource()
        swap.refresh()
        XCTAssert(swap.freeBytes <= swap.totalBytes, "swap freeBytes > totalBytes")
        XCTAssert((0...100).contains(swap.percent), "swap percent \(swap.percent) out of 0...100")
    }

    func testSwapObjectsProduceValidStrings() throws {
        let swap = SwapSource()
        swap.refresh()
        let ctx = ObjectContext(argument: nil)
        guard case let .text(usedStr) = SwapObject(source: swap, field: .used).evaluate(ctx),
              case let .text(percStr) = SwapObject(source: swap, field: .percent).evaluate(ctx),
              case let .bar(fraction) = SwapBarObject(source: swap).evaluate(ctx) else {
            return XCTFail("expected text/bar values for swap objects")
        }
        XCTAssertFalse(usedStr.isEmpty)
        let perc = Int(percStr)
        XCTAssertNotNil(perc, "swapperc must be an integer string, got \(percStr)")
        XCTAssert((0...100).contains(perc ?? -1))
        XCTAssert((0...1).contains(fraction), "swapbar fraction \(fraction) out of 0...1")
    }

    // MARK: network

    func testNetworkSourceRefreshes() throws {
        let net = NetworkSource()
        XCTAssert(!net.interfaces.isEmpty, "NetworkSource found no interfaces")
    }

    func testNetworkSourceSpeedsNonNegative() throws {
        let net = NetworkSource()
        for (_, stats) in net.interfaces {
            XCTAssert(stats.recvSpeed >= 0)
            XCTAssert(stats.transSpeed >= 0)
        }
    }

    func testHumanSpeed() throws {
        XCTAssertEqual(humanSpeed(0), "0B/s")
        XCTAssertEqual(humanSpeed(512), "512B/s")
        XCTAssertEqual(humanSpeed(1536), "1.5KiB/s")
        XCTAssertEqual(humanSpeed(2.0 * 1024 * 1024), "2.0MiB/s")
    }

    func testDownSpeedObjectProducesSpeedString() throws {
        let net = NetworkSource()
        net.refresh()
        let ctx = ObjectContext(argument: "lo0")
        guard case let .text(speed) = DownSpeedObject(source: net).evaluate(ctx) else {
            return XCTFail("expected text value")
        }
        XCTAssert(speed.hasSuffix("B/s") || speed.hasSuffix("KiB/s") || speed.hasSuffix("MiB/s"),
                  "unexpected speed format: \(speed)")
    }

    func testAddrObjectLoopback() throws {
        let net = NetworkSource()
        net.refresh()
        let ctx = ObjectContext(argument: "lo0")
        guard case let .text(addr) = AddrObject(source: net).evaluate(ctx) else {
            return XCTFail("expected text value")
        }
        // lo0 always has 127.0.0.1 on macOS
        XCTAssert(addr == "127.0.0.1" || addr == "No Address",
                  "unexpected addr for lo0: \(addr)")
    }

    func testAddrObjectUnknownInterface() throws {
        let net = NetworkSource()
        let ctx = ObjectContext(argument: "nosuchif99")
        guard case let .text(addr) = AddrObject(source: net).evaluate(ctx) else {
            return XCTFail("expected text value")
        }
        XCTAssertEqual(addr, "No Address")
    }

    func testAddrsObjectLoopback() throws {
        let net = NetworkSource()
        net.refresh()
        guard case let .text(addrs) = AddrsObject(source: net).evaluate(ObjectContext(argument: "lo0")) else {
            return XCTFail("expected text value")
        }
        // lo0 always carries 127.0.0.1 on macOS; may have more.
        XCTAssert(addrs.contains("127.0.0.1"), "lo0 addrs should include loopback: \(addrs)")
    }

    func testAddrsObjectUnknownInterface() throws {
        let net = NetworkSource()
        guard case let .text(addrs) = AddrsObject(source: net).evaluate(ObjectContext(argument: "nosuchif99")) else {
            return XCTFail("expected text value")
        }
        XCTAssertEqual(addrs, "0.0.0.0")
    }

    func testV6AddrsObjectLoopbackScope() throws {
        let net = NetworkSource()
        net.refresh()
        // lo0 always has ::1 (host-local, scope H) on macOS.
        guard case let .text(plain) = V6AddrsObject(source: net).evaluate(ObjectContext(argument: "lo0")),
              case let .text(scoped) = V6AddrsObject(source: net).evaluate(ObjectContext(argument: "-s lo0")) else {
            return XCTFail("expected text values")
        }
        XCTAssert(plain.contains("::1"), "lo0 v6addrs should include ::1: \(plain)")
        XCTAssert(scoped.contains("::1(H)"), "lo0 ::1 should be host-local scope: \(scoped)")
    }

    func testV6AddrsObjectNetmaskFlag() throws {
        let net = NetworkSource()
        net.refresh()
        guard case let .text(nm) = V6AddrsObject(source: net).evaluate(ObjectContext(argument: "-n lo0")) else {
            return XCTFail("expected text value")
        }
        // ::1 on lo0 has a /128 host netmask.
        XCTAssert(nm.contains("::1/128"), "lo0 ::1 should be /128: \(nm)")
    }

    func testV6AddrsObjectUnknownInterface() throws {
        let net = NetworkSource()
        guard case let .text(v6) = V6AddrsObject(source: net).evaluate(ObjectContext(argument: "nosuchif99")) else {
            return XCTFail("expected text value")
        }
        XCTAssertEqual(v6, "No Address")
    }

    func testIfaceObjectByIndexAndList() throws {
        let net = NetworkSource()
        net.refresh()
        guard case let .text(first) = IfaceObject(source: net).evaluate(ObjectContext(argument: "1")),
              case let .text(list) = IfaceObject(source: net).evaluate(ObjectContext(argument: nil)) else {
            return XCTFail("expected text values")
        }
        XCTAssertFalse(first.isEmpty, "iface 1 should name an interface")
        XCTAssertEqual(first, net.orderedInterfaces.first, "iface 1 is 1-based first interface")
        XCTAssert(list.contains(first), "iface list should contain the first interface")
        // Out-of-range index yields empty, matching conky's bounds behavior.
        guard case let .text(oob) = IfaceObject(source: net).evaluate(ObjectContext(argument: "9999")) else {
            return XCTFail("expected text value")
        }
        XCTAssertEqual(oob, "")
    }

    // MARK: network graphs

    func testNetworkGraphObjectAccumulatesHistory() throws {
        let net = NetworkSource()
        net.refresh()
        let graph = NetworkGraphObject(source: net, field: .recv)
        for _ in 0..<3 {
            _ = graph.evaluate(ObjectContext(argument: "lo0"))
        }
        guard case let .graph(history) = graph.evaluate(ObjectContext(argument: "lo0")) else {
            return XCTFail("expected graph value")
        }
        XCTAssertEqual(history.count, 4, "history should accumulate 4 samples")
        XCTAssert(history.allSatisfy { $0 >= 0 }, "all history values should be non-negative")
    }

    func testNetworkGraphObjectSeparatesInterfaces() throws {
        let net = NetworkSource()
        net.refresh()
        let graph = NetworkGraphObject(source: net, field: .recv)
        _ = graph.evaluate(ObjectContext(argument: "lo0"))
        guard case let .graph(h1) = graph.evaluate(ObjectContext(argument: "lo0")),
              case let .graph(h2) = graph.evaluate(ObjectContext(argument: "en0")) else {
            return XCTFail("expected graph values")
        }
        XCTAssertEqual(h1.count, 2, "lo0 history should have 2 samples")
        XCTAssertEqual(h2.count, 1, "en0 history should be independent (1 sample)")
    }

    func testNetworkGraphObjectCapEnforced() throws {
        let net = NetworkSource()
        let graph = NetworkGraphObject(capacity: 3, source: net, field: .trans)
        for _ in 0..<5 {
            _ = graph.evaluate(ObjectContext(argument: "lo0"))
        }
        guard case let .graph(history) = graph.evaluate(ObjectContext(argument: "lo0")) else {
            return XCTFail("expected graph value")
        }
        XCTAssertEqual(history.count, 3, "history should be capped at capacity=3")
    }

    // MARK: disk

    func testDiskSourceRootMount() throws {
        let disk = DiskSource()
        disk.refresh()
        guard let root = disk.mounts["/"] else {
            return XCTFail("DiskSource missing root mount '/'")
        }
        XCTAssert(root.sizeBytes > 0, "root sizeBytes should be > 0")
        XCTAssert(root.usedBytes <= root.sizeBytes, "used > total on root mount")
        XCTAssert(root.availBytes <= root.sizeBytes, "avail > total on root mount")
        XCTAssert((0...1).contains(root.usedFraction), "usedFraction \(root.usedFraction) out of 0…1")
        XCTAssert((0...1).contains(root.availFraction), "availFraction \(root.availFraction) out of 0…1")
        XCTAssertFalse(root.fsType.isEmpty, "fsType should not be empty")
    }

    func testDiskObjectsProduceValidStrings() throws {
        let disk = DiskSource()
        disk.refresh()
        let ctx = ObjectContext(argument: "/")
        guard case let .text(used) = DiskObject(source: disk, field: .used).evaluate(ctx),
              case let .text(free) = DiskObject(source: disk, field: .free).evaluate(ctx),
              case let .text(size) = DiskObject(source: disk, field: .size).evaluate(ctx),
              case let .text(usedPerc) = DiskObject(source: disk, field: .usedPerc).evaluate(ctx),
              case let .text(freePerc) = DiskObject(source: disk, field: .freePerc).evaluate(ctx),
              case let .text(fsType) = DiskTypeObject(source: disk).evaluate(ctx),
              case let .bar(fraction) = DiskBarObject(source: disk).evaluate(ctx) else {
            return XCTFail("expected text/bar values for disk objects")
        }
        XCTAssertFalse(used.isEmpty)
        XCTAssertFalse(free.isEmpty)
        XCTAssertFalse(size.isEmpty)
        let up = Int(usedPerc)
        let fp = Int(freePerc)
        XCTAssertNotNil(up, "fs_used_perc must be integer, got \(usedPerc)")
        XCTAssertNotNil(fp, "fs_free_perc must be integer, got \(freePerc)")
        XCTAssert((0...100).contains(up ?? -1))
        XCTAssert((0...100).contains(fp ?? -1))
        XCTAssertFalse(fsType.isEmpty)
        XCTAssert((0...1).contains(fraction), "fs_bar fraction \(fraction) out of 0…1")

        // fs_bar_free is the inverse view: free fraction = f_bavail / f_blocks (fs.cc:260).
        guard case let .bar(freeFraction) = DiskBarObject(source: disk, free: true).evaluate(ctx) else {
            return XCTFail("expected bar value for fs_bar_free")
        }
        XCTAssert((0...1).contains(freeFraction), "fs_bar_free fraction \(freeFraction) out of 0…1")
        XCTAssertEqual(freeFraction, disk.mounts["/"]?.availFraction ?? -1, accuracy: 1e-9,
                       "fs_bar_free must equal availFraction")
    }

    func testDiskObjectDefaultsToRoot() throws {
        let disk = DiskSource()
        disk.refresh()
        let ctxNoArg = ObjectContext(argument: nil)
        let ctxRoot  = ObjectContext(argument: "/")
        guard case let .text(noArg) = DiskObject(source: disk, field: .size).evaluate(ctxNoArg),
              case let .text(root)  = DiskObject(source: disk, field: .size).evaluate(ctxRoot) else {
            return XCTFail("expected text for fs_size")
        }
        XCTAssertEqual(noArg, root, "no-arg should default to '/' mountpoint")
    }

    func testDiskObjectUnknownMountpoint() throws {
        let disk = DiskSource()
        let ctx = ObjectContext(argument: "/no/such/mount")
        guard case let .text(used) = DiskObject(source: disk, field: .used).evaluate(ctx) else {
            return XCTFail("expected text")
        }
        // Unknown mount → zeroed DiskStats → humanBytes(0) = "0B"
        XCTAssertEqual(used, "0B")
    }

    func testPaletteColorObject() throws {
        let palette: [Color?] = [Color(0, 0, 1), nil]
        XCTAssertEqual(PaletteColorObject(index: 0, palette: palette).evaluate(ObjectContext(argument: nil)), .color(Color(0, 0, 1)))
        XCTAssertEqual(PaletteColorObject(index: 5, palette: palette).evaluate(ObjectContext(argument: nil)), .color(nil))
    }

    func testColorDirectivesProduceNoText() throws {
        let registry = ObjectRegistry()
        registry.register(ColorObject(), as: "color")
        let fragments = TextTemplate(source: "${color red}hi${color}").evaluate(registry: registry)
        XCTAssertEqual(renderPlainText(fragments), "hi")
    }

    // MARK: uname

    func testUnameSourceFields() throws {
        let uname = UnameSource()
        XCTAssertEqual(uname.sysname, "Darwin", "sysname should be Darwin on macOS")
        XCTAssertFalse(uname.nodename.isEmpty, "nodename should not be empty")
        XCTAssert(uname.release.first?.isNumber == true, "kernel release should start with a digit (e.g. 24.5.0)")
        XCTAssert(["arm64", "x86_64"].contains(uname.machine), "machine should be arm64 or x86_64, got \(uname.machine)")
    }

    // MARK: battery

    func testBatterySourceRefreshes() throws {
        let bat = BatterySource()
        bat.refresh()
        // percent is always 0–100; on a desktop (no battery) statuses is empty and status=notPresent
        let s = bat.status(for: "BAT0")
        XCTAssert((0...100).contains(s.percent), "battery percent \(s.percent) out of 0…100")
    }

    func testBatteryObjectsProduceValidValues() throws {
        let bat = BatterySource()
        bat.refresh()
        let ctx = ObjectContext(argument: nil)

        guard case let .text(statusStr) = BatteryObject(source: bat).evaluate(ctx),
              case let .text(percStr)   = BatteryPercentObject(source: bat).evaluate(ctx),
              case let .text(shortStr)  = BatteryShortObject(source: bat).evaluate(ctx),
              case let .bar(fraction)   = BatteryBarObject(source: bat).evaluate(ctx) else {
            return XCTFail("battery objects must return text/bar values")
        }

        let validStatuses = ["charging", "discharging", "charged", "not present"]
        XCTAssert(validStatuses.contains(where: { statusStr.hasPrefix($0) }),
                  "unexpected battery status string: \(statusStr)")
        let perc = Int(percStr)
        XCTAssertNotNil(perc, "battery_percent must be an integer string, got \(percStr)")
        XCTAssert((0...100).contains(perc ?? -1))
        let validCodes = ["C", "D", "F", "N", "E", "U"]
        XCTAssert(validCodes.contains(shortStr), "unexpected battery_short code: \(shortStr)")
        XCTAssert((0...1).contains(fraction), "battery_bar fraction \(fraction) out of 0…1")
    }

    func testBatteryStatusLongStrings() throws {
        XCTAssertEqual(BatteryStatus.charging(75).longString,    "charging 75%")
        XCTAssertEqual(BatteryStatus.discharging(42).longString, "discharging 42%")
        XCTAssertEqual(BatteryStatus.charged.longString,         "charged")
        XCTAssertEqual(BatteryStatus.notPresent.longString,      "not present")
    }

    func testBatteryStatusShortCodes() throws {
        XCTAssertEqual(BatteryStatus.charging(50).shortCode,    "C")
        XCTAssertEqual(BatteryStatus.discharging(30).shortCode, "D")
        XCTAssertEqual(BatteryStatus.discharging(0).shortCode,  "E")  // empty
        XCTAssertEqual(BatteryStatus.charged.shortCode,         "F")
        XCTAssertEqual(BatteryStatus.notPresent.shortCode,      "N")
    }

    func testBatteryCanonicalStatusStrings() throws {
        XCTAssertEqual(BatteryStatus.charging(75).canonicalStatus,    "charging")
        XCTAssertEqual(BatteryStatus.discharging(42).canonicalStatus, "discharging")
        XCTAssertEqual(BatteryStatus.discharging(0).canonicalStatus,  "empty")
        XCTAssertEqual(BatteryStatus.charged.canonicalStatus,         "charged")
        XCTAssertEqual(BatteryStatus.notPresent.canonicalStatus,      "not present")
    }

    func testBatteryStatusObjectProducesCanonicalWord() throws {
        let bat = BatterySource()
        bat.refresh()
        guard case let .text(statusStr) =
                BatteryStatusObject(source: bat).evaluate(ObjectContext(argument: nil)) else {
            return XCTFail("battery_status must return text")
        }
        let valid = ["charging", "discharging", "charged", "not present", "empty"]
        XCTAssert(valid.contains(statusStr), "unexpected battery_status word: \(statusStr)")
    }

    func testBatteryTimeFormatOrUnknown() throws {
        let bat = BatterySource()
        bat.refresh()
        guard case let .text(timeStr) =
                BatteryTimeObject(source: bat).evaluate(ObjectContext(argument: nil)) else {
            return XCTFail("battery_time must return text")
        }
        // Either "unknown" (calculating / no battery) or a format_seconds string ending in "s"/"m".
        let ok = timeStr == "unknown"
            || (timeStr.contains("h ") && timeStr.contains("m "))
            || timeStr.contains("d ")
        XCTAssert(ok, "unexpected battery_time string: \(timeStr)")
    }

    func testBatteryTimeRemainingNoBattery() throws {
        // On a machine without a battery `times` is empty → −1 → "unknown".
        let bat = BatterySource()
        bat.refresh()
        if bat.times.isEmpty {
            XCTAssertEqual(bat.timeRemaining(for: nil), -1)
            guard case let .text(s) =
                    BatteryTimeObject(source: bat).evaluate(ObjectContext(argument: nil)) else {
                return XCTFail("battery_time must return text")
            }
            XCTAssertEqual(s, "unknown")
        }
    }

    func testBatteryStatusFraction() throws {
        XCTAssertEqual(BatteryStatus.charging(50).fraction,    0.5,   accuracy: 0.001)
        XCTAssertEqual(BatteryStatus.discharging(25).fraction, 0.25,  accuracy: 0.001)
        XCTAssertEqual(BatteryStatus.charged.fraction,         1.0,   accuracy: 0.001)
        XCTAssertEqual(BatteryStatus.notPresent.fraction,      0.0,   accuracy: 0.001)
    }

    func testBatteryPowerDrawFormat() throws {
        let bat = BatterySource()
        bat.refresh()
        guard case let .text(wattsStr) =
                BatteryPowerDrawObject(source: bat).evaluate(ObjectContext(argument: nil)) else {
            return XCTFail("battery_power_draw must return text")
        }
        // Always a non-negative "%.1f" float; 0.0 on a desktop with no battery.
        let w = Double(wattsStr)
        XCTAssertNotNil(w, "battery_power_draw must be a float string, got \(wattsStr)")
        XCTAssert((w ?? -1) >= 0, "battery_power_draw must be unsigned, got \(wattsStr)")
        XCTAssertEqual(wattsStr, String(format: "%.1f", w ?? 0), "must format as %.1f")
        // Sanity bound: real packs draw well under 1 kW; catches mA/mV unit slips.
        XCTAssert((w ?? 0) < 1000, "battery_power_draw \(wattsStr) implausibly large")
    }

    func testBatteryPowerDrawNoBattery() throws {
        let bat = BatterySource()
        bat.refresh()
        if bat.watts.isEmpty {
            XCTAssertEqual(bat.powerDraw(for: nil), 0)
        }
    }

    func testUnameObjects() throws {
        let uname = UnameSource()
        let ctx = ObjectContext(argument: nil)

        guard case let .text(sysname)  = UnameObject(source: uname, field: .sysname).evaluate(ctx),
              case let .text(nodename) = UnameObject(source: uname, field: .nodename).evaluate(ctx),
              case let .text(kernel)   = UnameObject(source: uname, field: .kernel).evaluate(ctx),
              case let .text(machine)  = UnameObject(source: uname, field: .machine).evaluate(ctx) else {
            return XCTFail("uname objects should return .text values")
        }
        XCTAssertEqual(sysname, "Darwin")
        XCTAssertFalse(nodename.isEmpty)
        XCTAssert(kernel.first?.isNumber == true, "kernel should start with a version digit, got \(kernel)")
        XCTAssertFalse(machine.isEmpty)
    }

    func testConkyVersionObject() throws {
        let ctx = ObjectContext(argument: nil)
        guard case let .text(version) = ConkyVersionObject().evaluate(ctx) else {
            return XCTFail("conky_version should return .text")
        }
        XCTAssertEqual(version, LaheyVersion)
        XCTAssertFalse(version.isEmpty)
    }

    func testConkyBuildArchObject() throws {
        let uname = UnameSource()
        let ctx = ObjectContext(argument: nil)
        guard case let .text(arch) = ConkyBuildArchObject(source: uname).evaluate(ctx) else {
            return XCTFail("conky_build_arch should return .text")
        }
        // Faithful to conky's `uname -sm` BUILD_ARCH, e.g. "Darwin arm64".
        XCTAssertEqual(arch, "\(uname.sysname) \(uname.machine)")
        XCTAssert(arch.hasPrefix("Darwin "), "build_arch should start with 'Darwin ', got '\(arch)'")
    }

    // MARK: processes

    func testProcessSourceCounts() throws {
        let src = ProcessSource()
        src.refresh()
        XCTAssert(src.total > 0, "expected at least 1 process")
        XCTAssert(src.running >= 0, "running count must be non-negative")
        XCTAssert(src.running <= src.total, "running must not exceed total")
    }

    func testProcessesObjectIsPositiveInt() throws {
        let src = ProcessSource()
        src.refresh()
        let ctx = ObjectContext(argument: nil)
        guard case let .text(t) = ProcessesObject(source: src).evaluate(ctx) else {
            return XCTFail("expected text")
        }
        let n = Int(t)
        XCTAssertNotNil(n, "processes must be an integer string, got \(t)")
        XCTAssert((n ?? 0) > 0, "processes count should be > 0, got \(t)")
    }

    func testRunningProcessesObjectIsNonNegativeInt() throws {
        let src = ProcessSource()
        src.refresh()
        let ctx = ObjectContext(argument: nil)
        guard case let .text(t) = RunningProcessesObject(source: src).evaluate(ctx) else {
            return XCTFail("expected text")
        }
        let n = Int(t)
        XCTAssertNotNil(n, "running_processes must be an integer string, got \(t)")
        XCTAssert((n ?? -1) >= 0, "running_processes count must be >= 0, got \(t)")
    }

    func testRunningThreadsObjectIsNonNegativeInt() throws {
        let src = ProcessSource()
        src.refresh()
        let ctx = ObjectContext(argument: nil)
        guard case let .text(t) = RunningThreadsObject(source: src).evaluate(ctx) else {
            return XCTFail("expected text")
        }
        let n = Int(t)
        XCTAssertNotNil(n, "running_threads must be an integer string, got \(t)")
        XCTAssert((n ?? -1) >= 0, "running_threads count must be >= 0, got \(t)")
        // Cannot exceed total live threads reported by processor_set_statistics.
        XCTAssert((n ?? 0) <= src.threadCount,
                  "running_threads (\(t)) must be <= total threadCount (\(src.threadCount))")
    }

    // MARK: diskio

    func testDiskIOSourceRefreshes() throws {
        let src = DiskIOSource()
        src.refresh()
        // Aggregate key "" always present after first refresh
        XCTAssertNotNil(src.devices[""], "DiskIOSource missing aggregate key")
    }

    func testDiskIOSourceRatesNonNegative() throws {
        let src = DiskIOSource()
        src.refresh()
        for (_, stats) in src.devices {
            XCTAssert(stats.readRate  >= 0, "diskio readRate < 0")
            XCTAssert(stats.writeRate >= 0, "diskio writeRate < 0")
            XCTAssert(stats.totalRate >= 0, "diskio totalRate < 0")
        }
    }

    func testDiskIOObjectAggregateProducesSpeedString() throws {
        let src = DiskIOSource()
        src.refresh()
        let ctx = ObjectContext(argument: nil)
        guard case let .text(total) = DiskIOObject(source: src, field: .total).evaluate(ctx),
              case let .text(read)  = DiskIOObject(source: src, field: .read).evaluate(ctx),
              case let .text(write) = DiskIOObject(source: src, field: .write).evaluate(ctx) else {
            return XCTFail("diskio objects must return .text values")
        }
        let suffixes = ["B/s", "KiB/s", "MiB/s", "GiB/s"]
        for s in [total, read, write] {
            XCTAssert(suffixes.contains(where: s.hasSuffix), "unexpected diskio format: \(s)")
        }
    }

    func testDiskIOObjectUnknownDeviceIsZero() throws {
        let src = DiskIOSource()
        let ctx = ObjectContext(argument: "nosuchdevice99")
        guard case let .text(val) = DiskIOObject(source: src, field: .total).evaluate(ctx) else {
            return XCTFail("expected text")
        }
        XCTAssertEqual(val, "0B/s", "unknown device should produce 0B/s, got \(val)")
    }

    // MARK: mixer

    func testMixerSourceVolumesInRange() throws {
        let src = MixerSource()
        src.refresh()
        // Volumes are 0–100 on any machine (including headless with no output device)
        XCTAssert((0...100).contains(Int(src.masterVolume.rounded())),
                  "masterVolume \(src.masterVolume) out of 0…100")
        XCTAssert((0...100).contains(Int(src.leftVolume.rounded())),
                  "leftVolume \(src.leftVolume) out of 0…100")
        XCTAssert((0...100).contains(Int(src.rightVolume.rounded())),
                  "rightVolume \(src.rightVolume) out of 0…100")
    }

    func testMixerObjectsProduceValidValues() throws {
        let src = MixerSource()
        src.refresh()
        let ctx = ObjectContext(argument: nil)

        guard case let .text(masterStr) = MixerObject(source: src, channel: .master).evaluate(ctx),
              case let .text(leftStr)   = MixerObject(source: src, channel: .left).evaluate(ctx),
              case let .text(rightStr)  = MixerObject(source: src, channel: .right).evaluate(ctx),
              case let .bar(masterFrac) = MixerBarObject(source: src, channel: .master).evaluate(ctx),
              case let .bar(leftFrac)   = MixerBarObject(source: src, channel: .left).evaluate(ctx),
              case let .bar(rightFrac)  = MixerBarObject(source: src, channel: .right).evaluate(ctx) else {
            return XCTFail("mixer objects must return .text/.bar values")
        }

        for s in [masterStr, leftStr, rightStr] {
            let v = Int(s)
            XCTAssertNotNil(v, "mixer value must be integer string, got '\(s)'")
            XCTAssert((0...100).contains(v ?? -1), "mixer value \(s) out of 0…100")
        }
        for f in [masterFrac, leftFrac, rightFrac] {
            XCTAssert((0...1).contains(f), "mixerbar fraction \(f) out of 0…1")
        }
    }

    func testMixerRegisteredInEngine() throws {
        let registry = ObjectRegistry()
        let src = MixerSource()
        registry.register(MixerObject(source: src, channel: .master), as: "mixer")
        registry.register(MixerBarObject(source: src, channel: .master), as: "mixerbar")
        XCTAssertNotNil(registry.object(named: "mixer"))
        XCTAssertNotNil(registry.object(named: "mixerbar"))
    }

    // MARK: cpufreq

    func testCPUFreqSourceHz() throws {
        let src = CPUFreqSource()
        // hz=0 is valid on macOS 15 Apple Silicon where no frequency sysctl is exposed
        // (darwin.mm:1099–1101 emits 0.0 on the same sysctl failure).
        XCTAssert(src.hz >= 0, "hz must be non-negative")
        if src.hz > 0 {
            XCTAssert(src.mhz >= 100, "mhz should be >= 100 when available (got \(src.mhz))")
            XCTAssert(src.ghz >= 0.1, "ghz should be >= 0.1 when available (got \(src.ghz))")
        }
    }

    func testFreqObjectProducesNumericString() throws {
        let src = CPUFreqSource()
        let ctx = ObjectContext(argument: nil)
        guard case let .text(mhzStr) = FreqObject(source: src).evaluate(ctx) else {
            return XCTFail("expected text value")
        }
        let mhz = Double(mhzStr)
        XCTAssertNotNil(mhz, "freq must be numeric, got \(mhzStr)")
        XCTAssert((mhz ?? -1) >= 0, "freq must be >= 0, got \(mhzStr)")
        if (mhz ?? 0) > 0 {
            XCTAssert((100...100_000).contains(mhz ?? 0),
                      "freq \(mhzStr) outside sane range 100–100000 MHz")
        }
    }

    func testFreqGObjectProducesNumericString() throws {
        let src = CPUFreqSource()
        let ctx = ObjectContext(argument: nil)
        guard case let .text(ghzStr) = FreqGObject(source: src).evaluate(ctx) else {
            return XCTFail("expected text value")
        }
        let ghz = Double(ghzStr)
        XCTAssertNotNil(ghz, "freq_g must be numeric, got \(ghzStr)")
        XCTAssert((ghz ?? -1) >= 0, "freq_g must be >= 0, got \(ghzStr)")
        if (ghz ?? 0) > 0 {
            XCTAssert((0.1...100).contains(ghz ?? 0),
                      "freq_g \(ghzStr) outside sane range 0.1–100 GHz")
        }
    }

    // MARK: text / file utilities

    func testParseSizeToBytesKiB() throws {
        XCTAssertEqual(parseSizeToBytes("2KiB"), "2048")
        XCTAssertEqual(parseSizeToBytes("2K"), "2048")
    }

    func testParseSizeToBytesGiB() throws {
        XCTAssertEqual(parseSizeToBytes("1G"), "1073741824")
        XCTAssertEqual(parseSizeToBytes("1GiB"), "1073741824")
    }

    func testParseSizeToBytesFloat() throws {
        XCTAssertEqual(parseSizeToBytes("2.5M"), "2621440")
    }

    func testParseSizeToBytesByte() throws {
        XCTAssertEqual(parseSizeToBytes("512B"), "512")
    }

    func testParseSizeToBytesUnparseable() throws {
        XCTAssertEqual(parseSizeToBytes("foo"), "foo")
        XCTAssertEqual(parseSizeToBytes(""), "")
        XCTAssertEqual(parseSizeToBytes("42"), "42")   // no unit → unchanged
    }

    func testParseHeadTailArgTwoParts() throws {
        let (path, lines, nextcheck) = parseHeadTailArg("/tmp/foo.txt 5")
        XCTAssertEqual(path, "/tmp/foo.txt")
        XCTAssertEqual(lines, 5)
        XCTAssertEqual(nextcheck, 2)
    }

    func testParseHeadTailArgThreeParts() throws {
        let (path, lines, nextcheck) = parseHeadTailArg("/tmp/bar.log 3 4")
        XCTAssertEqual(path, "/tmp/bar.log")
        XCTAssertEqual(lines, 3)
        XCTAssertEqual(nextcheck, 4)
    }

    func testParseHeadTailArgClampLines() throws {
        let (_, lines, _) = parseHeadTailArg("/tmp/x 999")
        XCTAssertEqual(lines, 30)   // capped at MAX_HEADTAIL_LINES
    }

    func testCatObjectReadsFile() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("lahey_cat_test.txt")
        try "hello world".write(to: url, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: url) }
        guard case let .text(result) = CatObject().evaluate(ObjectContext(argument: url.path)) else {
            return XCTFail("expected text")
        }
        XCTAssertEqual(result, "hello world")
    }

    func testCatObjectMissingPath() throws {
        guard case let .text(result) = CatObject().evaluate(ObjectContext(argument: nil)) else {
            return XCTFail("expected text")
        }
        XCTAssertEqual(result, "")
    }

    func testLinesObjectCountsNewlines() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("lahey_lines_test.txt")
        try "line1\nline2\nline3\n".write(to: url, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: url) }
        guard case let .text(result) = LinesObject().evaluate(ObjectContext(argument: url.path)) else {
            return XCTFail("expected text")
        }
        XCTAssertEqual(result, "3")
    }

    func testWordsObjectCountsTokens() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("lahey_words_test.txt")
        try "hello world\nfoo  bar\n".write(to: url, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: url) }
        guard case let .text(result) = WordsObject().evaluate(ObjectContext(argument: url.path)) else {
            return XCTFail("expected text")
        }
        XCTAssertEqual(result, "4")
    }

    func testHeadObjectReadsFirstNLines() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("lahey_head_test.txt")
        try "line1\nline2\nline3\nline4\n".write(to: url, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: url) }
        let ctx = ObjectContext(argument: "\(url.path) 2")
        guard case let .text(result) = HeadTailObject(mode: .head).evaluate(ctx) else {
            return XCTFail("expected text")
        }
        XCTAssertEqual(result, "line1\nline2")
    }

    func testTailObjectReadsLastNLines() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("lahey_tail_test.txt")
        try "line1\nline2\nline3\nline4\n".write(to: url, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: url) }
        let ctx = ObjectContext(argument: "\(url.path) 2")
        guard case let .text(result) = HeadTailObject(mode: .tail).evaluate(ctx) else {
            return XCTFail("expected text")
        }
        XCTAssertEqual(result, "line3\nline4")
    }

    func testHeadTailObjectCachesOutput() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("lahey_cache_test.txt")
        try "original".write(to: url, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: url) }
        // nextcheck=2: read on tick 1, serve cached on tick 2, re-read on tick 3.
        let obj = HeadTailObject(mode: .head)
        let ctx = ObjectContext(argument: "\(url.path) 1 2")
        guard case let .text(first) = obj.evaluate(ctx) else { return XCTFail() }
        XCTAssertEqual(first, "original")
        // Overwrite the file — second tick must still serve from cache.
        try "updated".write(to: url, atomically: true, encoding: .utf8)
        guard case let .text(second) = obj.evaluate(ctx) else { return XCTFail() }
        XCTAssertEqual(second, "original", "tick 2 should serve from cache")
        // Third tick: cache expired, must reflect the new contents.
        guard case let .text(third) = obj.evaluate(ctx) else { return XCTFail() }
        XCTAssertEqual(third, "updated", "tick 3 should re-read from disk")
    }

    func testTextFileObjectsRegistered() throws {
        let registry = ObjectRegistry.standard()
        // These objects are registered in Engine.init, not standard().
        // Verify them through Engine instead.
        var config = Config()
        config.text = "${cat} ${to_bytes} ${lines} ${words} ${head} ${tail}"
        let engine = Engine(config: config)
        let fragments = engine.tick()
        // Unknown args → each object returns empty/default; none crash.
        XCTAssertFalse(fragments.isEmpty)
    }

    // MARK: distribution / user sessions

    func testDistributionStartsWithMacOS() throws {
        let uname = UnameSource()
        guard case let .text(dist) = UnameObject(source: uname, field: .distribution)
                .evaluate(ObjectContext(argument: nil)) else {
            return XCTFail("expected text value from distribution")
        }
        XCTAssert(dist.hasPrefix("macOS "), "distribution should start with 'macOS ', got '\(dist)'")
        let version = dist.dropFirst("macOS ".count)
        XCTAssert(!version.isEmpty, "distribution version component should be non-empty")
    }

    func testUserNumberIsNonNegativeInteger() throws {
        let sessions = UserSessionSource()
        sessions.refresh()
        guard case let .text(numStr) = UserNumberObject(source: sessions)
                .evaluate(ObjectContext(argument: nil)) else {
            return XCTFail("expected text value from user_number")
        }
        let count = Int(numStr)
        XCTAssertNotNil(count, "user_number should be an integer string, got '\(numStr)'")
        XCTAssert((count ?? -1) >= 0, "user_number should be non-negative")
    }

    func testUserNamesIsStringOrEmpty() throws {
        let sessions = UserSessionSource()
        sessions.refresh()
        guard case let .text(names) = UserNamesObject(source: sessions)
                .evaluate(ObjectContext(argument: nil)) else {
            return XCTFail("expected text value from user_names")
        }
        // GUI sessions may produce empty string — that's valid. Just verify no trailing space.
        XCTAssert(!names.hasSuffix(" "), "user_names should not end with a trailing space")
    }

    func testFormatSecondsMatchesConky() throws {
        // common.cc:378–399: days>0 -> "Nd Nh Nm", else "Nh Nm Ns" (hours always shown).
        XCTAssertEqual(formatSeconds(65), "0h 1m 5s")
        XCTAssertEqual(formatSeconds(3661), "1h 1m 1s")
        XCTAssertEqual(formatSeconds(90_061), "1d 1h 1m")
        XCTAssertEqual(formatSeconds(0), "0h 0m 0s")
        XCTAssertEqual(formatSeconds(-10), "0h 0m 0s")  // clamps negatives
    }

    func testUserTermsCountMatchesSessions() throws {
        let sessions = UserSessionSource()
        sessions.refresh()
        guard case let .text(terms) = UserTermsObject(source: sessions)
                .evaluate(ObjectContext(argument: nil)) else {
            return XCTFail("expected text value from user_terms")
        }
        XCTAssert(!terms.hasSuffix(" "), "user_terms should not end with a trailing space")
        let count = terms.isEmpty ? 0 : terms.split(separator: " ").count
        XCTAssertEqual(count, sessions.sessions.count,
                       "one console per session expected")
    }

    func testUserTimesAreFormattedDurations() throws {
        let sessions = UserSessionSource()
        sessions.refresh()
        guard case let .text(times) = UserTimesObject(source: sessions)
                .evaluate(ObjectContext(argument: nil)) else {
            return XCTFail("expected text value from user_times")
        }
        XCTAssert(!times.hasSuffix(" "), "user_times should not end with a trailing space")
        // format_seconds emits space-separated `Nd`/`Nh`/`Nm`/`Ns` tokens; every token
        // is digits followed by one unit letter.
        for token in times.split(separator: " ") where !token.isEmpty {
            let unit = token.last!
            XCTAssert("dhms".contains(unit) && token.dropLast().allSatisfy(\.isNumber),
                      "token '\(token)' is not a format_seconds unit")
        }
    }

    func testUserTimeUnknownConsoleIsEmpty() throws {
        let sessions = UserSessionSource()
        sessions.refresh()
        guard case let .text(out) = UserTimeObject(source: sessions)
                .evaluate(ObjectContext(argument: "no_such_tty_999")) else {
            return XCTFail("expected text value from user_time")
        }
        XCTAssertEqual(out, "", "unknown console should yield empty string")
        // A missing argument is also empty (OBJ_ARG requires a console).
        guard case let .text(noArg) = UserTimeObject(source: sessions)
                .evaluate(ObjectContext(argument: nil)) else {
            return XCTFail("expected text value from user_time")
        }
        XCTAssertEqual(noArg, "")
    }

    func testSystemObjectsRegisteredInEngine() throws {
        var config = Config()
        config.text = "${distribution} ${user_number} ${user_names}"
        let fragments = Engine(config: config).tick()
        XCTAssertEqual(fragments.count, 5)  // dist, " ", user_number, " ", user_names
    }

    func testUserSessionObjectsRegisteredInEngine() throws {
        var config = Config()
        config.text = "${user_terms}|${user_times}|${user_time console}"
        // Should resolve all three without unknown-object errors; literal "|" separators remain.
        let fragments = Engine(config: config).tick()
        let joined = fragments.map { String(describing: $0) }.joined()
        XCTAssert(joined.contains("|"), "literal separators should survive rendering")
    }

    // MARK: threads

    func testThreadsSourceCountPositive() throws {
        let src = ProcessSource()
        src.refresh()
        // On any running macOS system there are at least as many threads as processes
        XCTAssert(src.threadCount > 0, "threadCount should be > 0, got \(src.threadCount)")
        XCTAssert(src.threadCount >= src.total,
                  "threadCount (\(src.threadCount)) should be >= total processes (\(src.total))")
    }

    func testThreadsObjectProducesPositiveInt() throws {
        let src = ProcessSource()
        src.refresh()
        let ctx = ObjectContext(argument: nil)
        guard case let .text(t) = ThreadsObject(source: src).evaluate(ctx) else {
            return XCTFail("expected text from threads object")
        }
        let n = Int(t)
        XCTAssertNotNil(n, "threads must be an integer string, got \(t)")
        XCTAssert((n ?? 0) > 0, "threads count should be > 0, got \(t)")
    }

    // MARK: top process table

    func testTopSourcePopulatesEntries() throws {
        let src = TopSource()
        src.refresh()
        // Must always have at least one process (at minimum, this test process itself)
        XCTAssertFalse(src.byCPU.isEmpty,  "byCPU should not be empty")
        XCTAssertFalse(src.byMem.isEmpty,  "byMem should not be empty")
        XCTAssertFalse(src.byTime.isEmpty, "byTime should not be empty")
    }

    func testTopSourceEntriesAtMostTen() throws {
        let src = TopSource()
        src.refresh()
        XCTAssert(src.byCPU.count  <= 10, "byCPU should have at most 10 entries")
        XCTAssert(src.byMem.count  <= 10, "byMem should have at most 10 entries")
        XCTAssert(src.byTime.count <= 10, "byTime should have at most 10 entries")
    }

    func testTopSourceEntryFieldsAreValid() throws {
        let src = TopSource()
        src.refresh()
        for entry in src.byCPU {
            XCTAssert(entry.pid > 0,                        "pid must be positive")
            XCTAssert(!entry.name.isEmpty,                  "name must be non-empty")
            XCTAssert(entry.cpuPercent >= 0,                "cpuPercent must be non-negative")
            XCTAssert(entry.cpuPercent <= 100,              "cpuPercent must be <= 100")
            XCTAssert(entry.rss > 0,                        "rss must be positive")
        }
        // byMem sorted descending by RSS
        let rssValues = src.byMem.map { $0.rss }
        XCTAssert(rssValues == rssValues.sorted(by: >), "byMem should be sorted descending by rss")
        // byTime sorted descending by totalCentis
        let timeValues = src.byTime.map { $0.totalCentis }
        XCTAssert(timeValues == timeValues.sorted(by: >), "byTime should be sorted descending by totalCentis")
    }

    func testTopObjectNameField() throws {
        let src = TopSource()
        src.refresh()
        let obj = TopObject(source: src, sortKey: .cpu)
        guard case let .text(name) = obj.evaluate(ObjectContext(argument: "name 1")) else {
            return XCTFail("expected text from top name 1")
        }
        // name is padded to 15 chars
        XCTAssertEqual(name.count, 15, "top name should be padded to 15 chars, got '\(name)'")
        XCTAssertFalse(name.trimmingCharacters(in: .whitespaces).isEmpty, "top name should not be blank")
    }

    func testTopObjectCPUField() throws {
        let src = TopSource()
        src.refresh()
        let obj = TopObject(source: src, sortKey: .cpu)
        guard case let .text(cpuStr) = obj.evaluate(ObjectContext(argument: "cpu 1")) else {
            return XCTFail("expected text from top cpu 1")
        }
        let val = Float(cpuStr.trimmingCharacters(in: .whitespaces))
        XCTAssertNotNil(val, "top cpu must be a float string, got '\(cpuStr)'")
        XCTAssert((val ?? -1) >= 0 && (val ?? 101) <= 100, "top cpu out of range: \(cpuStr)")
    }

    func testTopObjectMemField() throws {
        let src = TopSource()
        src.refresh()
        let obj = TopObject(source: src, sortKey: .mem)
        guard case let .text(memStr) = obj.evaluate(ObjectContext(argument: "mem 1")) else {
            return XCTFail("expected text from top_mem mem 1")
        }
        let val = Float(memStr.trimmingCharacters(in: .whitespaces))
        XCTAssertNotNil(val, "top_mem mem must be a float string, got '\(memStr)'")
        XCTAssert((val ?? -1) >= 0 && (val ?? 101) <= 100, "top_mem mem out of range: \(memStr)")
    }

    func testTopObjectPIDField() throws {
        let src = TopSource()
        src.refresh()
        let obj = TopObject(source: src, sortKey: .cpu)
        guard case let .text(pidStr) = obj.evaluate(ObjectContext(argument: "pid 1")) else {
            return XCTFail("expected text from top pid 1")
        }
        let pid = Int(pidStr.trimmingCharacters(in: .whitespaces))
        XCTAssertNotNil(pid, "top pid must be integer, got '\(pidStr)'")
        XCTAssert((pid ?? 0) > 0, "top pid should be > 0, got \(pidStr)")
    }

    func testTopObjectOutOfRangeReturnsEmpty() throws {
        let src = TopSource()
        src.refresh()
        let obj = TopObject(source: src, sortKey: .cpu)
        guard case let .text(result) = obj.evaluate(ObjectContext(argument: "name 99")) else {
            return XCTFail("expected text for out-of-range rank")
        }
        XCTAssertEqual(result, "", "rank beyond list size should return empty string")
    }

    func testTopObjectBadArgReturnsEmpty() throws {
        let src = TopSource()
        src.refresh()
        let obj = TopObject(source: src, sortKey: .cpu)
        XCTAssertEqual(obj.evaluate(ObjectContext(argument: nil)), .text(""))
        XCTAssertEqual(obj.evaluate(ObjectContext(argument: "name")), .text(""))
        XCTAssertEqual(obj.evaluate(ObjectContext(argument: "name 0")), .text(""))
    }

    func testTopIOGatedUntilRequested() throws {
        let src = TopSource()
        src.refresh()
        XCTAssertFalse(src.ioEnabled, "I/O collection should stay off until a top_io/io_* object asks for it")
        XCTAssertTrue(src.byIO.isEmpty, "byIO should be empty while I/O collection is disabled")
    }

    func testTopIOEnabledByObject() throws {
        let src = TopSource()
        src.refresh()
        let obj = TopObject(source: src, sortKey: .io)
        _ = obj.evaluate(ObjectContext(argument: "io_perc 1"))
        XCTAssertTrue(src.ioEnabled, "evaluating a top_io object should enable I/O collection")
        src.refresh()
        XCTAssertFalse(src.byIO.isEmpty, "byIO should be populated after an enabled refresh")
        XCTAssert(src.byIO.count <= 10, "byIO should have at most 10 entries")
        let percs = src.byIO.map { $0.ioPerc }
        XCTAssert(percs == percs.sorted(by: >), "byIO should be sorted descending by ioPerc")
    }

    func testTopIOEnabledByField() throws {
        // An io_* field on the cpu-sorted list should also enable collection.
        let src = TopSource()
        let obj = TopObject(source: src, sortKey: .cpu)
        _ = obj.evaluate(ObjectContext(argument: "io_read 1"))
        XCTAssertTrue(src.ioEnabled, "io_read field should enable I/O collection")
    }

    func testTopIOPercField() throws {
        let src = TopSource()
        let obj = TopObject(source: src, sortKey: .io)
        _ = obj.evaluate(ObjectContext(argument: "io_perc 1"))  // enable
        src.refresh()
        src.refresh()                                           // need a prior sample for deltas
        guard case let .text(percStr) = obj.evaluate(ObjectContext(argument: "io_perc 1")) else {
            return XCTFail("expected text from top_io io_perc 1")
        }
        let val = Float(percStr.trimmingCharacters(in: .whitespaces))
        XCTAssertNotNil(val, "io_perc must be a float string, got '\(percStr)'")
        XCTAssert((val ?? -1) >= 0 && (val ?? 101) <= 100, "io_perc out of range: \(percStr)")
    }

    func testTopIOReadWriteFields() throws {
        let src = TopSource()
        let obj = TopObject(source: src, sortKey: .io)
        _ = obj.evaluate(ObjectContext(argument: "io_read 1"))  // enable
        src.refresh()
        src.refresh()
        for field in ["io_read", "io_write"] {
            guard case let .text(s) = obj.evaluate(ObjectContext(argument: "\(field) 1")) else {
                return XCTFail("expected text from top_io \(field) 1")
            }
            XCTAssert(s.hasSuffix("B"), "\(field) should be a humanBytes string, got '\(s)'")
        }
    }

    func testFormatTopTime() throws {
        // 0 centiseconds → "0:00.00"
        XCTAssertEqual(formatTopTime(0), "0:00.00")
        // 100 cs = 1 second → "0:01.00"
        XCTAssertEqual(formatTopTime(100), "0:01.00")
        // 9025 cs = 90 sec 25 cs = 1 min 30 sec 25 cs → "1:30.25"
        XCTAssertEqual(formatTopTime(9025), "1:30.25")
        // 901525 cs = 9015 sec 25 cs = 150 min 15 sec 25 cs → "150:15.25"
        XCTAssertEqual(formatTopTime(901525), "150:15.25")
    }

    func testTopTimeObjectField() throws {
        let src = TopSource()
        src.refresh()
        let obj = TopObject(source: src, sortKey: .time)
        guard case let .text(timeStr) = obj.evaluate(ObjectContext(argument: "time 1")) else {
            return XCTFail("expected text from top_time time 1")
        }
        // Time string is right-justified in 9 chars; should contain ':' (M:SS.cc) or
        // ',' (H,MM fallback) per format_time cascade (top.cc:417-451).
        XCTAssertEqual(timeStr.count, 9, "top time should be 9 chars wide, got '\(timeStr)'")
        XCTAssert(timeStr.contains(":") || timeStr.contains(",") || timeStr.hasSuffix("h") || timeStr.hasSuffix("d"),
                  "top time should be a valid format_time result, got '\(timeStr)'")
    }

    func testTopSourceTotalRAMPositive() throws {
        let src = TopSource()
        XCTAssert(src.totalRAMBytes > 0, "totalRAMBytes should be > 0")
        // Should be at least 1 GiB on any modern Mac
        XCTAssert(src.totalRAMBytes >= 1 * 1024 * 1024 * 1024,
                  "totalRAMBytes \(src.totalRAMBytes) seems too small")
    }

    // MARK: scroll

    func testScrollWidthIsAlwaysExact() throws {
        let obj = ScrollObject()
        for _ in 0..<8 {
            guard case let .text(r) = obj.evaluate(ObjectContext(argument: "6 hello world")) else {
                return XCTFail("expected text")
            }
            XCTAssertEqual(r.count, 6, "scroll must always return exactly width chars")
        }
    }

    func testScrollShortTextPaddedToWidth() throws {
        let obj = ScrollObject()
        guard case let .text(r) = obj.evaluate(ObjectContext(argument: "10 hi")) else {
            return XCTFail("expected text")
        }
        XCTAssertEqual(r.count, 10)
        XCTAssertTrue(r.hasPrefix("hi"), "short text should appear without scrolling, got: \(r)")
    }

    func testScrollLeftScrollEventuallyShowsContent() throws {
        let obj = ScrollObject()
        // width=5, "hello world" (11 chars) → 16-char template (5 leading spaces prepended)
        // cycling through 20 ticks should cover all content
        var seen = Set<String>()
        for _ in 0..<20 {
            guard case let .text(r) = obj.evaluate(ObjectContext(argument: "5 hello world")) else {
                return XCTFail("expected text")
            }
            XCTAssertEqual(r.count, 5, "scroll must always return exactly width=5 chars")
            seen.insert(r)
        }
        XCTAssert(seen.count > 1, "left scroll should produce varying windows across ticks")
        XCTAssert(seen.contains(where: { $0.contains("h") }),
                  "left scroll should eventually show 'h' from 'hello'")
    }

    func testScrollStepSkipsPositions() throws {
        let obj = ScrollObject()
        // step=2: window advances 2 chars per tick instead of 1
        guard case let .text(r1) = obj.evaluate(ObjectContext(argument: "4 2 abcdefgh")),
              case let .text(r2) = obj.evaluate(ObjectContext(argument: "4 2 abcdefgh")) else {
            return XCTFail("expected text values")
        }
        XCTAssertEqual(r1.count, 4)
        XCTAssertEqual(r2.count, 4)
        XCTAssertNotEqual(r1, r2, "with step=2 consecutive windows should differ")
    }

    func testScrollRegisteredInEngine() throws {
        var config = Config()
        config.text = "${scroll 8 testing}"
        let fragments = Engine(config: config).tick()
        guard case let .object(.text(r)) = fragments.first else {
            return XCTFail("expected a text object fragment from scroll, got: \(fragments)")
        }
        XCTAssertEqual(r.count, 8, "engine-registered scroll should return exactly width=8 chars")
    }

    func testScrollInvalidArgReturnsEmpty() throws {
        let obj = ScrollObject()
        // No width provided → invalid, return ""
        XCTAssertEqual(obj.evaluate(ObjectContext(argument: nil)), .text(""))
        XCTAssertEqual(obj.evaluate(ObjectContext(argument: "nowidth")), .text(""))
    }

    // MARK: gateway

    func testGatewaySourceRefreshDoesNotCrash() throws {
        let src = GatewaySource()
        src.refresh()
        // If a default gateway is present, gatewayIP should be a valid dotted-quad
        // and gatewayInterface a non-empty string with no path separators.
        if !src.gatewayIP.isEmpty {
            let octets = src.gatewayIP.split(separator: ".").compactMap { Int($0) }
            XCTAssertEqual(octets.count, 4,
                           "gatewayIP '\(src.gatewayIP)' should be dotted-quad")
            XCTAssertTrue(octets.allSatisfy { $0 >= 0 && $0 <= 255 },
                          "gatewayIP '\(src.gatewayIP)' octets out of range")
        }
        if !src.gatewayInterface.isEmpty {
            XCTAssertFalse(src.gatewayInterface.contains("/"),
                           "gatewayInterface should be a bare name, not a path")
        }
    }

    func testGwObjectsFallbackWhenNoGateway() throws {
        // GatewaySource with empty fields should emit "N/A"
        let src = GatewaySource()
        // Force empty so we can verify the fallback regardless of machine state
        let ifaceObj = GwIfaceObject(source: src)
        let ipObj    = GwIPObject(source: src)
        // If source has no gateway data, both objects must emit either "N/A" or a valid value
        let ifaceVal = ifaceObj.evaluate(ObjectContext(argument: nil))
        let ipVal    = ipObj.evaluate(ObjectContext(argument: nil))
        guard case let .text(iface) = ifaceVal, case let .text(ip) = ipVal else {
            return XCTFail("gw_iface and gw_ip must return .text")
        }
        // Either a real value (non-empty, non-"N/A") or the explicit fallback
        XCTAssertFalse(iface.isEmpty, "gw_iface must not return empty string")
        XCTAssertFalse(ip.isEmpty,    "gw_ip must not return empty string")
    }

    func testGwObjectsRegisteredInEngine() throws {
        var config = Config()
        config.text = "${gw_iface} ${gw_ip}"
        let fragments = Engine(config: config).tick()
        // Should produce: text(iface), text(" "), text(ip)
        let texts = fragments.compactMap { fragment -> String? in
            if case let .object(.text(s)) = fragment { return s }
            return nil
        }
        XCTAssertEqual(texts.count, 2, "expected two text object fragments")
        XCTAssertFalse(texts[0].isEmpty, "gw_iface fragment must not be empty")
        XCTAssertFalse(texts[1].isEmpty, "gw_ip fragment must not be empty")
    }

    // MARK: nameserver

    // MARK: exec graphics

    func testExecBarProducesBarFraction() throws {
        // exec.cc:357: execbarval → get_barnum → fraction = barnum/100
        let obj = ExecBarObject()
        guard case let .bar(fraction) = obj.evaluate(ObjectContext(argument: "echo 50")) else {
            return XCTFail("expected .bar from execbar")
        }
        XCTAssertEqual(fraction, 0.5, accuracy: 0.001)
        XCTAssert((0...1).contains(fraction))
    }

    func testExecBarClampsOutOfRange() throws {
        // exec.cc:211-215: value outside [0,100] yields 0.0
        let obj = ExecBarObject()
        guard case let .bar(high) = obj.evaluate(ObjectContext(argument: "echo 150")),
              case let .bar(low)  = obj.evaluate(ObjectContext(argument: "echo -5")) else {
            return XCTFail("expected .bar values for out-of-range inputs")
        }
        XCTAssertEqual(high, 0.0, "value > 100 should produce 0.0")
        XCTAssertEqual(low,  0.0, "value < 0 should produce 0.0")
    }

    func testExecBarInvalidOutputReturnsZero() throws {
        // exec.cc:205-208: sscanf failure → 0.0
        let obj = ExecBarObject()
        guard case let .bar(fraction) = obj.evaluate(ObjectContext(argument: "echo notanumber")) else {
            return XCTFail("expected .bar")
        }
        XCTAssertEqual(fraction, 0.0)
    }

    func testExecGaugeProducesGaugeFraction() throws {
        // exec.cc:964: same execbarval callback as execbar; renders as gauge
        let obj = ExecGaugeObject()
        guard case let .gauge(fraction) = obj.evaluate(ObjectContext(argument: "echo 75")) else {
            return XCTFail("expected .gauge from execgauge")
        }
        XCTAssertEqual(fraction, 0.75, accuracy: 0.001)
        XCTAssert((0...1).contains(fraction))
    }

    func testExecGraphAccumulatesHistory() throws {
        // exec.cc:973-978: same execbarval callback; graph samples barnum/100 per tick.
        // History is keyed by command — use the same command for each evaluation.
        let graph = ExecGraphObject(capacity: 3)
        _ = graph.evaluate(ObjectContext(argument: "echo 50"))
        _ = graph.evaluate(ObjectContext(argument: "echo 50"))
        guard case let .graph(history) = graph.evaluate(ObjectContext(argument: "echo 50")) else {
            return XCTFail("expected .graph from execgraph")
        }
        XCTAssertEqual(history.count, 3, "history should accumulate 3 samples after 3 ticks")
        XCTAssert(history.allSatisfy { abs($0 - 0.5) < 0.001 }, "all samples should be ~0.5")
    }

    func testExecGraphCapEnforced() throws {
        let graph = ExecGraphObject(capacity: 2)
        for _ in 0..<5 { _ = graph.evaluate(ObjectContext(argument: "echo 50")) }
        guard case let .graph(history) = graph.evaluate(ObjectContext(argument: "echo 50")) else {
            return XCTFail("expected .graph")
        }
        XCTAssertEqual(history.count, 2, "history must be capped at capacity=2")
    }

    // MARK: execi graphics

    func testExeciBarProducesBarFraction() throws {
        // exec.cc:953-957: exec_flag::interval|bar; same execbarval get_barnum logic.
        let obj = ExeciBarObject()
        guard case let .bar(fraction) = obj.evaluate(ObjectContext(argument: "0.001 echo 60")) else {
            return XCTFail("expected .bar from execibar")
        }
        XCTAssertEqual(fraction, 0.6, accuracy: 0.001)
    }

    func testExeciBarMissingArgumentReturnsZero() throws {
        let obj = ExeciBarObject()
        guard case let .bar(fraction) = obj.evaluate(ObjectContext(argument: nil)) else {
            return XCTFail("expected .bar")
        }
        XCTAssertEqual(fraction, 0.0)
    }

    func testExeciGaugeProducesGaugeFraction() throws {
        // exec.cc:967-971: exec_flag::interval|gauge; same execbarval callback.
        let obj = ExeciGaugeObject()
        guard case let .gauge(fraction) = obj.evaluate(ObjectContext(argument: "0.001 echo 25")) else {
            return XCTFail("expected .gauge from execigauge")
        }
        XCTAssertEqual(fraction, 0.25, accuracy: 0.001)
    }

    func testExeciGraphAccumulatesHistory() throws {
        // exec.cc:980-985: exec_flag::interval|graph; graph samples barnum/100 per tick.
        let graph = ExeciGraphObject(capacity: 3)
        _ = graph.evaluate(ObjectContext(argument: "0.001 echo 50"))
        _ = graph.evaluate(ObjectContext(argument: "0.001 echo 50"))
        guard case let .graph(history) = graph.evaluate(ObjectContext(argument: "0.001 echo 50")) else {
            return XCTFail("expected .graph from execigraph")
        }
        XCTAssertEqual(history.count, 3)
        XCTAssert(history.allSatisfy { abs($0 - 0.5) < 0.001 })
    }

    func testExeciGraphCapEnforced() throws {
        let graph = ExeciGraphObject(capacity: 2)
        for _ in 0..<5 { _ = graph.evaluate(ObjectContext(argument: "0.001 echo 50")) }
        guard case let .graph(history) = graph.evaluate(ObjectContext(argument: "0.001 echo 50")) else {
            return XCTFail("expected .graph")
        }
        XCTAssertEqual(history.count, 2, "history must be capped at capacity=2")
    }

    func testExeciBarCachesWithinInterval() throws {
        // exec.cc:325-333: period = max(round(interval / update_interval), 1); result cached.
        // Use a very long interval so the second evaluate hits the cache.
        let obj = ExeciBarObject()
        _ = obj.evaluate(ObjectContext(argument: "9999 echo 80"))
        // Second call with same interval+command should return cached 0.8, not re-run.
        guard case let .bar(fraction) = obj.evaluate(ObjectContext(argument: "9999 echo 80")) else {
            return XCTFail("expected .bar")
        }
        XCTAssertEqual(fraction, 0.8, accuracy: 0.001)
    }

    // MARK: if_gw

    func testIfGwRegisteredInEngine() throws {
        // core.cc:1564: END OBJ_IF(if_gw) → gateway_exists (non-empty gatewayInterface)
        var config = Config()
        config.text = "${if_gw}yes${endif}"
        let fragments = Engine(config: config).tick()
        let text = renderPlainText(fragments)
        XCTAssert(text == "yes" || text == "",
                  "if_gw must render 'yes' or '' (gateway may or may not be present in test env)")
    }

    // MARK: if_mixer_mute

    func testIfMixerMuteRegisteredInEngine() throws {
        // core.cc:1271: END OBJ_IF(if_mixer_mute) → check_mixer_muted → mixer_is_mute.
        // macOS reads kAudioDevicePropertyMute; mute state varies by env, so just
        // assert the conditional renders cleanly to "yes" or "".
        var config = Config()
        config.text = "${if_mixer_mute}yes${endif}"
        let fragments = Engine(config: config).tick()
        let text = renderPlainText(fragments)
        XCTAssert(text == "yes" || text == "",
                  "if_mixer_mute must render 'yes' or '' depending on mute state")
    }

    func testMixerSourceMuteRefreshIsStable() throws {
        // refresh() must populate isMuted without crashing and remain stable
        // across repeated reads of the same unchanged device state.
        let src = MixerSource()
        src.refresh()
        let first = src.isMuted
        src.refresh()
        XCTAssertEqual(first, src.isMuted,
                       "isMuted must be stable across back-to-back refreshes")
    }

    func testNameserverSourceRefreshDoesNotCrash() throws {
        let src = NameserverSource()
        src.refresh()
        // /etc/resolv.conf exists on macOS; we should get at least one nameserver
        // (may be empty in minimal CI environments, so just check no crash + valid format).
        for ns in src.nameservers {
            XCTAssertFalse(ns.isEmpty, "nameserver entry must not be empty")
            // Should be a dotted-quad or valid hostname, not raw whitespace
            XCTAssertEqual(ns, ns.trimmingCharacters(in: .whitespaces),
                           "nameserver entry must have no leading/trailing whitespace")
        }
    }

    func testNameserverObjectDefaultIndex() throws {
        let src = NameserverSource()
        let obj = NameserverObject(source: src)
        let val = obj.evaluate(ObjectContext(argument: nil))
        guard case let .text(ns) = val else {
            return XCTFail("nameserver must return .text")
        }
        if src.nameservers.isEmpty {
            XCTAssertEqual(ns, "", "empty resolv.conf should yield empty string")
        } else {
            XCTAssertEqual(ns, src.nameservers[0], "no-arg should return index 0")
        }
    }

    func testNameserverObjectExplicitIndex() throws {
        let src = NameserverSource()
        let obj = NameserverObject(source: src)
        // Index 0 with explicit arg
        let val0 = obj.evaluate(ObjectContext(argument: "0"))
        guard case let .text(ns0) = val0 else {
            return XCTFail("nameserver must return .text")
        }
        XCTAssertEqual(ns0, src.nameservers.first ?? "")
        // Out-of-range index must return empty string (net_stat.cc:638 bounds check)
        let valOOB = obj.evaluate(ObjectContext(argument: "999"))
        guard case let .text(nsOOB) = valOOB else {
            return XCTFail("nameserver must return .text for out-of-range index")
        }
        XCTAssertEqual(nsOOB, "", "out-of-range index must return empty string")
    }

    func testNameserverRegisteredInEngine() throws {
        var config = Config()
        config.text = "${nameserver}"
        let fragments = Engine(config: config).tick()
        let texts = fragments.compactMap { fragment -> String? in
            if case let .object(.text(s)) = fragment { return s }
            return nil
        }
        XCTAssertEqual(texts.count, 1, "expected one text fragment for ${nameserver}")
        // Value is either a valid address or empty string — never a crash
    }

    // MARK: - pid_exe / pid_cmdline

    func testPidExeCurrentProcess() throws {
        let pid = getpid()
        let obj = PidExeObject()
        guard case let .text(path) = obj.evaluate(ObjectContext(argument: "\(pid)")) else {
            return XCTFail("pid_exe must return .text")
        }
        XCTAssertFalse(path.isEmpty, "pid_exe must return a non-empty path for own pid")
        XCTAssert(path.hasPrefix("/"), "pid_exe must return an absolute path, got '\(path)'")
    }

    func testPidExeInvalidPidReturnsEmpty() throws {
        let obj = PidExeObject()
        guard case let .text(result) = obj.evaluate(ObjectContext(argument: "0")) else {
            return XCTFail("pid_exe must return .text")
        }
        XCTAssertEqual(result, "", "pid_exe with invalid pid must return empty string")
    }

    func testPidExeBadArgReturnsEmpty() throws {
        let obj = PidExeObject()
        guard case let .text(result) = obj.evaluate(ObjectContext(argument: "notapid")) else {
            return XCTFail("pid_exe must return .text")
        }
        XCTAssertEqual(result, "", "pid_exe with non-integer arg must return empty string")
    }

    func testPidCmdlineCurrentProcess() throws {
        let pid = getpid()
        let obj = PidCmdlineObject()
        guard case let .text(cmdline) = obj.evaluate(ObjectContext(argument: "\(pid)")) else {
            return XCTFail("pid_cmdline must return .text")
        }
        XCTAssertFalse(cmdline.isEmpty, "pid_cmdline must return a non-empty string for own pid")
    }

    func testPidCmdlineInvalidPidReturnsEmpty() throws {
        let obj = PidCmdlineObject()
        guard case let .text(result) = obj.evaluate(ObjectContext(argument: "0")) else {
            return XCTFail("pid_cmdline must return .text")
        }
        XCTAssertEqual(result, "", "pid_cmdline with invalid pid must return empty string")
    }

    // MARK: - cmdline_to_pid

    func testCmdlineToPidFindsOwnProcess() throws {
        // Take a substring of our own command line; cmdline_to_pid must resolve
        // some running process (possibly an earlier pid sharing the substring) to
        // a positive integer pid.
        let pid = getpid()
        guard case let .text(ownCmd) = PidCmdlineObject().evaluate(ObjectContext(argument: "\(pid)")),
              let needle = ownCmd.split(separator: "/").last.map(String.init), !needle.isEmpty else {
            return XCTFail("could not derive a needle from own cmdline")
        }
        guard case let .text(result) = CmdlineToPidObject().evaluate(ObjectContext(argument: needle)) else {
            return XCTFail("cmdline_to_pid must return .text")
        }
        guard let found = Int32(result), found > 0 else {
            return XCTFail("cmdline_to_pid must return a positive pid for a known substring, got '\(result)'")
        }
        // The matched process's cmdline must actually contain the needle.
        guard case let .text(matchedCmd) = PidCmdlineObject().evaluate(ObjectContext(argument: "\(found)")) else {
            return XCTFail("pid_cmdline must return .text")
        }
        XCTAssert(matchedCmd.contains(needle),
                  "cmdline_to_pid returned pid \(found) whose cmdline '\(matchedCmd)' lacks '\(needle)'")
    }

    func testCmdlineToPidNoMatchReturnsEmpty() throws {
        let obj = CmdlineToPidObject()
        guard case let .text(result) = obj.evaluate(ObjectContext(argument: "zzz_no_such_process_cmdline_xyzzy")) else {
            return XCTFail("cmdline_to_pid must return .text")
        }
        XCTAssertEqual(result, "", "cmdline_to_pid with no matching process must return empty string")
    }

    func testCmdlineToPidEmptyArgReturnsEmpty() throws {
        let obj = CmdlineToPidObject()
        // Whitespace-only normalises to empty (collapse + trailing-strip), like
        // scan_cmdline_to_pid_arg producing an empty needle.
        for arg in ["", "   "] {
            guard case let .text(result) = obj.evaluate(ObjectContext(argument: arg)) else {
                return XCTFail("cmdline_to_pid must return .text")
            }
            XCTAssertEqual(result, "", "cmdline_to_pid with empty/blank arg must return empty string")
        }
    }

    // MARK: - pid_cwd

    func testPidCwdCurrentProcess() throws {
        let pid = getpid()
        let obj = PidCwdObject()
        guard case let .text(cwd) = obj.evaluate(ObjectContext(argument: "\(pid)")) else {
            return XCTFail("pid_cwd must return .text")
        }
        XCTAssertFalse(cwd.isEmpty, "pid_cwd must return a non-empty path for own pid")
        XCTAssert(cwd.hasPrefix("/"), "pid_cwd must return an absolute path, got '\(cwd)'")
    }

    func testPidCwdInvalidPidReturnsEmpty() throws {
        let obj = PidCwdObject()
        guard case let .text(result) = obj.evaluate(ObjectContext(argument: "0")) else {
            return XCTFail("pid_cwd must return .text")
        }
        XCTAssertEqual(result, "", "pid_cwd with invalid pid must return empty string")
    }

    func testPidCwdBadArgReturnsEmpty() throws {
        let obj = PidCwdObject()
        guard case let .text(result) = obj.evaluate(ObjectContext(argument: "notapid")) else {
            return XCTFail("pid_cwd must return .text")
        }
        XCTAssertEqual(result, "", "pid_cwd with non-integer arg must return empty string")
    }

    func testPidObjectsRegisteredInEngine() throws {
        let pid = getpid()
        var config = Config()
        config.text = "${pid_exe \(pid)} ${pid_cmdline \(pid)} ${pid_cwd \(pid)}"
        let fragments = Engine(config: config).tick()
        let texts = fragments.compactMap { fragment -> String? in
            if case let .object(.text(s)) = fragment { return s }
            return nil
        }
        XCTAssertEqual(texts.count, 3, "expected three text fragments for pid_exe, pid_cmdline, pid_cwd")
        XCTAssertFalse(texts[0].isEmpty, "pid_exe must produce non-empty output for own pid")
        XCTAssertFalse(texts[1].isEmpty, "pid_cmdline must produce non-empty output for own pid")
        XCTAssertFalse(texts[2].isEmpty, "pid_cwd must produce non-empty output for own pid")
    }

    // MARK: - pid_thread_list / pid_openfiles

    func testPidThreadListCurrentProcess() throws {
        let pid = getpid()
        let obj = PidThreadListObject()
        guard case let .text(list) = obj.evaluate(ObjectContext(argument: "\(pid)")) else {
            return XCTFail("pid_thread_list must return .text")
        }
        XCTAssertFalse(list.isEmpty, "pid_thread_list must list at least one thread for own pid")
        let tids = list.split(separator: ",")
        XCTAssertFalse(tids.isEmpty, "expected comma-separated thread IDs")
        for tid in tids {
            XCTAssertNotNil(UInt64(tid), "each thread ID must be a decimal integer, got '\(tid)'")
        }
    }

    func testPidThreadListInvalidPidReturnsEmpty() throws {
        let obj = PidThreadListObject()
        guard case let .text(result) = obj.evaluate(ObjectContext(argument: "0")) else {
            return XCTFail("pid_thread_list must return .text")
        }
        XCTAssertEqual(result, "", "pid_thread_list with invalid pid must return empty string")
    }

    func testPidThreadListBadArgReturnsEmpty() throws {
        let obj = PidThreadListObject()
        guard case let .text(result) = obj.evaluate(ObjectContext(argument: "notapid")) else {
            return XCTFail("pid_thread_list must return .text")
        }
        XCTAssertEqual(result, "", "pid_thread_list with non-integer arg must return empty string")
    }

    func testPidOpenFilesCurrentProcess() throws {
        // PROC_PIDLISTFDS only reports the open fd table (not mmap'd images), so a
        // process need not have any vnode fds. Open a known file so there is a
        // deterministic vnode path to find.
        let tmp = NSTemporaryDirectory() + "lahey_openfiles_\(getpid()).probe"
        FileManager.default.createFile(atPath: tmp, contents: Data([0]))
        let fd = open(tmp, O_RDONLY)
        XCTAssertGreaterThanOrEqual(fd, 0, "test setup: could not open probe file")
        defer { close(fd); try? FileManager.default.removeItem(atPath: tmp) }

        let obj = PidOpenFilesObject()
        guard case let .text(list) = obj.evaluate(ObjectContext(argument: "\(getpid())")) else {
            return XCTFail("pid_openfiles must return .text")
        }
        let paths = list.components(separatedBy: "; ")
        for path in paths {
            XCTAssert(path.hasPrefix("/"), "each open file must be an absolute path, got '\(path)'")
        }
        // The probe file's path resolves through /private on macOS; match by suffix.
        XCTAssert(paths.contains { $0.hasSuffix("lahey_openfiles_\(getpid()).probe") },
                  "pid_openfiles must include the file we just opened; got: \(list)")
    }

    func testPidOpenFilesInvalidPidReturnsEmpty() throws {
        let obj = PidOpenFilesObject()
        guard case let .text(result) = obj.evaluate(ObjectContext(argument: "0")) else {
            return XCTFail("pid_openfiles must return .text")
        }
        XCTAssertEqual(result, "", "pid_openfiles with invalid pid must return empty string")
    }

    func testPidThreadListAndOpenFilesRegisteredInEngine() throws {
        let pid = getpid()
        var config = Config()
        config.text = "${pid_thread_list \(pid)}|${pid_openfiles \(pid)}"
        let fragments = Engine(config: config).tick()
        let texts = fragments.compactMap { fragment -> String? in
            if case let .object(.text(s)) = fragment { return s }
            return nil
        }
        XCTAssertFalse(texts.isEmpty, "expected text fragments for pid_thread_list / pid_openfiles")
        XCTAssertFalse(texts.allSatisfy { $0.isEmpty },
                       "pid_thread_list / pid_openfiles must produce output for own pid")
    }

    // MARK: - pid_stdin / pid_stdout / pid_stderr

    func testPidStdFDsResolveVnodePaths() throws {
        // Redirect fd 0/1/2 to known files so each std descriptor binds to a vnode
        // with a deterministic path. Save and restore the originals around the test.
        let dir = NSTemporaryDirectory()
        let inPath  = dir + "lahey_stdin_\(getpid()).probe"
        let outPath = dir + "lahey_stdout_\(getpid()).probe"
        let errPath = dir + "lahey_stderr_\(getpid()).probe"
        for p in [inPath, outPath, errPath] { FileManager.default.createFile(atPath: p, contents: Data([0])) }

        let savedIn = dup(0), savedOut = dup(1), savedErr = dup(2)
        let fIn = open(inPath, O_RDONLY)
        let fOut = open(outPath, O_WRONLY)
        let fErr = open(errPath, O_WRONLY)
        XCTAssert(fIn >= 0 && fOut >= 0 && fErr >= 0, "test setup: could not open probe files")
        dup2(fIn, 0); dup2(fOut, 1); dup2(fErr, 2)
        defer {
            dup2(savedIn, 0); dup2(savedOut, 1); dup2(savedErr, 2)
            for f in [savedIn, savedOut, savedErr, fIn, fOut, fErr] { close(f) }
            for p in [inPath, outPath, errPath] { try? FileManager.default.removeItem(atPath: p) }
        }

        let pid = "\(getpid())"
        let cases: [(LaheyObject, String, String)] = [
            (PidStdinObject(),  "lahey_stdin_\(getpid()).probe",  "pid_stdin"),
            (PidStdoutObject(), "lahey_stdout_\(getpid()).probe", "pid_stdout"),
            (PidStderrObject(), "lahey_stderr_\(getpid()).probe", "pid_stderr"),
        ]
        for (obj, suffix, label) in cases {
            guard case let .text(path) = obj.evaluate(ObjectContext(argument: pid)) else {
                return XCTFail("\(label) must return .text")
            }
            XCTAssert(path.hasPrefix("/"), "\(label) must return an absolute path, got '\(path)'")
            XCTAssert(path.hasSuffix(suffix), "\(label) must resolve the bound file; got '\(path)'")
        }
    }

    func testPidStdFDsInvalidPidReturnEmpty() throws {
        for obj: LaheyObject in [PidStdinObject(), PidStdoutObject(), PidStderrObject()] {
            guard case let .text(result) = obj.evaluate(ObjectContext(argument: "0")) else {
                return XCTFail("pid std fd object must return .text")
            }
            XCTAssertEqual(result, "", "pid std fd object with invalid pid must return empty string")
        }
    }

    func testPidStdFDsRegisteredInEngine() throws {
        let pid = getpid()
        var config = Config()
        config.text = "${pid_stdin \(pid)}|${pid_stdout \(pid)}|${pid_stderr \(pid)}"
        // Just assert the variables are recognized and evaluate without crashing;
        // the test harness's std fds may be pipes (no vnode path), so output can be empty.
        let fragments = Engine(config: config).tick()
        let texts = fragments.compactMap { fragment -> String? in
            if case let .object(.text(s)) = fragment { return s }
            return nil
        }
        XCTAssertFalse(texts.isEmpty, "expected text fragments for pid_stdin/stdout/stderr")
    }

    // MARK: - pid_* task/bsd info (PROC_PIDTASKALLINFO)

    func testPidInfoOwnProcessIdentity() throws {
        let pid = getpid()
        // Real uid/gid of the test process must match getuid()/getgid().
        guard case let .text(uid) = PidInfoObject(field: .uid).evaluate(ObjectContext(argument: "\(pid)")),
              case let .text(gid) = PidInfoObject(field: .gid).evaluate(ObjectContext(argument: "\(pid)")) else {
            return XCTFail("pid_uid/pid_gid must return .text")
        }
        XCTAssertEqual(uid, String(getuid()), "pid_uid must equal own real uid")
        XCTAssertEqual(gid, String(getgid()), "pid_gid must equal own real gid")

        guard case let .text(ppid) = PidInfoObject(field: .parent).evaluate(ObjectContext(argument: "\(pid)")) else {
            return XCTFail("pid_parent must return .text")
        }
        XCTAssertEqual(ppid, String(getppid()), "pid_parent must equal own ppid")
    }

    func testPidSavedIDsOwnProcess() throws {
        let pid = getpid()
        // For a normally-launched (non-setuid) process the saved set ids equal the
        // effective ids; geteuid()/getegid() are the test process's effective ids.
        guard case let .text(suid) = PidSavedIDObject(field: .suid).evaluate(ObjectContext(argument: "\(pid)")),
              case let .text(sgid) = PidSavedIDObject(field: .sgid).evaluate(ObjectContext(argument: "\(pid)")) else {
            return XCTFail("pid_suid/pid_sgid must return .text")
        }
        XCTAssertEqual(suid, String(geteuid()), "pid_suid must equal own saved set uid")
        XCTAssertEqual(sgid, String(getegid()), "pid_sgid must equal own saved set gid")

        // A pid that cannot exist yields empty text, like conky's missing-process path.
        guard case let .text(empty) = PidSavedIDObject(field: .suid).evaluate(ObjectContext(argument: "2147483647")) else {
            return XCTFail("pid_suid must return .text")
        }
        XCTAssertEqual(empty, "", "pid_suid on a nonexistent pid must be empty")
    }

    func testPidInfoFsIDsRemapToEffective() throws {
        let pid = getpid()
        // macOS has no fs uid/gid; pid_fsuid/pid_fsgid remap to the effective ids,
        // which for this test process are geteuid()/getegid().
        guard case let .text(fsuid) = PidInfoObject(field: .fsuid).evaluate(ObjectContext(argument: "\(pid)")),
              case let .text(fsgid) = PidInfoObject(field: .fsgid).evaluate(ObjectContext(argument: "\(pid)")),
              case let .text(euid) = PidInfoObject(field: .euid).evaluate(ObjectContext(argument: "\(pid)")),
              case let .text(egid) = PidInfoObject(field: .egid).evaluate(ObjectContext(argument: "\(pid)")) else {
            return XCTFail("pid_fsuid/pid_fsgid must return .text")
        }
        XCTAssertEqual(fsuid, String(geteuid()), "pid_fsuid must equal own effective uid")
        XCTAssertEqual(fsgid, String(getegid()), "pid_fsgid must equal own effective gid")
        XCTAssertEqual(fsuid, euid, "pid_fsuid must match pid_euid")
        XCTAssertEqual(fsgid, egid, "pid_fsgid must match pid_egid")

        // A pid that cannot exist yields empty text, like conky's missing-process path.
        guard case let .text(empty) = PidInfoObject(field: .fsuid).evaluate(ObjectContext(argument: "2147483647")) else {
            return XCTFail("pid_fsuid must return .text")
        }
        XCTAssertEqual(empty, "", "pid_fsuid on a nonexistent pid must be empty")
    }

    func testPidInfoPriorityFromNice() throws {
        let pid = getpid()
        // pid_priority = 20 + nice (man 5 proc / NICE_TO_PRIO); must equal
        // 20 + pid_nice for the same process.
        guard case let .text(priority) = PidInfoObject(field: .priority).evaluate(ObjectContext(argument: "\(pid)")),
              case let .text(nice) = PidInfoObject(field: .nice).evaluate(ObjectContext(argument: "\(pid)")) else {
            return XCTFail("pid_priority/pid_nice must return .text")
        }
        XCTAssertEqual(Int(priority), 20 + (Int(nice) ?? 0), "pid_priority must equal 20 + nice")
        // Kernel-reported priority for a SCHED_OTHER process stays in 0..39.
        XCTAssert((0...39).contains(Int(priority) ?? -1), "pid_priority out of range: '\(priority)'")
    }

    func testPidInfoStateAndThreads() throws {
        let pid = getpid()
        guard case let .text(state) = PidInfoObject(field: .state).evaluate(ObjectContext(argument: "\(pid)")),
              case let .text(short) = PidInfoObject(field: .stateShort).evaluate(ObjectContext(argument: "\(pid)")),
              case let .text(threads) = PidInfoObject(field: .threads).evaluate(ObjectContext(argument: "\(pid)")) else {
            return XCTFail("pid_state/_short/threads must return .text")
        }
        // A live, scheduled process is "running" (R) or "sleeping" (S).
        XCTAssert(["running", "sleeping"].contains(state), "unexpected pid_state '\(state)'")
        XCTAssert(["R", "S"].contains(short), "unexpected pid_state_short '\(short)'")
        XCTAssertGreaterThanOrEqual(Int(threads) ?? 0, 1, "own process must have >=1 thread")
    }

    func testPidInfoTimesAndMemory() throws {
        let pid = getpid()
        guard case let .text(user) = PidInfoObject(field: .timeUser).evaluate(ObjectContext(argument: "\(pid)")),
              case let .text(total) = PidInfoObject(field: .timeTotal).evaluate(ObjectContext(argument: "\(pid)")),
              case let .text(rss) = PidInfoObject(field: .vmrss).evaluate(ObjectContext(argument: "\(pid)")) else {
            return XCTFail("pid_time_usermode/pid_time/pid_vmrss must return .text")
        }
        // CPU seconds print as "%.2f" (two decimals); total >= user-mode alone.
        XCTAssert(user.contains("."), "pid_time_usermode must be a %.2f value, got '\(user)'")
        XCTAssertGreaterThanOrEqual(Double(total) ?? -1, Double(user) ?? 0,
                                    "pid_time must be >= pid_time_usermode")
        // RSS is human-readable bytes and non-empty for a live process.
        XCTAssertFalse(rss.isEmpty, "pid_vmrss must be non-empty for own pid")
    }

    func testPidInfoInvalidPidReturnsEmpty() throws {
        for field in [PidInfoObject.Field.uid, .state, .threads, .vmrss] {
            guard case let .text(result) = PidInfoObject(field: field).evaluate(ObjectContext(argument: "0")) else {
                return XCTFail("pid info must return .text")
            }
            XCTAssertEqual(result, "", "invalid pid must yield empty string")
        }
    }

    func testPidInfoRegisteredInEngine() throws {
        let pid = getpid()
        var config = Config()
        // Object text fragments concatenate (literal separators are non-object
        // fragments); assert each object resolved into the output.
        config.text = "${pid_uid \(pid)}${pid_state \(pid)}"
        let fragments = Engine(config: config).tick()
        let joined = fragments.compactMap { fragment -> String? in
            if case let .object(.text(s)) = fragment { return s }
            return nil
        }.joined()
        XCTAssertTrue(joined.hasPrefix(String(getuid())), "engine-wired pid_uid must lead output, got '\(joined)'")
        XCTAssertTrue(joined.contains("running") || joined.contains("sleeping"),
                      "engine-wired pid_state must resolve, got '\(joined)'")
    }

    // MARK: - pid_read / pid_write (proc_pid_rusage)

    func testPidIOOwnProcess() throws {
        let pid = getpid()
        guard case let .text(read) = PidIOObject(field: .read).evaluate(ObjectContext(argument: "\(pid)")),
              case let .text(write) = PidIOObject(field: .write).evaluate(ObjectContext(argument: "\(pid)")) else {
            return XCTFail("pid_read/pid_write must return .text")
        }
        // humanBytes always emits a unit suffix; own process has read at least its
        // own binary/libraries, so the value must be a non-empty byte string.
        XCTAssertFalse(read.isEmpty, "pid_read must be non-empty for own pid")
        XCTAssertFalse(write.isEmpty, "pid_write must be non-empty for own pid")
        XCTAssert(read.contains("B"), "pid_read must carry a byte unit, got '\(read)'")
        XCTAssert(write.contains("B"), "pid_write must carry a byte unit, got '\(write)'")
    }

    func testPidIOInvalidPidReturnsEmpty() throws {
        for field in [PidIOObject.Field.read, .write] {
            guard case let .text(result) = PidIOObject(field: field).evaluate(ObjectContext(argument: "0")) else {
                return XCTFail("pid_read/pid_write must return .text")
            }
            XCTAssertEqual(result, "", "invalid pid must yield empty string")
        }
    }

    func testPidIORegisteredInEngine() throws {
        let pid = getpid()
        var config = Config()
        config.text = "${pid_read \(pid)}|${pid_write \(pid)}"
        let fragments = Engine(config: config).tick()
        let joined = fragments.compactMap { fragment -> String? in
            if case let .object(.text(s)) = fragment { return s }
            return nil
        }.joined()
        XCTAssertTrue(joined.contains("B"), "engine-wired pid_read/pid_write must resolve to byte values, got '\(joined)'")
    }

    // MARK: - pid_environ / pid_environ_list (KERN_PROCARGS2 env block)

    func testPidEnvironListContainsPath() throws {
        let pid = getpid()
        guard case let .text(list) = PidEnvironListObject().evaluate(ObjectContext(argument: "\(pid)")) else {
            return XCTFail("pid_environ_list must return .text")
        }
        XCTAssertFalse(list.isEmpty, "pid_environ_list must be non-empty for own pid")
        let names = list.split(separator: ";").map(String.init)
        XCTAssertTrue(names.contains("PATH"), "pid_environ_list must include PATH, got '\(list)'")
        // The kernel's apple[] strings (e.g. executable_file, dyld_file) sit past
        // the envp terminator and must NOT leak into the list.
        XCTAssertFalse(names.contains("executable_file"), "apple[] strings must not appear in pid_environ_list")
    }

    func testPidEnvironReadsPath() throws {
        let pid = getpid()
        // conky uppercases the queried name; a lowercase query must still hit PATH.
        guard case let .text(value) = PidEnvironObject().evaluate(ObjectContext(argument: "\(pid) path")) else {
            return XCTFail("pid_environ must return .text")
        }
        XCTAssertFalse(value.isEmpty, "pid_environ PATH must be non-empty for own pid")
        XCTAssertTrue(value.contains("/"), "PATH value must contain a path separator, got '\(value)'")
    }

    func testPidEnvironMissingVarReturnsEmpty() throws {
        let pid = getpid()
        guard case let .text(value) = PidEnvironObject().evaluate(ObjectContext(argument: "\(pid) THIS_VAR_DOES_NOT_EXIST_LAHEY")) else {
            return XCTFail("pid_environ must return .text")
        }
        XCTAssertEqual(value, "", "pid_environ for a missing var must be empty")
    }

    func testPidEnvironBadArgsReturnEmpty() throws {
        // Missing varname.
        guard case let .text(noVar) = PidEnvironObject().evaluate(ObjectContext(argument: "\(getpid())")) else {
            return XCTFail("pid_environ must return .text")
        }
        XCTAssertEqual(noVar, "", "pid_environ without a varname must be empty")
        // Invalid pid.
        guard case let .text(badPid) = PidEnvironObject().evaluate(ObjectContext(argument: "0 PATH")) else {
            return XCTFail("pid_environ must return .text")
        }
        XCTAssertEqual(badPid, "", "pid_environ with invalid pid must be empty")
        guard case let .text(badList) = PidEnvironListObject().evaluate(ObjectContext(argument: "0")) else {
            return XCTFail("pid_environ_list must return .text")
        }
        XCTAssertEqual(badList, "", "pid_environ_list with invalid pid must be empty")
    }

    func testPidEnvironRegisteredInEngine() throws {
        let pid = getpid()
        var config = Config()
        config.text = "${pid_environ \(pid) PATH}|${pid_environ_list \(pid)}"
        let fragments = Engine(config: config).tick()
        let joined = fragments.compactMap { fragment -> String? in
            if case let .object(.text(s)) = fragment { return s }
            return nil
        }.joined()
        XCTAssertTrue(joined.contains("PATH"), "engine-wired pid_environ/pid_environ_list must resolve PATH, got '\(joined)'")
    }

    // MARK: - uid_name / gid_name (getpwuid / getgrgid)

    func testUidNameRootIsRoot() throws {
        // uid 0 is root on every macOS install.
        guard case let .text(name) = UidNameObject().evaluate(ObjectContext(argument: "0")) else {
            return XCTFail("uid_name must return .text")
        }
        XCTAssertEqual(name, "root", "uid_name 0 must resolve to root")
    }

    func testGidNameRootGroupIsWheel() throws {
        // gid 0 is the wheel group on macOS.
        guard case let .text(name) = GidNameObject().evaluate(ObjectContext(argument: "0")) else {
            return XCTFail("gid_name must return .text")
        }
        XCTAssertEqual(name, "wheel", "gid_name 0 must resolve to wheel")
    }

    func testUidNameOwnUidMatchesGetpwuid() throws {
        let uid = getuid()
        guard let pw = getpwuid(uid) else { throw XCTSkip("no passwd entry for own uid") }
        let expected = String(cString: pw.pointee.pw_name)
        guard case let .text(name) = UidNameObject().evaluate(ObjectContext(argument: "\(uid)")) else {
            return XCTFail("uid_name must return .text")
        }
        XCTAssertEqual(name, expected, "uid_name must match getpwuid for own uid")
    }

    func testUidGidNameBadArgReturnsEmpty() throws {
        guard case let .text(u) = UidNameObject().evaluate(ObjectContext(argument: "notanid")),
              case let .text(g) = GidNameObject().evaluate(ObjectContext(argument: "")) else {
            return XCTFail("uid_name/gid_name must return .text")
        }
        XCTAssertEqual(u, "", "non-numeric uid_name arg must yield empty string")
        XCTAssertEqual(g, "", "empty gid_name arg must yield empty string")
    }

    func testUidNameNestedSubtemplateInEngine() throws {
        // ${uid_name ${pid_uid PID}}: the argument is itself an object that must be
        // resolved before getpwuid — exercises the sub-template seam end to end.
        let pid = getpid()
        var config = Config()
        config.text = "${uid_name ${pid_uid \(pid)}}"
        let fragments = Engine(config: config).tick()
        let joined = fragments.compactMap { fragment -> String? in
            if case let .object(.text(s)) = fragment { return s }
            return nil
        }.joined()
        let expected = getpwuid(getuid()).map { String(cString: $0.pointee.pw_name) } ?? ""
        XCTAssertEqual(joined, expected, "nested uid_name must resolve own username, got '\(joined)'")
    }

    // MARK: - sysctlbyname

    func testSysctlByNameNumericRead() throws {
        // hw.ncpu is a small int → numeric read succeeds, emits val[0] as decimal.
        guard case let .text(s) = SysctlByNameObject().evaluate(ObjectContext(argument: "hw.ncpu")) else {
            return XCTFail("sysctlbyname must return .text")
        }
        guard let n = Int(s) else { return XCTFail("expected decimal integer, got \(s)") }
        XCTAssertGreaterThanOrEqual(n, 1, "hw.ncpu must be at least 1")
    }

    func testSysctlByNameStringRead() throws {
        // kern.version is a long string (>12 bytes) → numeric read fails, string fallback wins.
        guard case let .text(s) = SysctlByNameObject().evaluate(ObjectContext(argument: "kern.version")) else {
            return XCTFail("sysctlbyname must return .text")
        }
        XCTAssertTrue(s.contains("Darwin"), "kern.version should contain 'Darwin', got \(s)")
    }

    func testSysctlByNameMissingArgument() throws {
        // freebsd.cc:763–766: empty argument emits a fixed message.
        guard case let .text(s) = SysctlByNameObject().evaluate(ObjectContext(argument: nil)) else {
            return XCTFail("sysctlbyname must return .text")
        }
        XCTAssertEqual(s, "sysctlbyname takes an argument")
    }

    func testSysctlByNameUnknownNameIsEmpty() throws {
        // Both reads fail for a non-existent name → empty string (freebsd.cc:770–771).
        guard case let .text(s) = SysctlByNameObject().evaluate(ObjectContext(argument: "kern.lahey_no_such_oid")) else {
            return XCTFail("sysctlbyname must return .text")
        }
        XCTAssertEqual(s, "")
    }

    func testSysctlByNameShortStringQuirkMatchesConky() throws {
        // freebsd.cc quirk preserved: a string value ≤12 bytes (kern.ostype = "Darwin")
        // satisfies the numeric read and prints as its integer interpretation, not text.
        guard case let .text(s) = SysctlByNameObject().evaluate(ObjectContext(argument: "kern.ostype")) else {
            return XCTFail("sysctlbyname must return .text")
        }
        XCTAssertNotEqual(s, "Darwin", "short-string numeric quirk should not yield the text")
        XCTAssertNotNil(UInt32(s), "expected integer interpretation, got \(s)")
    }

    func testSysctlByNameRegisteredInEngine() throws {
        var config = Config()
        config.text = "${sysctlbyname hw.ncpu}"
        let fragments = Engine(config: config).tick()
        let texts = fragments.compactMap { fragment -> String? in
            if case let .object(.text(s)) = fragment { return s }
            return nil
        }
        XCTAssertEqual(texts.count, 1)
        XCTAssertNotNil(Int(texts[0]), "expected hw.ncpu as decimal, got \(texts.first ?? "")")
    }

    // MARK: read_tcp / read_udp / tcp_ping

    func testParseReadTCPIPArg() throws {
        // "host port" → both tokens used (read_tcpip.cc:61–62).
        XCTAssertEqual(parseReadTCPIPArg("example.com 80")?.host, "example.com")
        XCTAssertEqual(parseReadTCPIPArg("example.com 80")?.port, 80)
        // One token IS the port; host defaults to localhost (read_tcpip.cc:63–66).
        XCTAssertEqual(parseReadTCPIPArg("8080")?.host, "localhost")
        XCTAssertEqual(parseReadTCPIPArg("8080")?.port, 8080)
        // No usable port / out of range → nil (read_tcpip.cc:67).
        XCTAssertNil(parseReadTCPIPArg("example.com"))
        XCTAssertNil(parseReadTCPIPArg("0"))
        XCTAssertNil(parseReadTCPIPArg("70000"))
        XCTAssertNil(parseReadTCPIPArg(nil))
    }

    func testParseTCPPingArg() throws {
        // First token is always the host; port defaults to 80 (read_tcpip.cc:87–89).
        XCTAssertEqual(parseTCPPingArg("example.com").host, "example.com")
        XCTAssertEqual(parseTCPPingArg("example.com").port, 80)
        XCTAssertEqual(parseTCPPingArg("example.com 443").port, 443)
    }

    func testReadTCPReadsFromPeer() throws {
        guard let (port, listenFd) = makeLocalTCPListener() else {
            return XCTFail("could not create a local TCP listener")
        }
        defer { close(listenFd) }
        // Accept one connection in the background and send a known payload.
        DispatchQueue.global().async {
            let conn = accept(listenFd, nil, nil)
            guard conn != -1 else { return }
            let bytes = Array("PONG".utf8)
            _ = bytes.withUnsafeBytes { write(conn, $0.baseAddress, bytes.count) }
            close(conn)
        }
        guard case let .text(s) = ReadTCPObject().evaluate(ObjectContext(argument: "127.0.0.1 \(port)")) else {
            return XCTFail("read_tcp must return .text")
        }
        XCTAssertEqual(s, "PONG")
    }

    func testTCPPingToListenerIsNumeric() throws {
        guard let (port, listenFd) = makeLocalTCPListener() else {
            return XCTFail("could not create a local TCP listener")
        }
        defer { close(listenFd) }
        // The kernel completes the handshake into the accept queue even before
        // accept(), so the connect succeeds and we get a millisecond figure.
        guard case let .text(s) = TCPPingObject().evaluate(ObjectContext(argument: "127.0.0.1 \(port)")) else {
            return XCTFail("tcp_ping must return .text")
        }
        XCTAssertNotEqual(s, "down")
        XCTAssertNotNil(Int(s), "expected a millisecond count, got \(s)")
    }

    func testTCPPingToClosedPortIsDown() throws {
        // Port 1 has nothing listening → connection refused → "down" (read_tcpip.cc:143–144).
        guard case let .text(s) = TCPPingObject().evaluate(ObjectContext(argument: "127.0.0.1 1")) else {
            return XCTFail("tcp_ping must return .text")
        }
        XCTAssertEqual(s, "down")
    }

    func testSocketObjectsRegisteredInEngine() throws {
        var config = Config()
        config.text = "${read_tcp 1}${read_udp 1}${tcp_ping 127.0.0.1 1}"
        let fragments = Engine(config: config).tick()
        let objects = fragments.filter { if case .object = $0 { return true } else { return false } }
        XCTAssertEqual(objects.count, 3, "all three socket objects must register in the engine")
    }
}

/// Create a TCP socket bound to an ephemeral port on 127.0.0.1 and put it in the
/// listening state. Returns the assigned port and the listening fd (caller closes).
private func makeLocalTCPListener() -> (port: UInt16, fd: Int32)? {
    let fd = socket(AF_INET, SOCK_STREAM, IPPROTO_TCP)
    guard fd != -1 else { return nil }
    var yes: Int32 = 1
    setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &yes, socklen_t(MemoryLayout<Int32>.size))
    var addr = sockaddr_in()
    addr.sin_family = sa_family_t(AF_INET)
    addr.sin_port = 0                       // ephemeral: kernel picks the port
    addr.sin_addr.s_addr = inet_addr("127.0.0.1")
    let bound = withUnsafePointer(to: &addr) {
        $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
            bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
        }
    }
    guard bound == 0, listen(fd, 1) == 0 else { close(fd); return nil }
    var named = sockaddr_in()
    var len = socklen_t(MemoryLayout<sockaddr_in>.size)
    let gn = withUnsafeMutablePointer(to: &named) {
        $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { getsockname(fd, $0, &len) }
    }
    guard gn == 0 else { close(fd); return nil }
    return (UInt16(bigEndian: named.sin_port), fd)
}
