// Dev tool: mockup of sidebar ideas for design/IDEAS.md (not shipping UI).
//   swift tools/mockups/ideas.swift design/ideas
// Writes <dir>/sidebar.png (2x): a generic sidebar with tab-age and sleeping badges,
// a hover quick-close, a per-group "Close all" and a space summary header.
import AppKit

let out = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : ".")
try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> NSColor { NSColor(srgbRed: r, green: g, blue: b, alpha: a) }
func white(_ w: CGFloat, _ a: CGFloat) -> NSColor { NSColor(white: w, alpha: a) }
let amber = rgb(0.96, 0.71, 0.24)

func text(_ s: String, _ p: NSPoint, size: CGFloat, weight: NSFont.Weight = .regular, color: NSColor = white(1, 0.88)) {
    s.draw(at: p, withAttributes: [.font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: color])
}
func width(_ s: String, size: CGFloat, weight: NSFont.Weight = .regular) -> CGFloat {
    s.size(withAttributes: [.font: NSFont.systemFont(ofSize: size, weight: weight)]).width
}
func round(_ r: NSRect, _ radius: CGFloat, _ c: NSColor) { c.setFill(); NSBezierPath(roundedRect: r, xRadius: radius, yRadius: radius).fill() }
func letter(_ l: String, _ r: NSRect, _ c: NSColor) {
    round(r, 4, c)
    let w = width(l, size: 10, weight: .bold)
    text(l, NSPoint(x: r.midX - w / 2, y: r.midY - 7), size: 10, weight: .bold, color: .white)
}
func symbol(_ name: String, _ r: NSRect, _ tint: NSColor, _ size: CGFloat = 11) {
    guard let s = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
        .withSymbolConfiguration(.init(pointSize: size, weight: .semibold)) else { return }
    let t = NSImage(size: s.size, flipped: false) { d in s.draw(in: d); tint.set(); d.fill(using: .sourceAtop); return true }
    t.draw(in: NSRect(x: r.midX - s.size.width / 2, y: r.midY - s.size.height / 2, width: s.size.width, height: s.size.height))
}
func pill(_ s: String, right: CGFloat, midY: CGFloat, fill: NSColor, ink: NSColor, size: CGFloat = 10) -> NSRect {
    let w = width(s, size: size, weight: .semibold) + 12
    let r = NSRect(x: right - w, y: midY - 8, width: w, height: 16)
    round(r, 8, fill)
    text(s, NSPoint(x: r.minX + 6, y: midY - size * 0.68), size: size, weight: .semibold, color: ink)
    return r
}
/// A note to the right of the sidebar, with a leader line to `y`.
func note(_ s: String, y: CGFloat, from x: CGFloat) {
    white(1, 0.35).setStroke()
    let p = NSBezierPath(); p.move(to: NSPoint(x: x, y: y)); p.line(to: NSPoint(x: 360, y: y)); p.lineWidth = 1
    p.setLineDash([3, 3], count: 2, phase: 0); p.stroke()
    round(NSRect(x: x - 3, y: y - 3, width: 6, height: 6), 3, amber)
    text(s, NSPoint(x: 370, y: y - 9), size: 13, weight: .medium, color: white(1, 0.8))
}

let size = NSSize(width: 900, height: 440)
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1800, pixelsHigh: 880, bitsPerSample: 8, samplesPerPixel: 4,
                           hasAlpha: true, isPlanar: false, colorSpaceName: .calibratedRGB, bytesPerRow: 0, bitsPerPixel: 0)!
rep.size = size
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

// Backdrop and sidebar.
rgb(0.07, 0.07, 0.08).setFill(); NSRect(origin: .zero, size: size).fill()
let side = NSRect(x: 12, y: 12, width: 300, height: size.height - 24)
round(side, 14, rgb(0.13, 0.13, 0.15))
white(1, 0.08).setStroke(); NSBezierPath(roundedRect: side.insetBy(dx: 0.5, dy: 0.5), xRadius: 14, yRadius: 14).stroke()

var y = side.maxY - 30
// Space summary header.
text("Robotics", NSPoint(x: 28, y: y - 6), size: 15, weight: .bold)
y -= 22
text("14 tabs · 3 not opened this week · 2 sleeping", NSPoint(x: 28, y: y - 4), size: 11, color: white(1, 0.5))
note("Space summary: tab count, stale and sleeping tabs", y: y + 6, from: 300)
y -= 26

// Pinned tiles.
let colors = [rgb(0.85, 0.30, 0.35), rgb(0.30, 0.60, 0.95), rgb(0.36, 0.47, 0.98), rgb(0.25, 0.25, 0.28)]
for (i, l) in ["M", "C", "P", "G"].enumerated() {
    let r = NSRect(x: 24 + CGFloat(i) * 70, y: y - 44, width: 64, height: 40)
    round(r, 9, white(1, 0.07))
    letter(l, NSRect(x: r.midX - 8, y: r.midY - 8, width: 16, height: 16), colors[i])
}
y -= 64

// Group header with Close all.
symbol("chevron.down", NSRect(x: 24, y: y - 10, width: 14, height: 14), white(1, 0.5), 9)
text("Research", NSPoint(x: 42, y: y - 10), size: 12, weight: .semibold, color: white(1, 0.6))
_ = pill("Close all", right: side.maxX - 14, midY: y - 3, fill: white(1, 0.12), ink: white(1, 0.85))
note("Per-group Close all (on hover)", y: y - 3, from: 300)
y -= 30

struct Row { let title: String; let l: String; let c: NSColor; let badge: String?; let sleeping: Bool; let hover: Bool }
let rows = [
    Row(title: "Gait controller notes", l: "D", c: rgb(0.20, 0.70, 0.55), badge: nil, sleeping: false, hover: false),
    Row(title: "Sprint 14 · Project board", l: "P", c: rgb(0.36, 0.47, 0.98), badge: "9d", sleeping: false, hover: false),
    Row(title: "Servo datasheet", l: "N", c: rgb(0.55, 0.40, 0.90), badge: nil, sleeping: true, hover: false),
    Row(title: "Kinematics, chapter 4", l: "D", c: rgb(0.20, 0.70, 0.55), badge: nil, sleeping: false, hover: true),
    Row(title: "Parts order", l: "E", c: rgb(0.95, 0.55, 0.25), badge: "3w", sleeping: true, hover: false),
]
for (i, r) in rows.enumerated() {
    let rr = NSRect(x: 20, y: y - 34, width: side.width - 16, height: 32)
    if r.hover { round(rr, 8, white(1, 0.09)) }
    letter(r.l, NSRect(x: 30, y: rr.midY - 8, width: 16, height: 16), r.c.withAlphaComponent(r.sleeping ? 0.5 : 1))
    text(r.title, NSPoint(x: 56, y: rr.midY - 9), size: 13, weight: .medium, color: white(1, r.sleeping ? 0.45 : 0.88))
    var right = rr.maxX - 10
    if r.hover {
        let x = NSRect(x: right - 20, y: rr.midY - 10, width: 20, height: 20)
        round(x, 5, white(1, 0.14)); symbol("xmark", x, .white, 9)
        right -= 26
        note("Quick close on hover, no need to select first", y: rr.midY, from: 300)
    }
    if r.sleeping {
        symbol("moon.zzz.fill", NSRect(x: right - 16, y: rr.midY - 8, width: 16, height: 16), white(1, 0.4), 10)
        right -= 22
        if i == 2 { note("Sleeping: Chromium discarded the tab to save memory", y: rr.midY, from: 300) }
    }
    if let b = r.badge {
        _ = pill(b, right: right, midY: rr.midY, fill: amber.withAlphaComponent(0.2), ink: amber)
        if i == 1 { note("Age badge: not opened in N days", y: rr.midY, from: 300) }
    }
    y -= 34
}
y -= 6
symbol("plus", NSRect(x: 30, y: y - 24, width: 16, height: 16), white(1, 0.45), 11)
text("New Tab", NSPoint(x: 56, y: y - 25), size: 13, color: white(1, 0.45))

text("Sidebar ideas: mockup only. See design/IDEAS.md for what can be hooked.", NSPoint(x: 370, y: 30), size: 11, color: white(1, 0.4))
NSGraphicsContext.restoreGraphicsState()
try! rep.representation(using: .png, properties: [:])!.write(to: out.appendingPathComponent("sidebar.png"))
print("wrote \(out.path)/sidebar.png")
