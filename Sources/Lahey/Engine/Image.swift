// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import Foundation

/// A parsed `${image}` reference. Conky renders images with Imlib2; the native
/// macOS port uses `NSImage`, which decodes PNG/JPEG/etc. with no extra
/// dependency. See `../conky/src/content/imlib2.cc` (`scan_image`).
struct ImageSpec: Equatable {
    var path: String
    /// `-p x,y` — absolute draw position in the widget. `nil` = inline at the cursor.
    var x: Double?
    var y: Double?
    /// `-s WxH` — scaled size. `nil` = the image's natural size.
    var width: Double?
    var height: Double?
}

/// `${image <path> (-p x,y) (-s WxH) (-n) (-f interval)}` — render an image.
/// Mirrors Conky's `scan_image` argument grammar (`imlib2.cc`): a path followed
/// by optional `-p` position, `-s` size, `-n` no-cache, `-f` flush interval.
/// Lahey caches decoded images by path in the renderer; `-n`/`-f` are accepted
/// and currently ignored (NSImage decode is cheap and the path is the cache key).
struct ImageObject: LaheyObject {
    static let name = "image"
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        guard let spec = Self.parse(context.argument) else { return .text("") }
        return .image(spec)
    }

    /// Parse `path -p x,y -s WxH -n -f interval`. The path is the first
    /// whitespace-delimited token; flags follow. Unknown tokens are ignored.
    static func parse(_ argument: String?) -> ImageSpec? {
        guard let argument = argument?.trimmingCharacters(in: .whitespaces), !argument.isEmpty else {
            return nil
        }
        let tokens = argument.split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init)
        guard let path = tokens.first else { return nil }
        var spec = ImageSpec(path: path)
        var i = 1
        while i < tokens.count {
            switch tokens[i] {
            case "-p" where i + 1 < tokens.count:
                let parts = tokens[i + 1].split(separator: ",").compactMap { Double($0) }
                if parts.count == 2 { spec.x = parts[0]; spec.y = parts[1] }
                i += 2
            case "-s" where i + 1 < tokens.count:
                let parts = tokens[i + 1].lowercased().split(separator: "x").compactMap { Double($0) }
                if parts.count == 2 { spec.width = parts[0]; spec.height = parts[1] }
                i += 2
            case "-n":
                i += 1                                   // no-cache: accepted, ignored
            case "-f" where i + 1 < tokens.count:
                i += 2                                   // flush interval: accepted, ignored
            default:
                i += 1
            }
        }
        return spec
    }
}
