// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import Foundation

/// Evaluates a `conky.text` template into a flat list of render fragments by
/// substituting object references against the `ObjectRegistry`.
///
/// Supported grammar:
///   - literal text + newlines, `$$` → literal `$`,
///   - `${name args}` (with args) and bare `$name` (no args) object substitution,
///   - conditionals `${if_* args} … ${else} … ${endif}` with nesting,
///   - nested `${}` inside an argument (brace-matched).
///
/// Font/offset directives beyond the above are still TODO.
enum RenderFragment: Equatable {
    case text(String)
    case object(ObjectValue)
    case newline
}

struct TextTemplate {
    let source: String

    /// One conditional nesting level: whether its predicate was true, and whether
    /// we're currently in its `${else}` branch.
    private struct Frame { let truth: Bool; var inElse: Bool }

    /// Parse + evaluate the template for the current tick.
    func evaluate(registry: ObjectRegistry) -> [RenderFragment] {
        var out: [RenderFragment] = []
        var literal = ""
        var stack: [Frame] = []

        func emitting() -> Bool {
            stack.allSatisfy { $0.inElse ? !$0.truth : $0.truth }
        }
        func flushLiteral() {
            defer { literal = "" }
            guard !literal.isEmpty, emitting() else { return }
            let parts = literal.components(separatedBy: "\n")
            for (i, part) in parts.enumerated() {
                if !part.isEmpty { out.append(.text(part)) }
                if i < parts.count - 1 { out.append(.newline) }
            }
        }
        // Handle one token (`name` + optional `args`), shared by `${...}` and `$name`.
        func handle(_ name: String, _ args: String?) {
            switch name {
            case "else":
                if !stack.isEmpty { stack[stack.count - 1].inElse = true }
            case "endif":
                if !stack.isEmpty { stack.removeLast() }
            default:
                if let condition = registry.condition(named: name) {
                    let truth = emitting() && condition.test(argument: args, registry: registry)
                    stack.append(Frame(truth: truth, inElse: false))
                } else if emitting() {
                    if let object = registry.object(named: name) {
                        out.append(.object(object.evaluate(ObjectContext(argument: args))))
                    } else if let args {            // unknown — surface literally
                        out.append(.text("${\(name) \(args)}"))
                    } else {
                        out.append(.text("$\(name)"))
                    }
                }
            }
        }

        let chars = Array(source)
        var i = 0
        while i < chars.count {
            if chars[i] == "$", i + 1 < chars.count {
                if chars[i + 1] == "{", let close = indexOfClose(chars, from: i + 2) {
                    flushLiteral()
                    let (name, args) = splitNameArgs(String(chars[(i + 2)..<close]))
                    handle(name, args)
                    i = close + 1
                    continue
                }
                if chars[i + 1] == "$" {            // $$ → literal $
                    literal.append("$")
                    i += 2
                    continue
                }
                if isIdentifierStart(chars[i + 1]) { // bare $name
                    var j = i + 1
                    while j < chars.count, isIdentifierChar(chars[j]) { j += 1 }
                    flushLiteral()
                    handle(String(chars[(i + 1)..<j]), nil)
                    i = j
                    continue
                }
            }
            literal.append(chars[i])
            i += 1
        }
        flushLiteral()
        return out
    }

    private func isIdentifierStart(_ c: Character) -> Bool { c.isLetter || c == "_" }
    private func isIdentifierChar(_ c: Character) -> Bool { c.isLetter || c.isNumber || c == "_" }

    /// Index of the closing `}` that matches the `${` we just opened. Brace-matched
    /// so nested `${…}` inside the argument (e.g. `${if_empty ${mpd_title}}`) parse
    /// correctly. `start` is the index just past the opening `${`.
    private func indexOfClose(_ chars: [Character], from start: Int) -> Int? {
        var depth = 1
        var j = start
        while j < chars.count {
            if chars[j] == "$", j + 1 < chars.count, chars[j + 1] == "{" {
                depth += 1
                j += 2
                continue
            }
            if chars[j] == "}" {
                depth -= 1
                if depth == 0 { return j }
            }
            j += 1
        }
        return nil
    }

    /// Split `"time %H:%M"` into name `"time"` and argument `"%H:%M"`. The
    /// argument keeps its internal spacing (only the ends are trimmed).
    private func splitNameArgs(_ inner: String) -> (String, String?) {
        let trimmed = inner.trimmingCharacters(in: .whitespaces)
        guard let space = trimmed.firstIndex(where: { $0 == " " || $0 == "\t" }) else {
            return (trimmed, nil)
        }
        let name = String(trimmed[trimmed.startIndex..<space])
        let rest = trimmed[trimmed.index(after: space)...].trimmingCharacters(in: .whitespaces)
        return (name, rest.isEmpty ? nil : rest)
    }
}
