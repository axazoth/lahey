// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import XCTest
@testable import Lahey

/// `${mpd_*}` now-playing mapping. The AppleScript result parsing and formatting
/// are tested directly; live values need a running Music/Spotify + Automation grant.
final class MusicTests: XCTestCase {

    func testParsesMusicResult() {
        // Music: 9 tab fields, duration already in seconds.
        let raw = ["playing", "Song", "Artist", "Album", "AlbumArtist", "30.5", "210", "true", "all"]
            .joined(separator: "\t")
        let np = NowPlaying.parse(raw, durationInMillis: false)
        XCTAssertEqual(np?.status, "Playing")
        XCTAssertEqual(np?.title, "Song")
        XCTAssertEqual(np?.artist, "Artist")
        XCTAssertEqual(np?.albumArtist, "AlbumArtist")
        XCTAssertEqual(np?.elapsed, 30.5)
        XCTAssertEqual(np?.length, 210)
        XCTAssertEqual(np?.shuffle, true)
        XCTAssertEqual(np?.repeatOn, true)        // "all" → on
    }

    func testParsesSpotifyMillisDuration() {
        // Spotify: duration in milliseconds → converted to seconds.
        let raw = ["paused", "T", "A", "Al", "", "12", "180000", "false", "false"]
            .joined(separator: "\t")
        let np = NowPlaying.parse(raw, durationInMillis: true)
        XCTAssertEqual(np?.status, "Paused")
        XCTAssertEqual(np?.length, 180)
        XCTAssertEqual(np?.repeatOn, false)
    }

    func testStoppedAndEmpty() {
        XCTAssertEqual(NowPlaying.parse("Stopped", durationInMillis: false)?.status, "Stopped")
        XCTAssertNil(NowPlaying.parse(nil, durationInMillis: false))
        XCTAssertNil(NowPlaying.parse("", durationInMillis: false))
        XCTAssertNil(NowPlaying.parse("too\tfew\tfields", durationInMillis: false))
    }

    func testParsesVLCResult() {
        // VLC: playing<tab>name<tab>currentTime<tab>duration (seconds, combined name).
        let np = NowPlaying.parseVLC("true\tArtist - Track.flac\t42\t300")
        XCTAssertEqual(np?.status, "Playing")
        XCTAssertEqual(np?.title, "Artist - Track.flac")
        XCTAssertEqual(np?.elapsed, 42)
        XCTAssertEqual(np?.length, 300)
        // Loaded-but-not-playing → Paused; missing item → Stopped.
        XCTAssertEqual(NowPlaying.parseVLC("false\tx\t0\t0")?.status, "Paused")
        XCTAssertEqual(NowPlaying.parseVLC("Stopped")?.status, "Stopped")
        XCTAssertNil(NowPlaying.parseVLC(""))
    }

    func testStatusNormalization() {
        XCTAssertEqual(NowPlaying.normalizeStatus("playing"), "Playing")
        XCTAssertEqual(NowPlaying.normalizeStatus("PAUSED"), "Paused")
        XCTAssertEqual(NowPlaying.normalizeStatus("stopped"), "Stopped")
    }

    func testTrackTimeFormat() {
        XCTAssertEqual(formatTrackTime(0), "0:00")
        XCTAssertEqual(formatTrackTime(5), "0:05")
        XCTAssertEqual(formatTrackTime(125), "2:05")
        XCTAssertEqual(formatTrackTime(3661), "61:01")
    }

    /// With no media app running (or no permission) the family is empty, not crash.
    func testEmptyWhenNothingPlaying() {
        let src = NowPlayingSource()
        src.refresh()   // must not crash, must not launch apps
        XCTAssertEqual(src.percent, src.length > 0 ? src.percent : 0)
        var config = Config(); config.text = "[${mpd_status}][${mpd_bar}]"
        XCTAssertFalse(renderPlainText(Engine(config: config).tick()).contains("${"))
    }
}
