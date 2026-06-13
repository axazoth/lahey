// swift-tools-version: 5.9
// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import PackageDescription

// Lahey — a native macOS system monitor with Conky compatibility.
// (Conky is the puppet from Trailer Park Boys; Lahey is the park supervisor —
//  the one who watches over everything.) Name accepted in
//  docs/decisions/0003-project-name.md.

let package = Package(
    name: "Lahey",
    platforms: [
        // Modern AppKit baseline. Revisit once the minimum-OS decision is made
        // (see docs/decisions/). No compatibility layers (XQuartz/Rosetta) are
        // permitted — this builds and runs natively on Apple Silicon + Intel macOS.
        .macOS(.v13)
    ],
    products: [
        .executable(name: "lahey", targets: ["Lahey"]),
        // Throwaway benchmark artifact for ADR-0001 (fresh-Swift vs hybrid perf
        // gate). NOT part of the shipping app. See bench/README.md.
        .executable(name: "perf-spike", targets: ["PerfSpike"])
    ],
    dependencies: [
        // Lua will be added here when the config-compatibility decision lands
        // (drop-in conkyrc support implies an embedded Lua interpreter).
        // See docs/decisions/0002-config-compat.md.
    ],
    targets: [
        // System Lua (MIT), linked via pkg-config — a build dependency, exactly as
        // Conky requires it (`find_package(Lua REQUIRED)`). Install with `brew install lua`.
        .systemLibrary(
            name: "CLua",
            path: "Sources/CLua",
            // Generic name so 5.4/5.5 both resolve (Homebrew installs lua.pc);
            // the C shim absorbs the API differences between Lua versions.
            pkgConfig: "lua",
            providers: [.brew(["lua"])]
        ),
        .executableTarget(
            name: "Lahey",
            dependencies: ["CLua"],
            path: "Sources/Lahey",
            linkerSettings: [
                .linkedFramework("IOKit"),
                .linkedFramework("CoreAudio"),
                .linkedFramework("SystemConfiguration")
            ]
        ),
        .executableTarget(
            name: "PerfSpike",
            path: "Sources/PerfSpike"
        ),
        .testTarget(
            name: "LaheyTests",
            dependencies: ["Lahey"],
            path: "Tests/LaheyTests"
        )
    ]
)
