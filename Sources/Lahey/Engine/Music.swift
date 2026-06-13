// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import Foundation

/// `${mpd_*}` objects — Conky's Music Player Daemon family, repurposed on macOS
/// to report the **system now-playing track** (`NowPlayingSource`: Music / Spotify
/// via Apple Events). macOS has no MPD; these are the closest faithful mapping, so
/// a Linux Conky config's `mpd_*` lines work natively. Fields with no macOS
/// equivalent (`mpd_file`, `mpd_bitrate`, `mpd_track`, `mpd_date`, `mpd_comment`,
/// `mpd_vol`) render empty.
struct MusicObject: LaheyObject {
    enum Field {
        case title, artist, album, albumArtist, name, status, smart
        case elapsed, length, percent, repeatOn, random
        case unsupported
    }
    static let name = "mpd_title"
    let source: NowPlayingSource
    let field: Field

    func evaluate(_ context: ObjectContext) -> ObjectValue {
        switch field {
        case .title:       return .text(source.title)
        case .artist:      return .text(source.artist)
        case .album:       return .text(source.album)
        case .albumArtist: return .text(source.albumArtist)
        case .name:        return .text(source.title)               // MPD "name" → track title
        case .status:      return .text(source.status)
        case .smart:       return .text(source.smart)
        case .elapsed:     return .text(formatTrackTime(source.elapsed))
        case .length:      return .text(formatTrackTime(source.length))
        case .percent:     return .text("\(Int(source.percent))")
        case .repeatOn:    return .text(source.repeatOn ? "On" : "Off")
        case .random:      return .text(source.shuffle ? "On" : "Off")
        case .unsupported: return .text("")
        }
    }
}

/// `${mpd_bar}` — track progress as a bar (elapsed / length).
struct MusicBarObject: LaheyObject {
    static let name = "mpd_bar"
    let source: NowPlayingSource
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        .bar(fraction: source.percent / 100)
    }
}

/// Format a track time in `m:ss` (Conky's `mpd_elapsed`/`mpd_length` form).
func formatTrackTime(_ seconds: Double) -> String {
    let total = Int(seconds.rounded())
    return String(format: "%d:%02d", total / 60, total % 60)
}
