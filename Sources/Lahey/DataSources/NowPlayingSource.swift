// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import AppKit

/// Now-playing track info, the macOS analog of Conky's Linux music-player objects
/// (`mpd_*`). Conky talks to a music *daemon*; macOS has no single equivalent, so
/// this queries the running media apps via Apple Events (ScriptingBridge): **Music**
/// (`com.apple.Music`), then **Spotify** (`com.spotify.client`), then **VLC**
/// (`org.videolan.vlc`). VLC's dictionary only exposes a combined item name (no
/// artist/album split) and a boolean play state, so its fields are coarser.
/// (foobar2000's macOS build ships no AppleScript dictionary, so it can't be
/// reached this way — only MediaRemote could, and Apple restricts that on 15.4+.)
///
/// Design notes:
///   - We only script an app that is **already running** (checked via
///     `NSRunningApplication`), so polling never *launches* Music/Spotify.
///   - The first Apple Event to an app triggers a one-time **Automation**
///     permission prompt; until granted (or if denied) queries return nothing and
///     the fields read empty — no crash.
///   - MediaRemote (the broader private framework) is intentionally avoided: Apple
///     restricted `MRMediaRemoteGetNowPlayingInfo` for third-party apps in macOS
///     15.4+, so it returns nothing on current systems.
final class NowPlayingSource: DataSource {
    let id = "nowplaying"

    private(set) var status = ""        // "Playing" / "Paused" / "Stopped"
    private(set) var title = ""
    private(set) var artist = ""
    private(set) var album = ""
    private(set) var albumArtist = ""
    private(set) var elapsed = 0.0      // seconds
    private(set) var length = 0.0       // seconds
    private(set) var shuffle = false
    private(set) var repeatOn = false

    var playing: Bool { status == "Playing" }
    var percent: Double { length > 0 ? min(100, max(0, elapsed / length * 100)) : 0 }
    /// "artist - title", or just the title when there's no artist (mpd_smart).
    var smart: String { artist.isEmpty ? title : "\(artist) - \(title)" }

    func refresh() {
        if isRunning("com.apple.Music"), apply(queryMusic()) { return }
        if isRunning("com.spotify.client"), apply(querySpotify()) { return }
        if isRunning("org.videolan.vlc"), apply(queryVLC()) { return }
        clear()
    }

    private func isRunning(_ bundleID: String) -> Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty
    }

    private func clear() {
        status = ""; title = ""; artist = ""; album = ""; albumArtist = ""
        elapsed = 0; length = 0; shuffle = false; repeatOn = false
    }

    /// Apply parsed fields; returns false when the app reported nothing playable
    /// (so `refresh()` can try the next app).
    private func apply(_ f: NowPlaying?) -> Bool {
        guard let f, !f.title.isEmpty || f.status == "Stopped" else { return false }
        status = f.status; title = f.title; artist = f.artist; album = f.album
        albumArtist = f.albumArtist; elapsed = f.elapsed; length = f.length
        shuffle = f.shuffle; repeatOn = f.repeatOn
        return true
    }

    // MARK: - App queries (only invoked when the app is already running)

    private func queryMusic() -> NowPlaying? {
        // Music: position/duration in seconds; player state playing/paused/stopped.
        let script = """
        tell application "Music"
          set st to (player state as text)
          if st is "stopped" then return "Stopped"
          set t to (name of current track)
          set a to (artist of current track)
          set al to (album of current track)
          set aa to (album artist of current track)
          set pos to (player position)
          set dur to (duration of current track)
          set sh to (shuffle enabled as text)
          set rp to (song repeat as text)
          return st & tab & t & tab & a & tab & al & tab & aa & tab & (pos as text) & tab & (dur as text) & tab & sh & tab & rp
        end tell
        """
        return NowPlaying.parse(runAppleScript(script), durationInMillis: false)
    }

    private func querySpotify() -> NowPlaying? {
        // Spotify: position in seconds, duration in milliseconds; no album artist.
        let script = """
        tell application "Spotify"
          set st to (player state as text)
          if st is "stopped" then return "Stopped"
          set t to (name of current track)
          set a to (artist of current track)
          set al to (album of current track)
          set pos to (player position)
          set dur to (duration of current track)
          set sh to (shuffling as text)
          set rp to (repeating as text)
          return st & tab & t & tab & a & tab & al & tab & "" & tab & (pos as text) & tab & (dur as text) & tab & sh & tab & rp
        end tell
        """
        return NowPlaying.parse(runAppleScript(script), durationInMillis: true)
    }

    private func queryVLC() -> NowPlaying? {
        // VLC: a single combined "name of current item" (no artist/album split),
        // current time / duration in seconds, and a boolean `playing`.
        let script = """
        tell application "VLC"
          set nm to (name of current item)
          if nm is missing value then return "Stopped"
          return (playing as text) & tab & nm & tab & ((current time) as text) & tab & ((duration of current item) as text)
        end tell
        """
        return NowPlaying.parseVLC(runAppleScript(script))
    }

    private func runAppleScript(_ source: String) -> String? {
        var error: NSDictionary?
        guard let script = NSAppleScript(source: source) else { return nil }
        let result = script.executeAndReturnError(&error)
        if error != nil { return nil }   // not authorized, app busy, etc. → no data
        return result.stringValue
    }
}

/// Parsed tab-separated now-playing record (shared by the Music/Spotify queries).
struct NowPlaying {
    var status = "", title = "", artist = "", album = "", albumArtist = ""
    var elapsed = 0.0, length = 0.0
    var shuffle = false, repeatOn = false

    /// Parse the tab-joined AppleScript result. `"Stopped"` (no tabs) is a valid
    /// stopped state. `durationInMillis` converts Spotify's ms duration to seconds.
    static func parse(_ raw: String?, durationInMillis: Bool) -> NowPlaying? {
        guard let raw, !raw.isEmpty else { return nil }
        if raw == "Stopped" { return NowPlaying(status: "Stopped") }
        let f = raw.components(separatedBy: "\t")
        guard f.count >= 9 else { return nil }
        let dur = (Double(f[6]) ?? 0) / (durationInMillis ? 1000 : 1)
        return NowPlaying(
            status: normalizeStatus(f[0]), title: f[1], artist: f[2], album: f[3],
            albumArtist: f[4], elapsed: Double(f[5]) ?? 0, length: dur,
            shuffle: f[7] == "true", repeatOn: f[8] != "false" && f[8] != "off" && !f[8].isEmpty)
    }

    /// Parse VLC's 4-field result (playing, name, current-time-s, duration-s). VLC
    /// has no artist/album and no paused/stopped distinction beyond the `playing`
    /// flag, so a loaded-but-not-playing item reads as "Paused".
    static func parseVLC(_ raw: String?) -> NowPlaying? {
        guard let raw, !raw.isEmpty else { return nil }
        if raw == "Stopped" { return NowPlaying(status: "Stopped") }
        let f = raw.components(separatedBy: "\t")
        guard f.count >= 4 else { return nil }
        return NowPlaying(status: f[0] == "true" ? "Playing" : "Paused", title: f[1],
                          elapsed: Double(f[2]) ?? 0, length: Double(f[3]) ?? 0)
    }

    /// Normalize player-state text to Conky's capitalized form.
    static func normalizeStatus(_ s: String) -> String {
        switch s.lowercased() {
        case "playing": return "Playing"
        case "paused":  return "Paused"
        case "stopped": return "Stopped"
        default:        return s.capitalized
        }
    }
}
