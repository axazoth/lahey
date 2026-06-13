// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import AppKit
import Darwin
import QuartzCore

// ADR-0001 performance spike — a *minimal* native Swift/AppKit desktop widget,
// with a MODE switch so one binary can measure two configurations for idle
// wakeups + energy. Select via the SPIKE_MODE env var:
//
//   baseline : translucent filled window + custom NSView.draw + 100 ms leeway
//              (the original spike; measured ~4.4 wakeups/s, energy ~0.16).
//   tuned    : CLEAR window (glyphs only, conky-style) + NSTextField label +
//              implicit CA animations disabled + 500 ms timer leeway.
//
// Default is "tuned". This is a THROWAWAY measurement artifact — NOT part of the
// shipping app. See bench/README.md for the build + measurement protocol.
//
// Shape mirrors the lightest reasonable form of the real thing: accessory NSApp,
// one borderless desktop NSWindow, ONE DispatchSourceTimer @ 1 Hz, ONE data
// source — host_processor_info(PROCESSOR_CPU_LOAD_INFO), the same Mach call
// conky's darwin.mm and XRG's CPU miner use — and one text update per tick.

enum SpikeMode {
    case baseline, tuned
    static var current: SpikeMode {
        ProcessInfo.processInfo.environment["SPIKE_MODE"] == "baseline" ? .baseline : .tuned
    }
}

/// Aggregate CPU busy% via host_processor_info(PROCESSOR_CPU_LOAD_INFO),
/// differenced between successive samples.
final class CPUSampler {
    private var prevBusy: UInt64 = 0
    private var prevIdle: UInt64 = 0

    func sample() -> Double {
        var cpuCount: natural_t = 0
        var info: processor_info_array_t?
        var infoCount: mach_msg_type_number_t = 0
        let kr = host_processor_info(mach_host_self(),
                                     PROCESSOR_CPU_LOAD_INFO,
                                     &cpuCount,
                                     &info,
                                     &infoCount)
        guard kr == KERN_SUCCESS, let info = info else { return 0 }
        defer {
            let size = vm_size_t(infoCount) * vm_size_t(MemoryLayout<integer_t>.stride)
            vm_deallocate(mach_task_self_, vm_address_t(UInt(bitPattern: info)), size)
        }
        let ticks = UnsafeBufferPointer(start: info, count: Int(infoCount))
        var busy: UInt64 = 0
        var idle: UInt64 = 0
        for cpu in 0..<Int(cpuCount) {
            let base = cpu * Int(CPU_STATE_MAX)
            busy += UInt64(ticks[base + Int(CPU_STATE_USER)])
            busy += UInt64(ticks[base + Int(CPU_STATE_SYSTEM)])
            busy += UInt64(ticks[base + Int(CPU_STATE_NICE)])
            idle += UInt64(ticks[base + Int(CPU_STATE_IDLE)])
        }
        let dBusy = busy &- prevBusy
        let dIdle = idle &- prevIdle
        prevBusy = busy
        prevIdle = idle
        let total = dBusy + dIdle
        guard total > 0 else { return 0 }
        return Double(dBusy) / Double(total) * 100.0
    }
}

/// Baseline render path: one line drawn with Core Text via a full view redraw.
final class SpikeView: NSView {
    var text: String = "CPU: --%"
    override var isFlipped: Bool { true }
    override func draw(_ dirtyRect: NSRect) {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedSystemFont(ofSize: 13, weight: .regular),
            .foregroundColor: NSColor.white,
        ]
        NSAttributedString(string: text, attributes: attrs).draw(at: NSPoint(x: 8, y: 8))
    }
}

/// Owns the desktop window + the single 1 Hz timer.
final class SpikeController {
    private let mode = SpikeMode.current
    private let window: NSWindow
    private let sampler = CPUSampler()
    private var timer: DispatchSourceTimer?
    private let view = SpikeView()                              // baseline
    private let label = NSTextField(labelWithString: "CPU: --%") // tuned

    init() {
        window = NSWindow(contentRect: NSRect(x: 100, y: 100, width: 200, height: 50),
                          styleMask: [.borderless],
                          backing: .buffered,
                          defer: false)
        window.isOpaque = false
        window.hasShadow = false
        window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)) + 1)
        window.ignoresMouseEvents = true
        window.collectionBehavior = [.canJoinAllSpaces, .stationary]
        window.displaysWhenScreenProfileChanges = false

        switch mode {
        case .baseline:
            window.backgroundColor = NSColor.black.withAlphaComponent(0.45)
            window.contentView = view
        case .tuned:
            // conky-style: fully clear window, only the glyphs paint. A small
            // layer-backed label redraws just its text region per tick.
            window.backgroundColor = .clear
            label.font = NSFont.monospacedSystemFont(ofSize: 13, weight: .regular)
            label.textColor = .white
            label.drawsBackground = false
            label.isBezeled = false
            label.isEditable = false
            label.isSelectable = false
            label.frame = NSRect(x: 8, y: 16, width: 184, height: 18)
            let container = NSView(frame: NSRect(x: 0, y: 0, width: 200, height: 50))
            container.addSubview(label)
            window.contentView = container
        }
        window.orderFront(nil)

        _ = sampler.sample() // prime the baseline so the first display is a real delta

        let t = DispatchSource.makeTimerSource(flags: [], queue: .main)
        let leeway: DispatchTimeInterval = (mode == .tuned) ? .milliseconds(500) : .milliseconds(100)
        t.schedule(deadline: .now() + 1.0, repeating: 1.0, leeway: leeway)
        t.setEventHandler { [weak self] in
            guard let self else { return }
            let s = String(format: "CPU: %.1f%%", self.sampler.sample())
            switch self.mode {
            case .baseline:
                self.view.text = s
                self.view.needsDisplay = true
            case .tuned:
                // No implicit fade animation on the text change → no extra
                // CoreAnimation compositing/wakeups scheduled per tick.
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                self.label.stringValue = s
                CATransaction.commit()
            }
        }
        t.resume()
        timer = t
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let controller = SpikeController()
app.run()
