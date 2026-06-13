// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import Foundation

/// Drives all data-source refreshes and re-renders on a single shared cadence,
/// mirroring Conky's design where one `update_interval` tick refreshes every
/// active stat via the shared `update_cb` mechanism (`../conky/src/update-cb.hh`).
///
/// One timer for the whole app keeps idle cost low — important given the
/// lightweight performance budget (`docs/decisions/0001-impl-strategy.md`).
///
/// SCAFFOLD: timer plumbing only; the tick body is a stub.
final class UpdateLoop {
    private var timer: Timer?
    private let interval: TimeInterval
    private let onTick: () -> Void

    init(interval: TimeInterval, onTick: @escaping () -> Void) {
        self.interval = interval
        self.onTick = onTick
    }

    func start() {
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            self?.onTick()
        }
        // Common mode so the loop keeps ticking during window interaction.
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }
}
