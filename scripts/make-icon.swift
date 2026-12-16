// Vẽ biểu tượng ScreenRec ra một .iconset. Chạy: swift scripts/make-icon.swift Resources/AppIcon.iconset
import AppKit

let out = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
let specs: [(String, Int)] = [
    ("icon_16x16", 16), ("icon_16x16@2x", 32), ("icon_32x32", 32), ("icon_32x32@2x", 64),
    ("icon_128x128", 128), ("icon_128x128@2x", 256), ("icon_256x256", 256), ("icon_256x256@2x", 512),
    ("icon_512x512", 512), ("icon_512x512@2x", 1024),
]

func draw(_ size: Int) -> Data {
    let s = CGFloat(size)
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let inset = s * 0.1
    let body = NSRect(x: inset, y: inset, width: s - 2 * inset, height: s - 2 * inset)
    let radius = body.width * 0.225
    let gradient = NSGradient(starting: NSColor(srgbRed: 0.18, green: 0.20, blue: 0.25, alpha: 1),
                              ending: NSColor(srgbRed: 0.07, green: 0.08, blue: 0.10, alpha: 1))!
    gradient.draw(in: NSBezierPath(roundedRect: body, xRadius: radius, yRadius: radius), angle: -90)
    let screen = body.insetBy(dx: body.width * 0.17, dy: body.height * 0.26).offsetBy(dx: 0, dy: body.height * 0.04)
    NSColor(white: 1, alpha: 0.14).setFill()
    NSBezierPath(roundedRect: screen, xRadius: s * 0.03, yRadius: s * 0.03).fill()
    let d = body.width * 0.26
    NSColor(srgbRed: 1.0, green: 0.27, blue: 0.23, alpha: 1).setFill()
    NSBezierPath(ovalIn: NSRect(x: body.midX - d / 2, y: screen.midY - d / 2, width: d, height: d)).fill()
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

for (name, size) in specs {
    try draw(size).write(to: out.appendingPathComponent("\(name).png"))
}
print("Đã vẽ \(specs.count) ảnh vào \(out.path)")
