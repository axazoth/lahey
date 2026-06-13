// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import Foundation

/// `${templateN arg1 arg2 …}` — expand a conkyrc-defined template. The body
/// (config `templateN`) may contain `\1`…`\9` placeholders, which are replaced by
/// the invocation's whitespace-separated arguments; the expanded text is then
/// evaluated as conky.text. Faithful port of `handle_template` + `backslash_escape`
/// (`../conky/src/content/template.cc:44-162`).
///
/// Examples (from template.cc:107-114):
///   `template1 = "$\1\2"`              →  `${template1 node name}`  → `$nodename`
///   `template2 = "\1: ${fs_used \2}"`  →  `${template2 root /}`     → `root: …`
///
/// Like the other sub-template objects, the body is rendered through the registry
/// back-ref injected by `Engine` (the `ScrollObject` pattern). One limitation
/// vs. Conky: Conky expands templates as a *preprocessing* pass over the whole
/// text, so a template could open an `${if_*}` that closes later in the main
/// text; here each template renders as a self-contained unit.
final class TemplateObject: LaheyObject {
    static let name = "template"

    /// The template body from `config.templates[slot]`.
    let body: String
    weak var registry: ObjectRegistry?

    init(body: String) { self.body = body }

    func evaluate(_ context: ObjectContext) -> ObjectValue {
        guard !body.isEmpty else { return .text("") }
        let args = Self.splitArgs(context.argument)
        let expanded = Self.backslashExpand(body, args: args)
        return .text(renderSubtemplate(expanded, registry: registry))
    }

    /// Split an argument string on unescaped spaces (`handle_template`
    /// template.cc:128-152): a `\ ` keeps the space inside an argument; leading
    /// spaces are skipped; each resulting argument is then backslash-escaped with
    /// no template substitution (so `\\`→`\`, `\ `→space, `\n`→newline within it).
    static func splitArgs(_ argument: String?) -> [String] {
        guard let argument, !argument.isEmpty else { return [] }
        let chars = Array(argument)
        var args: [String] = []
        var token = ""
        var i = 0
        var started = false
        while i < chars.count {
            let c = chars[i]
            if c == "\\" && i + 1 < chars.count {
                token.append(c); token.append(chars[i + 1]); i += 2; started = true; continue
            }
            if c == " " {
                if started { args.append(token); token = ""; started = false }
            } else {
                token.append(c); started = true
            }
            i += 1
        }
        if started { args.append(token) }
        return args.map { backslashExpand($0, args: nil) }
    }

    /// Port of `backslash_escape` (template.cc:49-103). Handles `\\`→`\`,
    /// `\ `→space, `\n`→newline, and (when `args != nil`) `\N`→`args[N-1]`.
    /// An out-of-range `\N` drops the backslash and leaves the digits as text
    /// (mirroring the upstream `break`).
    static func backslashExpand(_ src: String, args: [String]?) -> String {
        let chars = Array(src)
        var out = ""
        var i = 0
        while i < chars.count {
            if chars[i] == "\\", i + 1 < chars.count {
                let next = chars[i + 1]
                switch next {
                case "\\": out.append("\\"); i += 2; continue
                case " ":  out.append(" ");  i += 2; continue
                case "n":  out.append("\n"); i += 2; continue
                default: break
                }
                if let args, next.isNumber {
                    // Read the full run of digits (template.cc uses %u%n).
                    var j = i + 1
                    while j < chars.count, chars[j].isNumber { j += 1 }
                    if let n = Int(String(chars[(i + 1)..<j])), n >= 1, n <= args.count {
                        out.append(args[n - 1])
                        i = j
                        continue
                    }
                    // Out of range: drop the backslash, keep the digits (the loop
                    // re-reads them as ordinary text).
                    i += 1
                    continue
                }
                // Unknown escape with no templates: drop the backslash.
                i += 1
                continue
            }
            out.append(chars[i])
            i += 1
        }
        return out
    }
}
