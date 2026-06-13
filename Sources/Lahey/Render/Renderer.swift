// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import AppKit

/// Collapse the flat fragment list into rendered text lines (split on `.newline`,
/// objects rendered for their text, style/align directives ignored). Shared by
/// `--print` / future `out_to_console`.
func renderLines(_ fragments: [RenderFragment]) -> [String] {
    var result: [String] = [""]
    for fragment in fragments {
        switch fragment {
        case let .text(string):
            result[result.count - 1] += string
        case let .object(value):
            result[result.count - 1] += renderText(for: value)
        case .newline:
            result.append("")
        }
    }
    return result
}

/// Plain-text rendering of fragments, newline-joined.
func renderPlainText(_ fragments: [RenderFragment]) -> String {
    renderLines(fragments).joined(separator: "\n")
}

/// Textual rendering of an object value (console mode). Style/align directives
/// produce no text; bars get an ASCII bar; graphs get a Unicode sparkline.
func renderText(for value: ObjectValue) -> String {
    switch value {
    case let .text(string): return string
    case let .bar(fraction): return asciiBar(fraction)
    case let .gauge(fraction): return String(format: "%.0f%%", fraction * 100)
    case let .graph(history): return sparkline(history)
    case .color, .outlineColor, .shadeColor: return ""
    case .font: return ""
    case .align: return ""
    case .offset, .goto, .voffset, .tab: return ""
    case .hr: return "────────────────"
    case .stippledHr: return "╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌╌"
    case .image: return ""              // images don't render in console mode
    case .none: return ""
    }
}

func asciiBar(_ fraction: Double) -> String {
    let width = 10
    let clamped = Swift.min(1, Swift.max(0, fraction))
    let filled = Int((clamped * Double(width)).rounded())
    return "[" + String(repeating: "#", count: filled)
        + String(repeating: "-", count: width - filled) + "]"
}

/// A Unicode block sparkline of the most recent samples (for console mode).
func sparkline(_ history: [Double], width: Int = 16) -> String {
    let blocks = Array("▁▂▃▄▅▆▇█")
    guard !history.isEmpty else { return "" }
    return String(history.suffix(width).map { value -> Character in
        let clamped = Swift.min(1, Swift.max(0, value))
        let index = Int((clamped * Double(blocks.count - 1)).rounded())
        return blocks[index]
    })
}

/// Map an engine `Color` to an sRGB `NSColor`.
func nsColor(_ color: Color) -> NSColor {
    NSColor(srgbRed: CGFloat(color.red), green: CGFloat(color.green),
            blue: CGFloat(color.blue), alpha: CGFloat(color.alpha))
}

/// Draws the engine's render fragments into the desktop window using native Core
/// Text + Core Graphics. Each line is laid out left-to-right as a mix of styled
/// text runs and inline graphics (bars/graphs/gauges), honoring `${color}` and
/// `${font}` (which carry across runs until changed/reset) and `${alignr}`/
/// `${alignc}` (a second pass repositions the post-align run within the widget
/// width). A line's height is its tallest run.
final class RenderView: NSView {
    var fragments: [RenderFragment] = [] {
        didSet { needsDisplay = true }
    }

    /// Color used before any `${color}` and after `${color}` resets.
    var defaultColor: NSColor = .white {
        didSet { needsDisplay = true }
    }

    private let font = NSFont.monospacedSystemFont(ofSize: 13, weight: .regular)
    /// Decoded images keyed by path (Conky caches likewise; `${image -n}` would
    /// bypass this, but NSImage decode is cheap so we always cache by path).
    private var imageCache: [String: NSImage] = [:]
    private func image(at path: String) -> NSImage? {
        if let cached = imageCache[path] { return cached }
        let expanded = (path as NSString).expandingTildeInPath
        guard let img = NSImage(contentsOfFile: expanded) else { return nil }
        imageCache[path] = img
        return img
    }
    /// Pixel size to draw `spec` at: explicit `-s WxH`, else the image's own size.
    private func drawSize(_ spec: ImageSpec, _ img: NSImage) -> NSSize {
        NSSize(width: spec.width.map { CGFloat($0) } ?? img.size.width,
               height: spec.height.map { CGFloat($0) } ?? img.size.height)
    }
    private let padding: CGFloat = 8
    // Bars and graphs share one width so that, laid out at a common left x (e.g. via
    // ${goto}), their right edges line up into a clean column.
    private let barWidth: CGFloat = 96
    private let graphWidth: CGFloat = 96
    private let elementGap: CGFloat = 4

    override var isFlipped: Bool { true } // top-left origin, like text layout

    private var lineHeight: CGFloat { font.ascender - font.descender + font.leading }
    private var barHeight: CGFloat { (font.ascender - font.descender) * 0.66 }
    private var graphHeight: CGFloat { (font.ascender - font.descender) * 0.9 }
    private var gaugeRadius: CGFloat { lineHeight - 5 }
    private var gaugeWidth: CGFloat { gaugeRadius * 2 + 6 }

    private enum Item {
        case text(NSAttributedString)
        case bar(fraction: Double, color: NSColor)
        case graph(history: [Double], color: NSColor)
        case gauge(fraction: Double, color: NSColor)
        case hr(thickness: CGFloat, color: NSColor)
        case stippledHr(thickness: CGFloat, space: CGFloat, width: CGFloat, color: NSColor)
        case image(NSImage, size: NSSize)
    }
    private struct Line { var items: [(x: CGFloat, item: Item)]; var width: CGFloat; var height: CGFloat }

    /// A run of items between alignment points. `align == nil` is the default
    /// (left) leading segment; `${alignr}`/`${alignc}` start new segments.
    private struct Segment {
        var align: AlignKind?
        var offset: CGFloat
        var items: [(relX: CGFloat, item: Item)] = []
        var width: CGFloat = 0
    }

    /// Two-pass layout: build per-line segments (pass 1), then position each
    /// segment absolutely within the widget width (pass 2, for alignment).
    private func placeLines() -> [Line] {
        var rawLines: [(segments: [Segment], height: CGFloat)] = []
        var segments: [Segment] = []
        var seg = Segment(align: nil, offset: 0)
        var current = defaultColor
        var currentFont = font
        var currentOutline: NSColor?
        var currentShade: NSColor?
        var lineMaxHeight = lineHeight

        func runHeight(_ f: NSFont) -> CGFloat { f.ascender - f.descender + f.leading }
        func startSegment(_ kind: AlignKind, _ offset: CGFloat) {
            segments.append(seg)
            seg = Segment(align: kind, offset: offset)
        }
        func endLine() {
            segments.append(seg)
            rawLines.append((segments, lineMaxHeight))
            segments = []
            seg = Segment(align: nil, offset: 0)
            lineMaxHeight = lineHeight
        }
        func addText(_ string: String) {
            guard !string.isEmpty else { return }
            var attrs: [NSAttributedString.Key: Any] = [.font: currentFont, .foregroundColor: current]
            if let shade = currentShade {
                let shadow = NSShadow()
                shadow.shadowColor = shade
                shadow.shadowOffset = NSSize(width: 1, height: -1)   // conky draws shade at +1,+1
                shadow.shadowBlurRadius = 0
                attrs[.shadow] = shadow
            }
            if let outline = currentOutline {
                // Negative stroke width = stroke (outline) AND fill (foreground).
                attrs[.strokeColor] = outline
                attrs[.strokeWidth] = -2.0
            }
            let attributed = NSAttributedString(string: string, attributes: attrs)
            seg.items.append((seg.width, .text(attributed)))
            seg.width += attributed.size().width
            lineMaxHeight = max(lineMaxHeight, runHeight(currentFont))
        }
        func addGraphic(_ item: Item, _ width: CGFloat) {
            seg.items.append((seg.width, item))
            seg.width += width + elementGap
        }

        for fragment in fragments {
            switch fragment {
            case let .text(string):
                addText(string)
            case .newline:
                endLine()
            case let .object(value):
                switch value {
                case let .color(color):
                    current = color.map(nsColor) ?? defaultColor
                case let .outlineColor(color):
                    currentOutline = color.map(nsColor)
                case let .shadeColor(color):
                    currentShade = color.map(nsColor)
                case let .font(spec):
                    currentFont = spec.map(resolveFont) ?? font
                case let .align(kind, offset):
                    startSegment(kind, CGFloat(offset))
                case let .bar(fraction):
                    addGraphic(.bar(fraction: fraction, color: current), barWidth)
                case let .graph(history):
                    addGraphic(.graph(history: history, color: current), graphWidth)
                case let .gauge(fraction):
                    addGraphic(.gauge(fraction: fraction, color: current), gaugeWidth)
                case let .offset(px):
                    seg.width += CGFloat(px)                       // horizontal gap
                case let .goto(px):
                    seg.width = CGFloat(px)                        // absolute x within segment
                case let .voffset(px):
                    lineMaxHeight = max(lineHeight, lineMaxHeight + CGFloat(px))
                case let .hr(height):
                    // full-width rule; doesn't advance the cursor
                    seg.items.append((seg.width, .hr(thickness: CGFloat(max(1, height)), color: current)))
                case let .tab(width, start):
                    // Advance to the next tab stop (specials.cc TAB: w = width -
                    // (cur - start) mod width). Cursor is segment-relative here.
                    let step = CGFloat(max(1, width))
                    let rel = seg.width - CGFloat(start)
                    var m = rel.truncatingRemainder(dividingBy: step)
                    if m < 0 { m += step }
                    seg.width += step - m
                case let .stippledHr(thickness, space, width):
                    // dashed rule; like .hr it doesn't advance the cursor
                    seg.items.append((seg.width, .stippledHr(
                        thickness: CGFloat(max(1, thickness)), space: CGFloat(max(1, space)),
                        width: CGFloat(max(0, width)), color: current)))
                case let .image(spec):
                    // Absolute (`-p x,y`) images are drawn by drawAbsoluteImages();
                    // inline images flow at the cursor like a graphic.
                    if spec.x == nil, spec.y == nil, let img = image(at: spec.path) {
                        let size = drawSize(spec, img)
                        addGraphic(.image(img, size: size), size.width)
                        lineMaxHeight = max(lineMaxHeight, size.height)
                    }
                default:
                    addText(renderText(for: value))
                }
            }
        }
        endLine()

        // Widget width = the widest line laid out purely left-to-right, so aligned
        // runs are positioned within a width that guarantees they don't overlap.
        let alignWidth = rawLines.map { $0.segments.reduce(0) { $0 + $1.width } }.max() ?? 0

        var lines: [Line] = []
        for (segs, height) in rawLines {
            var items: [(x: CGFloat, item: Item)] = []
            var leftCursor: CGFloat = 0
            var maxRight: CGFloat = 0
            for segment in segs {
                let start: CGFloat
                switch segment.align {
                case .none:
                    start = leftCursor
                    leftCursor += segment.width
                case .right?:
                    start = alignWidth - segment.offset - segment.width
                case .center?:
                    start = (alignWidth - segment.width) / 2 + segment.offset
                }
                for (relX, item) in segment.items { items.append((start + relX, item)) }
                maxRight = max(maxRight, start + segment.width)
            }
            lines.append(Line(items: items, width: maxRight, height: height))
        }
        return lines
    }

    /// Size needed to fit the current content (Conky grows its window to fit).
    func contentSize() -> NSSize {
        let lines = placeLines()
        let maxWidth = lines.map { $0.width }.max() ?? 0
        let totalHeight = lines.reduce(0) { $0 + $1.height }
        return NSSize(width: ceil(maxWidth) + padding * 2,
                      height: ceil(totalHeight) + padding * 2)
    }

    override func draw(_ dirtyRect: NSRect) {
        var y = padding
        for line in placeLines() {
            for (x, item) in line.items {
                switch item {
                case let .text(attributed):
                    attributed.draw(at: NSPoint(x: padding + x, y: y))
                case let .bar(fraction, color):
                    drawBar(fraction, color: color, at: NSPoint(x: padding + x, y: y))
                case let .graph(history, color):
                    drawGraph(history, color: color, at: NSPoint(x: padding + x, y: y))
                case let .gauge(fraction, color):
                    drawGauge(fraction, color: color, at: NSPoint(x: padding + x, y: y))
                case let .hr(thickness, color):
                    drawHr(thickness: thickness, color: color, lineTop: y, lineHeight: line.height)
                case let .stippledHr(thickness, space, width, color):
                    drawStippledHr(thickness: thickness, space: space, width: width,
                                   startX: padding + x, color: color, lineTop: y, lineHeight: line.height)
                case let .image(img, size):
                    img.draw(in: NSRect(x: padding + x, y: y, width: size.width, height: size.height))
                }
            }
            y += line.height
        }
        drawAbsoluteImages()
    }

    /// Draw `${image … -p x,y}` references at their absolute widget coordinates,
    /// independent of the text flow (Conky's positioned-image behaviour).
    private func drawAbsoluteImages() {
        for fragment in fragments {
            guard case let .object(.image(spec)) = fragment,
                  let px = spec.x, let py = spec.y, let img = image(at: spec.path) else { continue }
            let size = drawSize(spec, img)
            img.draw(in: NSRect(x: CGFloat(px), y: CGFloat(py), width: size.width, height: size.height))
        }
    }

    /// A horizontal rule spanning the widget width, vertically centered in its line.
    private func drawHr(thickness: CGFloat, color: NSColor, lineTop: CGFloat, lineHeight: CGFloat) {
        let yMid = lineTop + lineHeight / 2
        color.setStroke()
        let path = NSBezierPath()
        path.move(to: NSPoint(x: padding, y: yMid))
        path.line(to: NSPoint(x: max(padding, bounds.width - padding), y: yMid))
        path.lineWidth = thickness
        path.stroke()
    }

    /// A dashed horizontal rule starting at `startX`, vertically centered in its
    /// line. `width <= 0` means span to the right edge (matching `${hr}`); `space`
    /// is the dash period (specials.cc STIPPLED_HR uses it as the dash length).
    private func drawStippledHr(thickness: CGFloat, space: CGFloat, width: CGFloat,
                                startX: CGFloat, color: NSColor, lineTop: CGFloat, lineHeight: CGFloat) {
        let yMid = lineTop + lineHeight / 2
        let rightEdge = max(startX, bounds.width - padding)
        let endX = width > 0 ? min(rightEdge, startX + width) : rightEdge
        color.setStroke()
        let path = NSBezierPath()
        path.move(to: NSPoint(x: startX, y: yMid))
        path.line(to: NSPoint(x: endX, y: yMid))
        path.lineWidth = thickness
        path.setLineDash([space, space], count: 2, phase: 0)
        path.stroke()
    }

    /// Resolve a `${font}` spec to an `NSFont`, falling back to the base font's
    /// descriptor (resized) when the family is unknown, then applying bold/italic.
    private func resolveFont(_ spec: FontSpec) -> NSFont {
        let size = spec.size.map { CGFloat($0) } ?? font.pointSize
        var resolved: NSFont
        if let family = spec.family,
           let named = NSFont(name: family, size: size)
               ?? NSFontManager.shared.font(withFamily: family, traits: [], weight: 5, size: size) {
            resolved = named
        } else {
            resolved = NSFont(descriptor: font.fontDescriptor, size: size) ?? font
        }
        var traits: NSFontTraitMask = []
        if spec.bold { traits.insert(.boldFontMask) }
        if spec.italic { traits.insert(.italicFontMask) }
        if !traits.isEmpty {
            resolved = NSFontManager.shared.convert(resolved, toHaveTrait: traits)
        }
        return resolved
    }

    private func drawBar(_ fraction: Double, color: NSColor, at point: NSPoint) {
        let clamped = CGFloat(Swift.min(1, Swift.max(0, fraction)))
        let inset = (lineHeight - barHeight) / 2
        let frame = NSRect(x: point.x, y: point.y + inset, width: barWidth, height: barHeight)
        color.setStroke()
        let border = NSBezierPath(rect: frame)
        border.lineWidth = 1
        border.stroke()
        let fill = NSRect(x: frame.minX + 1.5, y: frame.minY + 1.5,
                          width: (frame.width - 3) * clamped, height: frame.height - 3)
        color.setFill()
        NSBezierPath(rect: fill).fill()
    }

    /// A filled-area sparkline: samples map left→right across the width, value 0→1
    /// bottom→top (y is flipped, so value 0 sits at the larger y).
    private func drawGraph(_ history: [Double], color: NSColor, at point: NSPoint) {
        let inset = (lineHeight - graphHeight) / 2
        let frame = NSRect(x: point.x, y: point.y + inset, width: graphWidth, height: graphHeight)
        color.withAlphaComponent(0.35).setStroke()
        let border = NSBezierPath(rect: frame)
        border.lineWidth = 1
        border.stroke()
        guard history.count >= 2 else { return }

        func pointFor(_ index: Int, _ value: Double) -> NSPoint {
            let clamped = CGFloat(Swift.min(1, Swift.max(0, value)))
            let x = frame.minX + frame.width * CGFloat(index) / CGFloat(history.count - 1)
            return NSPoint(x: x, y: frame.maxY - clamped * frame.height)
        }

        let area = NSBezierPath()
        area.move(to: NSPoint(x: frame.minX, y: frame.maxY))
        for (index, value) in history.enumerated() { area.line(to: pointFor(index, value)) }
        area.line(to: NSPoint(x: frame.maxX, y: frame.maxY))
        area.close()
        color.withAlphaComponent(0.30).setFill()
        area.fill()

        let line = NSBezierPath()
        for (index, value) in history.enumerated() {
            let p = pointFor(index, value)
            if index == 0 { line.move(to: p) } else { line.line(to: p) }
        }
        line.lineWidth = 1
        color.setStroke()
        line.stroke()
    }

    /// A semicircular dial (speedometer) with a needle: fraction 0 points left,
    /// 0.5 straight up, 1 right. Drawn in flipped coords (up = smaller y).
    private func drawGauge(_ fraction: Double, color: NSColor, at point: NSPoint) {
        let value = Swift.min(1, Swift.max(0, fraction))
        let radius = gaugeRadius
        let cx = point.x + gaugeWidth / 2
        let cy = point.y + lineHeight - 2
        let steps = 24

        let arc = NSBezierPath()
        for i in 0...steps {
            let angle = Double.pi * Double(i) / Double(steps)   // 0 (right) … π (left)
            let p = NSPoint(x: cx + radius * CGFloat(cos(angle)),
                            y: cy - radius * CGFloat(sin(angle)))
            if i == 0 { arc.move(to: p) } else { arc.line(to: p) }
        }
        color.withAlphaComponent(0.5).setStroke()
        arc.lineWidth = 1
        arc.stroke()

        let needleAngle = Double.pi * (1 - value)
        let tip = NSPoint(x: cx + radius * CGFloat(cos(needleAngle)),
                          y: cy - radius * CGFloat(sin(needleAngle)))
        let needle = NSBezierPath()
        needle.move(to: NSPoint(x: cx, y: cy))
        needle.line(to: tip)
        needle.lineWidth = 1.5
        color.setStroke()
        needle.stroke()
    }
}
