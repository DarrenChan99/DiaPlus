// Dev tool: mockup of the DiaPlus downloads button + panel (specs/001-downloads-panel).
//   swift tools/mockups/downloads.swift design/ideas
// Writes <dir>/downloads-panel.png (2x). Sample file names are made up.
import AppKit
import UniformTypeIdentifiers

let out = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : ".")
try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

let W: CGFloat = 960, H: CGFloat = 560
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(W * 2), pixelsHigh: Int(H * 2), bitsPerSample: 8,
                           samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .calibratedRGB,
                           bytesPerRow: 0, bitsPerPixel: 0)!
rep.size = NSSize(width: W, height: H)
let cg = NSGraphicsContext(bitmapImageRep: rep)!.cgContext
cg.translateBy(x: 0, y: H); cg.scaleBy(x: 1, y: -1)          // top-left origin, y down
NSGraphicsContext.current = NSGraphicsContext(cgContext: cg, flipped: true)
NSApp?.appearance = NSAppearance(named: .darkAqua)

func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> NSColor { NSColor(srgbRed: r, green: g, blue: b, alpha: a) }
func white(_ a: CGFloat) -> NSColor { NSColor(white: 1, alpha: a) }
let accent = rgb(0.04, 0.52, 1.0)           // systemBlue, dark
let label = white(0.92), secondary = white(0.55), tertiary = white(0.32)

func font(_ s: CGFloat, _ w: NSFont.Weight = .regular) -> NSFont { .systemFont(ofSize: s, weight: w) }
func text(_ s: String, _ x: CGFloat, _ y: CGFloat, _ f: NSFont, _ c: NSColor, maxW: CGFloat = 1000) {
    let p = NSMutableParagraphStyle(); p.lineBreakMode = .byTruncatingMiddle
    (s as NSString).draw(in: NSRect(x: x, y: y, width: maxW, height: f.pointSize * 1.4),
                         withAttributes: [.font: f, .foregroundColor: c, .paragraphStyle: p])
}
func textW(_ s: String, _ f: NSFont) -> CGFloat { (s as NSString).size(withAttributes: [.font: f]).width }
func fill(_ r: NSRect, _ radius: CGFloat, _ c: NSColor) { c.setFill(); NSBezierPath(roundedRect: r, xRadius: radius, yRadius: radius).fill() }
func stroke(_ r: NSRect, _ radius: CGFloat, _ c: NSColor, _ w: CGFloat = 1) {
    c.setStroke(); let p = NSBezierPath(roundedRect: r, xRadius: radius, yRadius: radius); p.lineWidth = w; p.stroke()
}
func symbol(_ name: String, center: NSPoint, size: CGFloat, weight: NSFont.Weight = .medium, tint: NSColor) {
    guard let s = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
        .withSymbolConfiguration(.init(pointSize: size, weight: weight)) else { return }
    let t = NSImage(size: s.size, flipped: false) { d in s.draw(in: d); tint.set(); d.fill(using: .sourceAtop); return true }
    t.draw(in: NSRect(x: center.x - s.size.width / 2, y: center.y - s.size.height / 2, width: s.size.width, height: s.size.height),
           from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
}
func fileIcon(_ ext: String, _ r: NSRect, alpha: CGFloat = 1) {
    let icon = NSWorkspace.shared.icon(for: UTType(filenameExtension: ext) ?? .data)
    icon.draw(in: r, from: .zero, operation: .sourceOver, fraction: alpha, respectFlipped: true, hints: nil)
}
func arc(center c: NSPoint, radius: CGFloat, from: CGFloat, to: CGFloat, color: NSColor, width: CGFloat = 2) {
    // Angles in degrees, 0 = 12 o'clock, clockwise (y-down space).
    color.setStroke()
    let p = NSBezierPath()
    p.appendArc(withCenter: c, radius: radius, startAngle: from - 90, endAngle: to - 90, clockwise: false)
    p.lineWidth = width; p.lineCapStyle = .round; p.stroke()
}
func shadowed(_ blur: CGFloat, _ y: CGFloat, _ a: CGFloat, _ draw: () -> Void) {
    NSGraphicsContext.saveGraphicsState()
    let s = NSShadow(); s.shadowBlurRadius = blur; s.shadowOffset = NSSize(width: 0, height: -y); s.shadowColor = NSColor(white: 0, alpha: a); s.set()
    draw()
    NSGraphicsContext.restoreGraphicsState()
}

// Backdrop.
rgb(0.075, 0.075, 0.085).setFill(); NSRect(x: 0, y: 0, width: W, height: H).fill()
text("Downloads", 40, 34, font(20, .semibold), label)
text("Replaces Dia's downloads button in place. Native AppKit, system materials, SF Symbols.", 40, 62, font(12), secondary)

// MARK: Button states (left column)
text("BUTTON", 40, 116, font(10, .semibold), tertiary)
let states: [(String, String)] = [("Idle", ""), ("Hover", ""), ("Downloading", "40%"), ("Finished", "")]
for (i, (name, sub)) in states.enumerated() {
    let y = 140 + CGFloat(i) * 76
    let tile = NSRect(x: 40, y: y, width: 196, height: 60)
    fill(tile, 12, white(0.04)); stroke(tile.insetBy(dx: 0.5, dy: 0.5), 12, white(0.07))
    let c = NSPoint(x: 72, y: y + 30)
    switch i {
    case 1:
        fill(NSRect(x: c.x - 14, y: c.y - 14, width: 28, height: 28), 7, white(0.09))
        symbol("arrow.down.circle", center: c, size: 15, tint: label)
    case 2:
        arc(center: c, radius: 12, from: 0, to: 360, color: white(0.14))
        arc(center: c, radius: 12, from: 0, to: 144, color: accent)
        symbol("arrow.down", center: c, size: 10, weight: .semibold, tint: label)
    case 3:
        symbol("arrow.down.circle.fill", center: c, size: 15, tint: accent)
    default:
        symbol("arrow.down.circle", center: c, size: 15, tint: secondary)
    }
    text(name, 102, y + 14, font(13, .medium), label)
    let detail = [i == 0 ? "Same spot as Dia's" : "", "Instant highlight", "Progress ring", "Brief accent tint"][i]
    text(sub.isEmpty ? detail : "\(sub) · \(detail)", 102, y + 32, font(11), secondary)
}

// MARK: Panel
let px: CGFloat = 300, py: CGFloat = 132, pw: CGFloat = 340
let anchor = NSPoint(x: px + 36, y: 112)

// Trigger button above the panel (the popover grows from it).
fill(NSRect(x: anchor.x - 14, y: anchor.y - 14, width: 28, height: 28), 7, white(0.09))
arc(center: anchor, radius: 10, from: 0, to: 360, color: white(0.14))
arc(center: anchor, radius: 10, from: 0, to: 112, color: accent)
symbol("arrow.down", center: anchor, size: 9, weight: .semibold, tint: label)

struct Row { let name: String; let ext: String; let status: String; let kind: Int }   // 0 done, 1 progress, 2 missing
let rows = [
    Row(name: "bracket-v2.stl", ext: "stl", status: "120 of 512 MB", kind: 1),
    Row(name: "Q3-report.pdf", ext: "pdf", status: "2.4 MB · 4 min", kind: 0),
    Row(name: "design-review.key", ext: "key", status: "18.6 MB · 1 h", kind: 0),
    Row(name: "sensor-log-2026-12-12.csv", ext: "csv", status: "5.1 MB · Yesterday", kind: 0),
    Row(name: "onboarding-checklist.docx", ext: "docx", status: "Moved or deleted", kind: 2),
]
let rowH: CGFloat = 48, headerH: CGFloat = 40, footerH: CGFloat = 40
let ph = headerH + CGFloat(rows.count) * rowH + 8 + footerH
let panel = NSRect(x: px, y: py, width: pw, height: ph)

// Body + arrow as one path, with a soft deep shadow (bigger surface reads thicker).
let body = NSBezierPath(roundedRect: panel, xRadius: 12, yRadius: 12)
let arrow = NSBezierPath()
arrow.move(to: NSPoint(x: anchor.x - 9, y: py + 0.5)); arrow.line(to: NSPoint(x: anchor.x, y: py - 9)); arrow.line(to: NSPoint(x: anchor.x + 9, y: py + 0.5)); arrow.close()
body.append(arrow)
shadowed(30, 14, 0.55) { rgb(0.155, 0.155, 0.17).setFill(); body.fill() }
rgb(0.155, 0.155, 0.17).setFill(); body.fill()
white(0.10).setStroke(); body.lineWidth = 1; body.stroke()
// Bright top edge: light catching the material.
white(0.06).setFill(); NSRect(x: px + 12, y: py + 1, width: pw - 24, height: 1).fill()

text("Downloads", px + 16, py + 13, font(13, .semibold), label)
text("1 in progress", px + pw - 16 - textW("1 in progress", font(11)), py + 15, font(11), secondary)

for (i, r) in rows.enumerated() {
    let y = py + headerH + CGFloat(i) * rowH
    let hovered = i == 1
    if hovered { fill(NSRect(x: px + 6, y: y + 2, width: pw - 12, height: rowH - 4), 7, white(0.075)) }
    let dim: CGFloat = r.kind == 2 ? 0.42 : 1
    fileIcon(r.ext, NSRect(x: px + 14, y: y + 8, width: 32, height: 32), alpha: dim)
    let textX = px + 56, textMax = pw - 56 - (hovered ? 44 : 16)
    text(r.name, textX, y + 8, font(13, .medium), white(0.92 * dim), maxW: textMax)
    if r.kind == 1 {
        let bar = NSRect(x: textX, y: y + 31, width: 150, height: 4)
        fill(bar, 2, white(0.12))
        fill(NSRect(x: bar.minX, y: bar.minY, width: bar.width * 0.234, height: 4), 2, accent)
        text(r.status, bar.maxX + 10, y + 26, NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular), secondary)
    } else {
        text(r.status, textX, y + 27, NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular), r.kind == 2 ? white(0.55 * 0.8) : secondary, maxW: textMax)
    }
    if hovered {
        let b = NSRect(x: px + pw - 40, y: y + 12, width: 24, height: 24)
        fill(b, 6, white(0.08))
        symbol("magnifyingglass", center: NSPoint(x: b.midX, y: b.midY), size: 11, weight: .semibold, tint: label)
    }
}

// Footer.
let fy = py + headerH + CGFloat(rows.count) * rowH + 8
white(0.08).setFill(); NSRect(x: px, y: fy, width: pw, height: 1).fill()
text("Downloads folder", px + 16, fy + 12, font(12, .medium), accent)
text("Show all", px + pw - 16 - textW("Show all", font(12, .medium)), fy + 12, font(12, .medium), accent)

// Drag ghost coming off the hovered row (shows drag-out).
let ghostY = py + headerH + rowH + 6
NSGraphicsContext.saveGraphicsState()
shadowed(10, 4, 0.5) { fileIcon("pdf", NSRect(x: px + pw + 22, y: ghostY + 50, width: 34, height: 34), alpha: 0.85) }
NSGraphicsContext.restoreGraphicsState()
let dragPath = NSBezierPath()
dragPath.move(to: NSPoint(x: px + pw - 4, y: ghostY + 24)); dragPath.curve(to: NSPoint(x: px + pw + 26, y: ghostY + 60),
    controlPoint1: NSPoint(x: px + pw + 14, y: ghostY + 26), controlPoint2: NSPoint(x: px + pw + 18, y: ghostY + 48))
dragPath.lineWidth = 1; dragPath.setLineDash([3, 3], count: 2, phase: 0); white(0.25).setStroke(); dragPath.stroke()

// MARK: Notes (right column), sparse.
let nx: CGFloat = 728
text("DETAILS", nx, 116, font(10, .semibold), tertiary)
let notes: [(String, String)] = [
    ("Drag a file out", "DiaPlus's own drag session. Dia's click-blocking overlay is never created."),
    ("Live progress", "Bytes read from the .crdownload file once a second; no busy polling."),
    ("Hover to reveal", "Click opens the file. Magnifier shows it in Finder."),
    ("Honest states", "Moved or deleted files dim and can't be opened or dragged."),
    ("Keyboard", "↑ ↓ select · ↩ open · ⌘↩ reveal · esc close"),
]
for (i, (t, d)) in notes.enumerated() {
    let y = 140 + CGFloat(i) * 62
    text(t, nx, y, font(13, .medium), label)
    let p = NSMutableParagraphStyle(); p.lineSpacing = 2
    (d as NSString).draw(in: NSRect(x: nx, y: y + 20, width: 220, height: 40),
                         withAttributes: [.font: font(11), .foregroundColor: secondary, .paragraphStyle: p])
}

text("Mockup · specs/001-downloads-panel · sample file names", 40, H - 30, font(10), tertiary)

NSGraphicsContext.current = nil
let png = rep.representation(using: .png, properties: [:])!
try! png.write(to: out.appendingPathComponent("downloads-panel.png"))
print(out.appendingPathComponent("downloads-panel.png").path)
