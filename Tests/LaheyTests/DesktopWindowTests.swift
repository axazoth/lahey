// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import XCTest
import AppKit
@testable import Lahey

/// Verifies the window's *resolved* Spaces collection-behavior and level — i.e.
/// that the config → window wiring sets what we intend. (Whether macOS then honors
/// it is a runtime GUI matter, checked manually.)
final class DesktopWindowTests: XCTestCase {

    private func fixedWindow(_ spaces: DesktopWindow.Spaces) -> DesktopWindow {
        DesktopWindow(placement: .fixed(alignment: .topLeft, gap: .init(x: 10, y: 10)),
                      spaces: spaces)
    }

    private func draggableWindow(_ spaces: DesktopWindow.Spaces) -> DesktopWindow {
        DesktopWindow(placement: .draggable(gap: .init(x: 10, y: 10)), spaces: spaces)
    }

    func testAllJoinsEverySpace() {
        let w = fixedWindow(.all)
        XCTAssertTrue(w.collectionBehavior.contains(.canJoinAllSpaces))
        XCTAssertFalse(w.collectionBehavior.contains(.stationary))   // pins to one Space
        XCTAssertFalse(w.collectionBehavior.contains(.moveToActiveSpace))
    }

    func testFollowMovesToActiveSpace() {
        let w = fixedWindow(.followActive)
        XCTAssertTrue(w.collectionBehavior.contains(.moveToActiveSpace))
        XCTAssertFalse(w.collectionBehavior.contains(.canJoinAllSpaces))
    }

    func testPinnedHasNoSpacesFlag() {
        let w = fixedWindow(.pinned)
        XCTAssertFalse(w.collectionBehavior.contains(.canJoinAllSpaces))
        XCTAssertFalse(w.collectionBehavior.contains(.moveToActiveSpace))
        XCTAssertFalse(w.collectionBehavior.contains(.stationary))
    }

    /// All fixed modes are at normal level — Spaces membership (incl.
    /// canJoinAllSpaces) is only honored for managed windows there.
    func testLevels() {
        XCTAssertEqual(fixedWindow(.all).level, .normal)
        XCTAssertEqual(fixedWindow(.followActive).level, .normal)
        XCTAssertEqual(fixedWindow(.pinned).level, .normal)
    }

    /// A fixed `.all` widget must re-assert its back-order on Space changes — else a
    /// canJoinAllSpaces window creeps above other windows after a Space round-trip.
    /// `.followActive` re-asserts in any placement; `.pinned` never does; a draggable
    /// window is user-facing and is never sunk (even with `.all`).
    func testObservesActiveSpaceChanges() {
        XCTAssertTrue(fixedWindow(.all).observesActiveSpaceChanges)            // the fix
        XCTAssertTrue(fixedWindow(.followActive).observesActiveSpaceChanges)
        XCTAssertFalse(fixedWindow(.pinned).observesActiveSpaceChanges)
        XCTAssertTrue(draggableWindow(.followActive).observesActiveSpaceChanges)
        XCTAssertFalse(draggableWindow(.all).observesActiveSpaceChanges)
        XCTAssertFalse(draggableWindow(.pinned).observesActiveSpaceChanges)
    }
}
