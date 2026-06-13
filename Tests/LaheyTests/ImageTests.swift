// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import XCTest
@testable import Lahey

/// `${image}` argument parsing (`../conky/src/content/imlib2.cc` scan_image).
final class ImageTests: XCTestCase {

    func testPathOnly() {
        XCTAssertEqual(ImageObject.parse("/tmp/pic.png"),
                       ImageSpec(path: "/tmp/pic.png"))
    }

    func testPositionAndSize() {
        let spec = ImageObject.parse("~/a.png -p 100,50 -s 32x48")
        XCTAssertEqual(spec, ImageSpec(path: "~/a.png", x: 100, y: 50, width: 32, height: 48))
    }

    func testSizeOnly() {
        let spec = ImageObject.parse("a.jpg -s 64x64")
        XCTAssertEqual(spec, ImageSpec(path: "a.jpg", x: nil, y: nil, width: 64, height: 64))
    }

    func testNoCacheAndFlushFlagsIgnored() {
        // -n takes no value; -f consumes its interval; neither affects the spec.
        let spec = ImageObject.parse("a.png -n -f 60 -p 1,2")
        XCTAssertEqual(spec, ImageSpec(path: "a.png", x: 1, y: 2, width: nil, height: nil))
    }

    func testEmptyArgumentIsText() {
        XCTAssertEqual(ImageObject().evaluate(ObjectContext(argument: nil)), .text(""))
        XCTAssertEqual(ImageObject().evaluate(ObjectContext(argument: "  ")), .text(""))
    }

    func testEmitsImageValue() {
        XCTAssertEqual(ImageObject().evaluate(ObjectContext(argument: "x.png -s 10x10")),
                       .image(ImageSpec(path: "x.png", width: 10, height: 10)))
    }

    func testRegisteredInStandardAndNoConsoleText() {
        XCTAssertNotNil(ObjectRegistry.standard().object(named: "image"))
        let out = renderPlainText(
            TextTemplate(source: "a${image /tmp/x.png -p 0,0}b").evaluate(registry: .standard()))
        XCTAssertEqual(out, "ab")   // images draw nothing in console mode
    }
}
