// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import AppKit

// Entry point. Runs as an accessory (agent) app: no Dock icon, no default menu
// bar — it lives on the desktop like Conky does.
//
// Usage: lahey [path/to/config] [--print]
//   - a non-flag argument is a config path to load (`.laheyrc` or `.conkyrc`);
//   - otherwise default locations are tried — Lahey's own first, then Conky's for
//     backwards compatibility — then the built-in demo;
//   - `--print` renders once to stdout and exits (like Conky's out_to_console).
//
// Config *content* is the conkyrc grammar either way; Lahey just prefers its own
// filenames (`.laheyrc`, `lahey.conf`) and falls back to Conky's (`.conkyrc`).

/// Load a config from a CLI path, else default locations, else the built-in demo.
/// Returns the config plus a stable *identity* (its absolute path, or "demo") used
/// to scope per-config persisted state — so running one instance per config keeps
/// each widget's saved window position independent.
func loadConfig() -> (config: Config, identity: String) {
    let pathArg = CommandLine.arguments.dropFirst().first { !$0.hasPrefix("-") }
    let candidates: [String]
    if let pathArg {
        candidates = [pathArg]
    } else {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        candidates = [
            // Preferred: Lahey's own config locations.
            "\(home)/.laheyrc",
            "\(home)/.config/lahey/lahey.conf",
            "\(home)/.lahey/lahey.conf",
            // Backwards compatibility: existing Conky configs.
            "\(home)/.conkyrc",
            "\(home)/.config/conky/conky.conf",
        ]
    }
    for path in candidates where FileManager.default.fileExists(atPath: path) {
        if let source = try? String(contentsOfFile: path, encoding: .utf8) {
            let identity = URL(fileURLWithPath: path).standardizedFileURL.path
            return (ConfigParser.parse(source), identity)
        }
    }
    if let pathArg {
        FileHandle.standardError.write(Data("lahey: could not read \(pathArg)\n".utf8))
        exit(1)
    }
    return (.demo, "demo")
}

/// Usage text for `--help`.
let usageText = """
Lahey \(LaheyVersion) — a native macOS port of Conky.

Usage: lahey [config] [options]

  config            path to a .laheyrc / .conkyrc config file. If omitted, the
                    default locations are tried (~/.laheyrc, …, ~/.conkyrc),
                    then a built-in demo.

Options:
  --print           render one frame to stdout and exit (console mode)
  --version, -v     print the version and exit
  --help, -h        print this help and exit
"""

if CommandLine.arguments.dropFirst().contains(where: { $0 == "--help" || $0 == "-h" }) {
    print(usageText)
    exit(0)
}
if CommandLine.arguments.dropFirst().contains(where: { $0 == "--version" || $0 == "-v" }) {
    print("lahey \(LaheyVersion)")
    exit(0)
}

let (config, identity) = loadConfig()

if CommandLine.arguments.contains("--print") {
    let engine = Engine(config: config)
    _ = engine.tick()        // prime the CPU delta
    usleep(250_000)
    print(renderPlainText(engine.tick()))
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate(config: config, identity: identity)
app.delegate = delegate
// Presence: a Dock icon makes it a normal app (.regular); otherwise it runs as a
// desktop agent (.accessory — no Dock icon). A menu-bar item is added separately
// by the delegate. The packaged app is LSUIElement, so .regular promotes it.
app.setActivationPolicy(config.showDockIcon ? .regular : .accessory)
app.run()
