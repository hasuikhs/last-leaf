// 앱 아이콘 그리기: main.swift 의 그리기 코드에 이어 붙여 실행한다 (tools/make_icon.sh)
_ = NSApplication.shared
func renderIcon(px: Int, to path: String) {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                               isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = NSSize(width: 1024, height: 1024)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let ctx = NSGraphicsContext.current!.cgContext
    ctx.clear(CGRect(x: 0, y: 0, width: 1024, height: 1024))
    // macOS 아이콘 격자: 824pt 둥근 사각형, 위아래 여백
    let box = CGRect(x: 100, y: 100, width: 824, height: 824)
    let shape = NSBezierPath(roundedRect: box, xRadius: 185, yRadius: 185)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 28, color: NSColor(calibratedWhite: 0, alpha: 0.3).cgColor)
    NSColor.white.setFill(); shape.fill()
    ctx.restoreGState()
    ctx.saveGState()
    shape.addClip()
    NSGradient(starting: NSColor(calibratedRed: 0.80, green: 0.93, blue: 0.86, alpha: 1),
               ending: NSColor(calibratedRed: 1.0, green: 0.96, blue: 0.86, alpha: 1))!.draw(in: box, angle: -90)
    // 바닥 언덕
    NSColor(calibratedRed: 0.62, green: 0.82, blue: 0.55, alpha: 1).setFill()
    NSBezierPath(ovalIn: CGRect(x: 20, y: -330, width: 984, height: 620)).fill()
    let pet = Pet()
    pet.window.orderOut(nil)
    pet.origin = CGPoint(x: -20000, y: -20000)
    pet.look = Look(); pet.look.decorOn = false; pet.look.anticsOn = false
    var g = Growth(species: .sprout, born: "2026-12-01"); g.leaves = 5; g.flower = true; g.streak = 5
    pet.growth = g; pet.hunger = 0.2
    let day = Calendar.current.date(from: DateComponents(year: 2027, month: 5, day: 12, hour: 14))!
    pet.clock = { day }
    pet.look.greetedDay = pet.dayString(day)
    pet.set(.idle, for: .infinity); pet.facing = 0
    pet.updateScene(day)
    for _ in 0..<(60 * 9) { pet.tick(1.0 / 60.0) }
    pet.message = nil; pet.messageTimer = 0; pet.blinking = 0; pet.particles = []
    let k: CGFloat = 4.3
    ctx.translateBy(x: 512 - Config.windowSize.width / 2 * k, y: 232 - Config.groundInView * k)
    ctx.scaleBy(x: k, y: k)
    pet.draw()
    ctx.restoreGState()
    NSGraphicsContext.restoreGraphicsState()
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
}
let dir = CommandLine.arguments[1]
try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
for (pt, s) in [(16, 1), (16, 2), (32, 1), (32, 2), (128, 1), (128, 2), (256, 1), (256, 2), (512, 1), (512, 2)] {
    renderIcon(px: pt * s, to: "\(dir)/icon_\(pt)x\(pt)\(s == 2 ? "@2x" : "").png")
}
