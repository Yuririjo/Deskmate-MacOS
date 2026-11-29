import AppKit
// Generates Resources/AppIcon.icns: compile and run from the Resources folder (needs iconutil, which ships with macOS).
let t: CGFloat = 1024
let img = NSImage(size: NSSize(width: t, height: t))
img.lockFocus()
let ctx = NSGraphicsContext.current!.cgContext
// standard macOS margin: the icon body takes 824 of 1024
let corpo = CGRect(x: 100, y: 100, width: 824, height: 824)
let forma = NSBezierPath(roundedRect: corpo, xRadius: 185, yRadius: 185)
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 28, color: NSColor.black.withAlphaComponent(0.35).cgColor)
NSColor(srgbRed: 0.01, green: 0.45, blue: 0.80, alpha: 1).setFill(); forma.fill()
ctx.restoreGState()
forma.addClip()
NSGradient(colors: [NSColor(srgbRed: 0.20, green: 0.62, blue: 0.94, alpha: 1), NSColor(srgbRed: 0.00, green: 0.36, blue: 0.68, alpha: 1)])!
    .draw(in: corpo, angle: -90)
// white mouse
let m = CGRect(x: 342, y: 218, width: 340, height: 588)
let mouse = NSBezierPath(roundedRect: m, xRadius: 170, yRadius: 170)
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 24, color: NSColor.black.withAlphaComponent(0.30).cgColor)
NSColor.white.setFill(); mouse.fill()
ctx.restoreGState()
// button divider and wheel (clipped to the mouse outline)
ctx.saveGState(); mouse.addClip()
let azul = NSColor(srgbRed: 0.01, green: 0.45, blue: 0.80, alpha: 1)
azul.setStroke(); azul.setFill()
let linha = NSBezierPath(); linha.lineWidth = 16; linha.lineCapStyle = .round
linha.move(to: CGPoint(x: 342, y: 560)); linha.line(to: CGPoint(x: 682, y: 560)); linha.stroke()
let divV = NSBezierPath(); divV.lineWidth = 16; divV.lineCapStyle = .round
divV.move(to: CGPoint(x: 512, y: 560)); divV.line(to: CGPoint(x: 512, y: 806)); divV.stroke()
NSBezierPath(roundedRect: CGRect(x: 478, y: 610, width: 68, height: 120), xRadius: 34, yRadius: 34).fill()
ctx.restoreGState()
img.unlockFocus()

let base = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent()
let set = FileManager.default.temporaryDirectory.appendingPathComponent("AppIcon.iconset")
try? FileManager.default.removeItem(at: set)
try! FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
let rep = NSBitmapImageRep(data: img.tiffRepresentation!)!
func png(_ lado: Int, _ nome: String) {
    let r = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: lado, pixelsHigh: lado, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: r)
    NSGraphicsContext.current?.imageInterpolation = .high
    rep.draw(in: NSRect(x: 0, y: 0, width: lado, height: lado))
    NSGraphicsContext.restoreGraphicsState()
    try! r.representation(using: .png, properties: [:])!.write(to: set.appendingPathComponent(nome))
}
for (l, n) in [(16, "icon_16x16"), (32, "icon_16x16@2x"), (32, "icon_32x32"), (64, "icon_32x32@2x"), (128, "icon_128x128"), (256, "icon_128x128@2x"),
               (256, "icon_256x256"), (512, "icon_256x256@2x"), (512, "icon_512x512"), (1024, "icon_512x512@2x")] { png(l, n + ".png") }
let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
p.arguments = ["-c", "icns", set.path, "-o", base.appendingPathComponent("AppIcon.icns").path]
try! p.run(); p.waitUntilExit()
try? img.tiffRepresentation.flatMap { NSBitmapImageRep(data: $0)?.representation(using: .png, properties: [:]) }?.write(to: base.appendingPathComponent("icone-preview.png"))
