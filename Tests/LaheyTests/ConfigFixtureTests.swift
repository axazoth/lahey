// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import XCTest
@testable import Lahey

/// ADR-0002 "definition of done": real `conkyrc` files must parse and render
/// without crashing. Fixtures live next to this file; the upstream `conky.conf`
/// is also checked when the sibling `../conky` reference repo is present.
final class ConfigFixtureTests: XCTestCase {

    private var fixturesDir: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures")
    }

    /// Parse a config and render it a few ticks; return the first tick's text.
    private func renderConfig(_ source: String, ticks: Int = 3) -> String {
        let config = ConfigParser.parse(source)
        let engine = Engine(config: config)
        var first = ""
        for i in 0..<ticks {
            let text = renderPlainText(engine.tick())
            if i == 0 { first = text }
        }
        return first
    }

    func testKitchenSinkParsesAndRenders() throws {
        let url = fixturesDir.appendingPathComponent("kitchen-sink.conf")
        let source = try String(contentsOf: url, encoding: .utf8)
        let config = ConfigParser.parse(source)

        // Settings parsed.
        XCTAssertEqual(config.colors[0], Color(Double(0x88) / 255, Double(0xcc) / 255, Double(0xff) / 255))
        XCTAssertEqual(config.fontTemplates[0], "Menlo:size=12")
        XCTAssertEqual(config.templates[0], "\\1: \\2")
        XCTAssertNotNil(config.windowBackground)

        // Renders without crashing and produces the static branding + a template.
        let out = renderConfig(source)
        XCTAssertTrue(out.contains("Lahey"), "kitchen-sink should render its banner; got:\n\(out)")
        XCTAssertTrue(out.contains("Up:"), "template0 '\\1: \\2' should expand to 'Up: …'")
        XCTAssertFalse(out.contains("${"), "no unexpanded ${...} should remain; got:\n\(out)")
    }

    func testMinimalRenders() throws {
        let url = fixturesDir.appendingPathComponent("minimal.conf")
        let out = renderConfig(try String(contentsOf: url, encoding: .utf8))
        XCTAssertFalse(out.isEmpty)
        XCTAssertFalse(out.contains("${"))
    }

    /// All fixtures must survive parse + several ticks without throwing/crashing.
    func testAllFixturesRenderSafely() throws {
        let files = try FileManager.default.contentsOfDirectory(at: fixturesDir, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "conf" }
        XCTAssertFalse(files.isEmpty, "expected fixture .conf files")
        for file in files {
            let source = try String(contentsOf: file, encoding: .utf8)
            _ = renderConfig(source, ticks: 5)   // must not crash
        }
    }

    /// When the upstream reference repo is checked out alongside, its real
    /// `conky.conf` must parse and render natively without crashing.
    func testUpstreamConkyConfIfPresent() throws {
        let upstream = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("conky/data/conky.conf")
        guard FileManager.default.fileExists(atPath: upstream.path) else {
            throw XCTSkip("upstream conky.conf not present")
        }
        let source = try String(contentsOf: upstream, encoding: .utf8)
        let out = renderConfig(source, ticks: 3)
        XCTAssertFalse(out.isEmpty, "upstream conky.conf should render some text")
    }
}
