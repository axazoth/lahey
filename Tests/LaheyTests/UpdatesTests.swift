// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import XCTest
@testable import Lahey

/// `${updates}` / `${no_update}` / `${blink}` / `${if_updatenr}` — objects driven
/// by the per-engine update counter (`../conky/src/common.cc`).
final class UpdatesTests: XCTestCase {

    /// Build one engine and render `text` across `ticks` consecutive updates,
    /// so the shared counter and per-object caches persist (as at runtime).
    private func renderTicks(_ text: String, ticks: Int) -> [String] {
        var config = Config()
        config.text = text
        let engine = Engine(config: config)
        return (0..<ticks).map { _ in renderPlainText(engine.tick()) }
    }

    func testUpdatesCounts() {
        XCTAssertEqual(renderTicks("${updates}", ticks: 3), ["1", "2", "3"])
    }

    /// `${no_update}` freezes its argument's value at first render.
    func testNoUpdateFreezesValue() {
        let out = renderTicks("${no_update u=${updates}}", ticks: 3)
        XCTAssertEqual(out, ["u=1", "u=1", "u=1"])
    }

    /// `${blink}` alternates between the text and an equal-width blank each tick
    /// (visible on odd ticks, where the counter is odd).
    func testBlinkAlternates() {
        let out = renderTicks("${blink hi}", ticks: 4)
        XCTAssertEqual(out, ["hi", "  ", "hi", "  "])
    }

    /// `${if_updatenr N}` is true when `total % updatereset == N-1`. With a single
    /// `${if_updatenr 2}`, updatereset=2 → true on odd ticks.
    func testIfUpdatenrCycles() {
        let out = renderTicks("[${if_updatenr 2}X${endif}]", ticks: 4)
        XCTAssertEqual(out, ["[X]", "[]", "[X]", "[]"])
    }

    /// With three arguments, updatereset is the max (3) — precomputed from the
    /// template — so the branches light up on successive ticks from tick 1:
    /// tick1→1%3==1 (N=2→"b"), tick2→2%3==2 (N=3→"c"), tick3→0 (N=1→"a").
    func testIfUpdatenrMaxResetPeriod() {
        let out = renderTicks(
            "${if_updatenr 1}a${endif}${if_updatenr 2}b${endif}${if_updatenr 3}c${endif}", ticks: 3)
        XCTAssertEqual(out, ["b", "c", "a"])
    }

    func testRegisteredInEngine() {
        for name in ["updates", "no_update", "blink"] {
            var config = Config(); config.text = "${\(name) x}"
            _ = Engine(config: config).tick()   // must not crash
        }
    }
}
