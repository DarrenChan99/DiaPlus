// Dev tool: mockups of the DiaPlus timer and lock-in footer buttons.
//   swift tools/mockups/focus.swift design/ideas
// Writes sidebar-footer.png, timer-panel.png, lockin-panel.png (2x). Names and tabs are made up.
import AppKit

let out = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : ".")
try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
NSApp?.appearance = NSAppearance(named: .darkAqua)

func render(_ name: String, _ W: CGFloat, _ H: CGFloat, _ draw: () -> Void) {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(W * 2), pixelsHigh: Int(H * 2), bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .calibratedRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = NSSize(width: W, height: H)
    let cg = NSGraphicsContext(bitmapImageRep: rep)!.cgContext
    cg.translateBy(x: 0, y: H); cg.scaleBy(x: 1, y: -1)
    NSGraphicsContext.current = NSGraphicsContext(cgContext: cg, flipped: true)
    rgb(0.075, 0.075, 0.085).setFill(); NSRect(x: 0, y: 0, width: W, height: H).fill()
    draw()
    NSGraphicsContext.current = nil
    let url = out.appendingPathComponent(name)
    try! rep.representation(using: .png, properties: [:])!.write(to: url)
    print(url.path)
}

func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> NSColor { NSColor(srgbRed: r, green: g, blue: b, alpha: a) }
func white(_ a: CGFloat) -> NSColor { NSColor(white: 1, alpha: a) }
let orange = rgb(1.0, 0.62, 0.04)            // timers (Clock)
let crimson = rgb(0.90, 0.26, 0.36)          // lock-in: "stop", without systemRed's alarm
let royal = rgb(0.25, 0.38, 0.98)            // the alternative considered
let label = white(0.92), secondary = white(0.55), tertiary = white(0.32)
let panelFill = rgb(0.155, 0.155, 0.17), sidebarFill = rgb(0.105, 0.105, 0.115)

func font(_ s: CGFloat, _ w: NSFont.Weight = .regular) -> NSFont { .systemFont(ofSize: s, weight: w) }
func mono(_ s: CGFloat, _ w: NSFont.Weight = .regular) -> NSFont { .monospacedDigitSystemFont(ofSize: s, weight: w) }
func text(_ s: String, _ x: CGFloat, _ y: CGFloat, _ f: NSFont, _ c: NSColor, maxW: CGFloat = 1000) {
    let p = NSMutableParagraphStyle(); p.lineBreakMode = .byTruncatingTail
    (s as NSString).draw(in: NSRect(x: x, y: y, width: maxW, height: f.pointSize * 1.4),
                         withAttributes: [.font: f, .foregroundColor: c, .paragraphStyle: p])
}
func textW(_ s: String, _ f: NSFont) -> CGFloat { (s as NSString).size(withAttributes: [.font: f]).width }
func rtext(_ s: String, _ right: CGFloat, _ y: CGFloat, _ f: NSFont, _ c: NSColor) { text(s, right - textW(s, f), y, f, c) }
func ctext(_ s: String, _ cx: CGFloat, _ y: CGFloat, _ f: NSFont, _ c: NSColor) { text(s, cx - textW(s, f) / 2, y, f, c) }
func para(_ s: String, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ f: NSFont, _ c: NSColor) {
    let p = NSMutableParagraphStyle(); p.lineSpacing = 2
    (s as NSString).draw(in: NSRect(x: x, y: y, width: w, height: 80), withAttributes: [.font: f, .foregroundColor: c, .paragraphStyle: p])
}
func fill(_ r: NSRect, _ radius: CGFloat, _ c: NSColor) { c.setFill(); NSBezierPath(roundedRect: r, xRadius: radius, yRadius: radius).fill() }
func stroke(_ r: NSRect, _ radius: CGFloat, _ c: NSColor, _ w: CGFloat = 1) {
    c.setStroke(); let p = NSBezierPath(roundedRect: r, xRadius: radius, yRadius: radius); p.lineWidth = w; p.stroke()
}
func symbol(_ name: String, center: NSPoint, size: CGFloat, weight: NSFont.Weight = .medium, tint: NSColor) {
    guard let s = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
        .withSymbolConfiguration(.init(pointSize: size, weight: weight)) else { print("missing symbol \(name)"); return }
    let t = NSImage(size: s.size, flipped: false) { d in s.draw(in: d); tint.set(); d.fill(using: .sourceAtop); return true }
    t.draw(in: NSRect(x: center.x - s.size.width / 2, y: center.y - s.size.height / 2, width: s.size.width, height: s.size.height),
           from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
}
func arc(center c: NSPoint, radius: CGFloat, from: CGFloat, to: CGFloat, color: NSColor, width: CGFloat = 2) {
    color.setStroke()
    let p = NSBezierPath()
    p.appendArc(withCenter: c, radius: radius, startAngle: from - 90, endAngle: to - 90, clockwise: false)
    p.lineWidth = width; p.lineCapStyle = .round; p.stroke()
}
func ring(_ c: NSPoint, _ r: CGFloat, _ fraction: CGFloat, _ color: NSColor, width: CGFloat = 2) {
    arc(center: c, radius: r, from: 0, to: 360, color: color.withAlphaComponent(0.2), width: width)
    arc(center: c, radius: r, from: 0, to: 360 * fraction, color: color, width: width)
}
func shadowed(_ blur: CGFloat, _ y: CGFloat, _ a: CGFloat, _ draw: () -> Void) {
    NSGraphicsContext.saveGraphicsState()
    let s = NSShadow(); s.shadowBlurRadius = blur; s.shadowOffset = NSSize(width: 0, height: -y); s.shadowColor = NSColor(white: 0, alpha: a); s.set()
    draw()
    NSGraphicsContext.restoreGraphicsState()
}
func favicon(_ letter: String, _ color: NSColor, _ cx: CGFloat, _ cy: CGFloat, size: CGFloat = 16, alpha: CGFloat = 1) {
    fill(NSRect(x: cx - size / 2, y: cy - size / 2, width: size, height: size), size / 4, color.withAlphaComponent(alpha))
    ctext(letter, cx, cy - size * 0.36, font(size * 0.62, .bold), white(alpha))
}
func toggle(_ x: CGFloat, _ y: CGFloat, on: Bool, _ tint: NSColor) {
    fill(NSRect(x: x, y: y, width: 30, height: 18), 9, on ? tint : white(0.16))
    fill(NSRect(x: on ? x + 14 : x + 2, y: y + 2, width: 14, height: 14), 7, white(0.95))
}
func header(_ title: String, _ sub: String) {
    text(title, 40, 34, font(20, .semibold), label)
    text(sub, 40, 62, font(12), secondary)
}
func notes(_ x: CGFloat, _ y: CGFloat, _ items: [(String, String)], width: CGFloat = 230, step: CGFloat = 64) {
    text("DETAILS", x, y - 24, font(10, .semibold), tertiary)
    for (i, (t, d)) in items.enumerated() {
        let yy = y + CGFloat(i) * step
        text(t, x, yy, font(13, .medium), label)
        para(d, x, yy + 20, width, font(11), secondary)
    }
}
func popover(_ r: NSRect, arrowX: CGFloat) {
    let body = NSBezierPath(roundedRect: r, xRadius: 12, yRadius: 12)
    let a = NSBezierPath()
    a.move(to: NSPoint(x: arrowX - 9, y: r.maxY - 0.5)); a.line(to: NSPoint(x: arrowX, y: r.maxY + 9)); a.line(to: NSPoint(x: arrowX + 9, y: r.maxY - 0.5)); a.close()
    body.append(a)
    shadowed(30, 14, 0.55) { panelFill.setFill(); body.fill() }
    panelFill.setFill(); body.fill()
    white(0.10).setStroke(); body.lineWidth = 1; body.stroke()
    white(0.06).setFill(); NSRect(x: r.minX + 12, y: r.minY + 1, width: r.width - 24, height: 1).fill()
}
func footerButton(_ c: NSPoint, _ name: String, tint: NSColor, bg: NSColor? = nil) {
    if let bg { fill(NSRect(x: c.x - 14, y: c.y - 14, width: 28, height: 28), 7, bg) }
    symbol(name, center: c, size: 14, tint: tint)
}
func circleButton(_ c: NSPoint, _ name: String, fillC: NSColor, tint: NSColor, r: CGFloat = 12, size: CGFloat = 10) {
    fill(NSRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2), r, fillC)
    symbol(name, center: c, size: size, weight: .semibold, tint: tint)
}

// MARK: - Sidebar

enum FooterState { case rest, shelf, tucked }
struct Tab { let l: String; let t: String; let c: NSColor }
let research = [Tab(l: "D", t: "Gait controller notes", c: rgb(0.2, 0.65, 0.4)), Tab(l: "P", t: "Sprint 14 · board", c: rgb(0.3, 0.4, 0.95)),
                Tab(l: "N", t: "Servo datasheet", c: rgb(0.4, 0.3, 0.7))]
let social = [Tab(l: "X", t: "Home / X", c: rgb(0.25, 0.25, 0.27)), Tab(l: "Y", t: "YouTube", c: rgb(0.85, 0.2, 0.2))]
let inbox = [Tab(l: "R", t: "r/robotics", c: rgb(0.95, 0.35, 0.1)), Tab(l: "W", t: "Weather", c: rgb(0.2, 0.5, 0.9))]
// Pinned: (letter, color, locked during lock-in, unread badge)
let pinned: [(String, NSColor, Bool, String?)] = [("M", rgb(0.8, 0.25, 0.25), true, nil), ("S", rgb(0.45, 0.2, 0.5), true, "3"),
                                                   ("C", rgb(0.25, 0.5, 0.95), false, nil), ("G", rgb(0.3, 0.3, 0.32), false, nil)]

func pinnedRow(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, live: Bool) {
    let tw = (w - 20 - 18) / 4
    for (i, p) in pinned.enumerated() {
        let r = NSRect(x: x + 10 + CGFloat(i) * (tw + 6), y: y, width: tw, height: 34)
        let locked = live && p.2
        fill(r, 8, white(locked ? 0.03 : 0.06))
        favicon(p.0, locked ? white(0.28) : p.1, r.midX, r.midY, alpha: locked ? 0.5 : 1)
        if let b = p.3 {   // notifications still come through: badge stays, neutral
            let bc = NSPoint(x: r.midX + 10, y: r.midY - 9)
            fill(NSRect(x: bc.x - 6, y: bc.y - 6, width: 12, height: 12), 6, locked ? white(0.55) : rgb(0.95, 0.25, 0.25))
            ctext(b, bc.x, bc.y - 6, font(8, .bold), locked ? rgb(0.1, 0.1, 0.1) : white(1))
        }
    }
}

func tabRows(_ x: CGFloat, _ y: inout CGFloat, _ w: CGFloat, _ name: String, _ tabs: [Tab], selected: Int? = nil) {
    symbol("chevron.down", center: NSPoint(x: x + 20, y: y + 10), size: 8, weight: .semibold, tint: tertiary)
    text(name, x + 30, y + 2, font(11, .semibold), secondary)
    y += 24
    for (i, tab) in tabs.enumerated() {
        if i == selected { fill(NSRect(x: x + 8, y: y, width: w - 16, height: 28), 7, white(0.08)) }
        favicon(tab.l, tab.c, x + 26, y + 14)
        text(tab.t, x + 44, y + 5, font(13), label, maxW: w - 60)
        y += 30
    }
    y += 6
}

func sidebar(_ x: CGFloat, _ y: CGFloat, _ state: FooterState, pillOverride: (() -> Void)? = nil) {
    let w: CGFloat = 200, h: CGFloat = 500
    let r = NSRect(x: x, y: y, width: w, height: h)
    fill(r, 12, sidebarFill); stroke(r.insetBy(dx: 0.5, dy: 0.5), 12, white(0.07))
    let live = state != .rest

    for (i, s) in ["sidebar.left", "chevron.left", "chevron.right", "arrow.clockwise"].enumerated() {
        symbol(s, center: NSPoint(x: x + 22 + CGFloat(i) * 28, y: y + 26), size: 12, tint: secondary)
    }
    symbol("arrow.down.circle", center: NSPoint(x: x + w - 24, y: y + 26), size: 14, tint: secondary)
    fill(NSRect(x: x + 10, y: y + 48, width: w - 20, height: 28), 8, white(0.06))
    ctext("notion.so", x + w / 2, y + 54, font(12), secondary)
    pinnedRow(x, y + 86, w, live: live)

    var ty = y + 132
    tabRows(x, &ty, w, "Research", research, selected: 0)
    if live {
        // Locked tabs are moved into one collapsed group; they go back when lock-in ends.
        symbol("chevron.right", center: NSPoint(x: x + 20, y: ty + 10), size: 8, weight: .semibold, tint: tertiary)
        symbol("lock.fill", center: NSPoint(x: x + 36, y: ty + 10), size: 9, tint: state == .shelf ? crimson.withAlphaComponent(0.85) : tertiary)
        text("Locked", x + 46, ty + 2, font(11, .semibold), tertiary)
        rtext("4", x + w - 18, ty + 2, mono(11, .medium), tertiary)
    } else {
        tabRows(x, &ty, w, "Social", social)
        tabRows(x, &ty, w, "Reading", inbox)
    }

    let fy = y + h - 44
    if state == .shelf {
        let rows: [(String, String, String, NSColor, CGFloat?)] = [
            ("lock.fill", "Thesis draft", "41:12", crimson, 0.18),
            ("timer", "Tea", "3:42", orange, 0.26),
            ("stopwatch", "Standup", "12:07", orange, nil),
        ]
        let sh = NSRect(x: x + 8, y: fy - CGFloat(rows.count) * 28 - 10, width: w - 16, height: CGFloat(rows.count) * 28 + 4)
        fill(sh, 10, white(0.045))
        for (i, row) in rows.enumerated() {
            let ry = sh.minY + 2 + CGFloat(i) * 28
            let c = NSPoint(x: sh.minX + 16, y: ry + 14)
            if let f = row.4 { ring(c, 7, 1 - f, row.3) } else { symbol(row.0, center: c, size: 11, tint: row.3) }
            text(row.1, sh.minX + 32, ry + 6, font(12, .medium), label, maxW: 90)
            rtext(row.2, sh.maxX - 10, ry + 5, mono(13, .medium), label)
        }
    }

    let cy = fy + 22
    for i in 0..<3 {
        fill(NSRect(x: x + w / 2 - 15 + CGFloat(i) * 12, y: cy - 3, width: 6, height: 6), 3, i == 1 ? white(0.7) : white(0.25))
    }
    switch state {
    case .rest:
        footerButton(NSPoint(x: x + 24, y: cy), "timer", tint: secondary)
        footerButton(NSPoint(x: x + w - 24, y: cy), "lock", tint: secondary)
    case .shelf:
        footerButton(NSPoint(x: x + 24, y: cy), "timer", tint: orange)
        footerButton(NSPoint(x: x + w - 24, y: cy), "lock.fill", tint: crimson, bg: crimson.withAlphaComponent(0.16))
    case .tucked:
        // Calm: tucked means monochrome. Color comes back only for the done moment.
        let cap = NSRect(x: x + 10, y: cy - 13, width: 64, height: 26)
        fill(cap, 13, white(0.06))
        ring(NSPoint(x: cap.minX + 14, y: cy), 6, 0.74, white(0.6))
        text("3:42", cap.minX + 26, cy - 8, mono(12, .medium), secondary)
        let lock = NSRect(x: x + w - 74, y: cy - 13, width: 64, height: 26)
        fill(lock, 13, white(0.06))
        symbol("lock.fill", center: NSPoint(x: lock.minX + 14, y: cy), size: 10, tint: secondary)
        text("41:12", lock.minX + 24, cy - 8, mono(12, .medium), secondary)
    }
}

render("sidebar-footer.png", 1120, 700) {
    header("Timer and lock-in", "Two footer buttons. Timer replaces the morning brief; lock-in replaces the Recent tabs arrow.")
    let cols: [(FooterState, String, String)] = [
        (.rest, "At rest", "Nothing running. Two quiet glyphs, same weight as Dia's own."),
        (.shelf, "Running · shown", "“Now” shelf above the footer. Locked tabs fold into one group."),
        (.tucked, "Running · tucked", "Shelf hidden. Buttons show live time, in monochrome."),
    ]
    for (i, (s, t, d)) in cols.enumerated() {
        let x = 40 + CGFloat(i) * 240
        text(t.uppercased(), x, 104, font(10, .semibold), tertiary)
        sidebar(x, 126, s)
        para(d, x, 638, 210, font(11), secondary)
    }
    notes(800, 150, [
        ("Color is an event, not a state", "Orange (time) and crimson (lock-in) appear only while something runs and is shown. Tucked or idle, it all goes back to gray."),
        ("Locked tabs leave", "They fold into one collapsed Locked group and return to their own groups when you finish."),
        ("Pinned tabs go gray", "Locked pinned tabs desaturate in place, so nothing shifts. Slack's badge stays because its notifications are allowed."),
        ("Shown or tucked", "Switch in the timer panel. Tucked keeps the live time in the buttons."),
        ("Header vs. footer", "The header keeps page tools (downloads). The footer holds modes."),
    ], width: 250, step: 84)
}

// MARK: - Timer panel

render("timer-panel.png", 1260, 640) {
    header("Timer", "Countdowns and stopwatches. Say a length or a clock time; suggested amounts, no setup.")
    let px: CGFloat = 60, pw: CGFloat = 320, ph: CGFloat = 384, py: CGFloat = 112
    let btn = NSPoint(x: px + 24, y: py + ph + 32)
    popover(NSRect(x: px, y: py, width: pw, height: ph), arrowX: btn.x)
    footerButton(btn, "timer", tint: orange, bg: white(0.09))

    // Field, empty: the placeholder teaches the syntax.
    let field = NSRect(x: px + 12, y: py + 14, width: pw - 24, height: 34)
    fill(field, 9, white(0.06))
    symbol("plus", center: NSPoint(x: field.minX + 16, y: field.midY), size: 11, weight: .semibold, tint: tertiary)
    text("4pm tmrw", field.minX + 30, field.minY + 8, font(13), label)
    rtext("Tomorrow, 4:00 PM", field.maxX - 12, field.minY + 9, font(11, .medium), orange)

    var cx = px + 12
    for chip in ["5m", "15m", "25m", "1h", "sw"] {
        let isSW = chip == "sw"
        let w = isSW ? 34 : textW(chip, font(12, .medium)) + 20
        let r = NSRect(x: cx, y: py + 58, width: w, height: 24)
        fill(r, 12, white(0.07))
        if isSW { symbol("stopwatch", center: NSPoint(x: r.midX, y: r.midY), size: 11, tint: secondary) }
        else { text(chip, r.minX + 10, r.minY + 5, font(12, .medium), label) }
        cx += w + 6
    }

    struct R { let kind: Int; let name: String; let time: String; let sub: String; let frac: CGFloat }
    let rows = [
        R(kind: 0, name: "", time: "3:42", sub: "Tea · 5 min · ends 3:18 PM", frac: 0.74),
        R(kind: 0, name: "", time: "1:41:56", sub: "Until 5:00 PM", frac: 0.35),
        R(kind: 1, name: "", time: "12:07.4", sub: "Stopwatch · 2 laps", frac: 0),
        R(kind: 3, name: "", time: "0:00", sub: "25 min · done 2 min ago", frac: 0),
    ]
    let rowH: CGFloat = 58
    var y = py + 96
    for (i, r) in rows.enumerated() {
        let row = NSRect(x: px + 6, y: y, width: pw - 12, height: rowH - 4)
        if r.kind == 3 { fill(row, 9, orange.withAlphaComponent(0.12)) } else if i == 0 { fill(row, 9, white(0.07)) }
        let c = NSPoint(x: px + 32, y: y + rowH / 2 - 2)
        switch r.kind {
        case 0: ring(c, 14, r.frac, orange, width: 3)
        case 1: symbol("stopwatch", center: c, size: 17, tint: orange)
        case 2: ring(c, 14, r.frac, white(0.45), width: 3)
        default: symbol("checkmark.circle.fill", center: c, size: 22, tint: orange)
        }
        text(r.time, px + 56, y + 6, mono(20, .medium), r.kind == 2 ? secondary : label)
        text(r.sub, px + 56, y + 32, font(11), secondary, maxW: 170)
        let right = px + pw - 18
        switch r.kind {
        case 3:
            let plus = NSRect(x: right - 74, y: c.y - 12, width: 40, height: 24)
            fill(plus, 12, white(0.08)); ctext("+1", plus.midX, plus.minY + 5, mono(11, .semibold), label)
            circleButton(NSPoint(x: right - 12, y: c.y), "arrow.counterclockwise", fillC: orange, tint: rgb(0.12, 0.08, 0))
        default:
            let icons = i == 0 ? ["pause.fill", "xmark"] : r.kind == 1 ? ["flag.fill", "pause.fill"] : ["pause.fill"]
            for (k, s) in icons.reversed().enumerated() {
                let bc = NSPoint(x: right - 12 - CGFloat(k) * 30, y: c.y)
                let on = i == 0 || k == 0
                if on { circleButton(bc, s, fillC: white(0.08), tint: label) } else { symbol(s, center: bc, size: 10, weight: .semibold, tint: tertiary) }
            }
        }
        y += rowH
    }

    let fy = py + ph - 44
    white(0.08).setFill(); NSRect(x: px, y: fy, width: pw, height: 1).fill()
    text("Show in sidebar", px + 16, fy + 13, font(12, .medium), label)
    toggle(px + pw - 46, fy + 13, on: true, white(0.5))

    // When it ends: a card rises from the timer button; the panel stays shut.
    let vx: CGFloat = 440, vy: CGFloat = 112
    text("WHEN IT ENDS", vx, vy - 8, font(10, .semibold), tertiary)
    let crop = NSRect(x: vx, y: vy + 14, width: 220, height: 200)
    fill(crop, 12, sidebarFill); stroke(crop.insetBy(dx: 0.5, dy: 0.5), 12, white(0.07))
    for i in 0..<3 {
        favicon(["D", "P", "N"][i], [rgb(0.2, 0.65, 0.4), rgb(0.3, 0.4, 0.95), rgb(0.4, 0.3, 0.7)][i], crop.minX + 26, crop.minY + 24 + CGFloat(i) * 30, alpha: 0.5)
        fill(NSRect(x: crop.minX + 44, y: crop.minY + 19 + CGFloat(i) * 30, width: [110, 90, 120][i], height: 9), 4, white(0.06))
    }
    let card = NSRect(x: crop.minX + 8, y: crop.maxY - 110, width: crop.width - 16, height: 58)
    shadowed(16, 6, 0.5) { fill(card, 12, panelFill) }
    stroke(card.insetBy(dx: 0.5, dy: 0.5), 12, white(0.10))
    symbol("checkmark.circle.fill", center: NSPoint(x: card.minX + 22, y: card.midY), size: 18, tint: orange)
    text("Tea", card.minX + 40, card.minY + 12, font(13, .semibold), label)
    text("Started 3:13 PM", card.minX + 40, card.minY + 31, font(11), secondary)
    circleButton(NSPoint(x: card.maxX - 46, y: card.midY), "arrow.counterclockwise", fillC: white(0.08), tint: label, r: 11)
    circleButton(NSPoint(x: card.maxX - 18, y: card.midY), "xmark", fillC: white(0.08), tint: label, r: 11)
    // Footer with the pulsing button.
    let fc = NSPoint(x: crop.minX + 24, y: crop.maxY - 22)
    fill(NSRect(x: fc.x - 20, y: fc.y - 20, width: 40, height: 40), 20, orange.withAlphaComponent(0.10))
    fill(NSRect(x: fc.x - 14, y: fc.y - 14, width: 28, height: 28), 14, orange.withAlphaComponent(0.22))
    symbol("timer", center: fc, size: 14, tint: orange)
    for i in 0..<3 { fill(NSRect(x: crop.midX - 15 + CGFloat(i) * 12, y: fc.y - 3, width: 6, height: 6), 3, i == 1 ? white(0.7) : white(0.25)) }
    symbol("lock", center: NSPoint(x: crop.maxX - 24, y: fc.y), size: 14, tint: secondary)

    // Sound timeline.
    let sy = crop.maxY + 30
    text("SOUND", vx, sy, font(10, .semibold), tertiary)
    let marks: [(CGFloat, String, String)] = [(0, "0:00", "Chime"), (0.5, "+1 min", "Once more"), (1, "after", "Silent")]
    let lx = vx + 6, lw: CGFloat = 200
    white(0.12).setFill(); NSRect(x: lx, y: sy + 31, width: lw, height: 2).fill()
    for (f, t, d) in marks {
        let mx = lx + lw * f
        fill(NSRect(x: mx - 5, y: sy + 27, width: 10, height: 10), 5, f < 1 ? orange : white(0.3))
        ctext(t, mx, sy + 44, mono(10, .medium), label)
        ctext(d, mx, sy + 60, font(10), secondary)
    }

    notes(740, 136, [
("Say it plainly", "25m, tea 4m, 1:30 for a length. 4pm or noon for today; add “tmrw” for tomorrow. A word names it for today. The field shows exactly what ↩ starts."),
        ("A time that's passed", "“9am” at 3 PM won't silently jump a day: the field says “9:00 AM has passed · ↩ for tomorrow”."),
        ("Your usual lengths", "Chips are your four most-used durations (30 days). Names are never saved or suggested."),
        ("When it ends", "One soft chime. If you haven't acknowledged it, once more a minute later, then silence. It never rings on and on."),
        ("Never steals focus", "A small card rises from the timer button; the panel doesn't open. If Dia isn't in front, a macOS notification instead."),
        ("Calm by default", "Tucked or idle, everything is gray. Orange only while shown and running, and for the done moment."),
        ("Keyboard", "⌥⌘T opens with the field focused · ↑↓ select · space pause · ⌫ remove"),
    ], width: 270, step: 74)
}

// MARK: - Lock-in panel

func lockToggle(_ c: NSPoint, locked: Bool) {
    if locked { circleButton(c, "lock.fill", fillC: crimson.withAlphaComponent(0.2), tint: crimson, r: 13, size: 10) }
    else { stroke(NSRect(x: c.x - 12.5, y: c.y - 12.5, width: 25, height: 25), 12.5, white(0.14)); symbol("lock.open", center: c, size: 10, tint: tertiary) }
}

render("lockin-panel.png", 1300, 720) {
    header("Lock in", "Pick what to lock, pick how long. Locked tabs fold away, won't open, and only notify if you let them.")

    // Start.
    let ax: CGFloat = 40, aw: CGFloat = 300, ay: CGFloat = 130, ah: CGFloat = 446
    text("START", ax, 106, font(10, .semibold), tertiary)
    let abtn = NSPoint(x: ax + aw - 24, y: ay + ah + 32)
    popover(NSRect(x: ax, y: ay, width: aw, height: ah), arrowX: abtn.x)
    footerButton(abtn, "lock", tint: label, bg: white(0.09))

    let goal = NSRect(x: ax + 12, y: ay + 14, width: aw - 24, height: 40)
    fill(goal, 9, white(0.06))
    text("Thesis draft, chapter 3", goal.minX + 12, goal.minY + 11, font(14, .medium), label)
    text("LOCK", ax + 16, ay + 70, font(10, .semibold), tertiary)
    rtext("Tap a row", ax + aw - 16, ay + 70, font(10), tertiary)
    // (icon, name, detail, locked, notify)
    enum Icon { case fav(String, NSColor), dot(NSColor) }
    let items: [(Icon, String, String, Bool, Bool)] = [
        (.fav("S", rgb(0.45, 0.2, 0.5)), "Slack", "Pinned", true, true),
        (.fav("M", rgb(0.8, 0.25, 0.25)), "Gmail", "Pinned", true, false),
        (.dot(rgb(0.2, 0.65, 0.4)), "Research", "3 tabs · current", false, false),
        (.dot(rgb(0.85, 0.2, 0.2)), "Social", "2 tabs", true, false),
        (.dot(rgb(0.95, 0.55, 0.1)), "Reading", "2 tabs", true, false),
        (.dot(white(0.35)), "Other tabs", "4 ungrouped", false, false),
    ]
    var gy = ay + 86
    for (icon, n, s, locked, notify) in items {
        let cy = gy + 18
        switch icon {
        case .fav(let l, let c): favicon(l, locked ? white(0.3) : c, ax + 26, cy, alpha: locked ? 0.6 : 1)
        case .dot(let c): fill(NSRect(x: ax + 21, y: cy - 5, width: 10, height: 10), 5, c)
        }
        text(n, ax + 44, gy + 4, font(13, .medium), label)
        text(s, ax + 44, gy + 21, font(11), tertiary)
        lockToggle(NSPoint(x: ax + aw - 30, y: cy), locked: locked)
        if locked { symbol(notify ? "bell.fill" : "bell.slash", center: NSPoint(x: ax + aw - 64, y: cy), size: 11, tint: notify ? secondary : tertiary) }
        gy += 38
    }

    text("FOR", ax + 16, gy + 10, font(10, .semibold), tertiary)
    let seg = NSRect(x: ax + 12, y: gy + 28, width: aw - 24, height: 28)
    fill(seg, 8, white(0.06))
    let opts = ["30m", "45m", "1h", "1h 30"]
    let sw = seg.width / CGFloat(opts.count)
    for (i, o) in opts.enumerated() {
        let r = NSRect(x: seg.minX + CGFloat(i) * sw + 2, y: seg.minY + 2, width: sw - 4, height: 24)
        if i == 1 { shadowed(4, 1, 0.3) { fill(r, 6, white(0.16)) } }
        ctext(o, r.midX, r.minY + 5, font(12, i == 1 ? .semibold : .regular), i == 1 ? label : secondary)
    }
    let go = NSRect(x: ax + 12, y: ay + ah - 52, width: aw - 24, height: 38)
    fill(go, 10, crimson)
    ctext("Lock in · 45 min", go.midX, go.minY + 10, font(14, .semibold), white(1))

    // Active.
    let bx: CGFloat = 380, bw: CGFloat = 300, by: CGFloat = 130, bh: CGFloat = 346
    text("LOCKED IN", bx, 106, font(10, .semibold), tertiary)
    let bbtn = NSPoint(x: bx + bw - 24, y: by + bh + 32)
    popover(NSRect(x: bx, y: by, width: bw, height: bh), arrowX: bbtn.x)
    footerButton(bbtn, "lock.fill", tint: crimson, bg: crimson.withAlphaComponent(0.16))

    let rc = NSPoint(x: bx + 50, y: by + 54)
    ring(rc, 30, 0.82, crimson, width: 5)
    symbol("lock.fill", center: rc, size: 16, tint: crimson)
    text("37:12", bx + 96, by + 24, mono(30, .semibold), label)
    text("left · until 3:40 PM", bx + 98, by + 64, font(12), secondary)
    text("Thesis draft, chapter 3", bx + 18, by + 104, font(15, .semibold), label)
    white(0.08).setFill(); NSRect(x: bx + 16, y: by + 136, width: bw - 32, height: 1).fill()
    let stats: [(String, String)] = [("Locked", "2 pinned · 2 groups"), ("Notifying", "Slack"), ("Reached for", "3 times")]
    for (i, (k, v)) in stats.enumerated() {
        let yy = by + 150 + CGFloat(i) * 24
        text(k, bx + 18, yy, font(12), secondary)
        rtext(v, bx + bw - 18, yy, font(12, .medium), label)
    }
    let more = NSRect(x: bx + 12, y: by + bh - 100, width: bw - 24, height: 34)
    fill(more, 10, white(0.08)); ctext("+10 min", more.midX, more.minY + 9, font(13, .medium), label)
    let hold = NSRect(x: bx + 12, y: by + bh - 56, width: bw - 24, height: 38)
    stroke(hold.insetBy(dx: 0.5, dy: 0.5), 10, white(0.14))
    NSGraphicsContext.saveGraphicsState()
    NSBezierPath(roundedRect: hold, xRadius: 10, yRadius: 10).addClip()
    crimson.withAlphaComponent(0.22).setFill(); NSRect(x: hold.minX, y: hold.minY, width: hold.width * 0.6, height: hold.height).fill()
    NSGraphicsContext.restoreGraphicsState()
    ctext("Keep holding · 2 s", hold.midX, hold.minY + 10, font(13, .medium), label)

    // Clicking a locked tab: nothing opens; the URL bar says why.
    let vx: CGFloat = 720, vy: CGFloat = 130, vw: CGFloat = 220
    text("CLICKING A LOCKED TAB", vx, 106, font(10, .semibold), tertiary)
    let crop = NSRect(x: vx, y: vy, width: vw, height: 170)
    fill(crop, 12, sidebarFill); stroke(crop.insetBy(dx: 0.5, dy: 0.5), 12, white(0.07))
    let pill = NSRect(x: vx + 10, y: vy + 14, width: vw - 20, height: 28)
    fill(pill, 8, crimson.withAlphaComponent(0.16))
    symbol("lock.fill", center: NSPoint(x: pill.minX + 16, y: pill.midY), size: 9, tint: crimson)
    text("Gmail is locked · 37 min", pill.minX + 28, pill.minY + 6, font(12, .medium), label)
    for s in [-1.0, 1.0] {   // one small shake
        let ex = s < 0 ? pill.minX - 6 : pill.maxX + 3
        for k in 0..<2 { white(0.25).setFill(); NSRect(x: ex, y: pill.minY + 8 + CGFloat(k) * 8, width: 3, height: 1.5).fill() }
    }
    let tw = (vw - 20 - 18) / 4
    for (i, p) in pinned.enumerated() {
        let r = NSRect(x: vx + 10 + CGFloat(i) * (tw + 6), y: vy + 54, width: tw, height: 34)
        fill(r, 8, white(p.2 ? 0.03 : 0.06))
        if i == 0 { stroke(r.insetBy(dx: 0.5, dy: 0.5), 8, white(0.18)) }
        favicon(p.0, p.2 ? white(0.28) : p.1, r.midX, r.midY, alpha: p.2 ? 0.5 : 1)
        if let b = p.3 {
            let bc = NSPoint(x: r.midX + 10, y: r.midY - 9)
            fill(NSRect(x: bc.x - 6, y: bc.y - 6, width: 12, height: 12), 6, white(0.55))
            ctext(b, bc.x, bc.y - 6, font(8, .bold), rgb(0.1, 0.1, 0.1))
        }
    }
    symbol("cursorarrow", center: NSPoint(x: vx + 10 + tw / 2 + 10, y: vy + 84), size: 16, tint: white(0.95))
    para("You stay on the page you were on. The pill returns to the URL after 2 s.", vx + 12, vy + 104, vw - 24, font(11), secondary)

    // Color choice.
    let cy0: CGFloat = 340
    text("LOCK-IN COLOR", vx, cy0, font(10, .semibold), tertiary)
    for (i, (c, n, d)) in [(crimson, "Crimson · chosen", "Reads as “stop”. Clearly apart from orange timers and blue downloads."),
                           (royal, "Royal blue", "Calm, but too close to Dia's blue accent and the downloads ring.")].enumerated() {
        let yy = cy0 + 22 + CGFloat(i) * 78
        fill(NSRect(x: vx, y: yy, width: 28, height: 28), 14, c)
        symbol("lock.fill", center: NSPoint(x: vx + 14, y: yy + 14), size: 11, tint: white(1))
        text(n, vx + 40, yy + 1, font(12, .medium), label)
        para(d, vx + 40, yy + 19, vw - 40, font(11), secondary)
    }

    notes(1000, 154, [
        ("Tap a row to lock it", "Pinned tabs and groups in one list. Picks are remembered per space, so next time it's one click."),
        ("Locked tabs fold away", "They move into one collapsed Locked group and go back to their own groups when you finish."),
        ("They won't open", "Clicking one doesn't switch tabs. The URL pill says it's locked, with one small shake."),
        ("Notifications per item", "Bell on: still notifies (Slack). Bell off: held until you're done. Locked pinned tabs go gray either way."),
        ("Hold 5 s to end early", "Let go and it resets. No dialog to click through."),
        ("Durations", "30m · 45m · 1h · 1h 30. Scroll on the bar to nudge by 5 min."),
    ], width: 260, step: 80)
}
