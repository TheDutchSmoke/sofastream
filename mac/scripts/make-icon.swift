// Draws the app icon: swift make-icon.swift <folder>.iconset
import AppKit

let folder = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

func color(_ hex: Int) -> CGColor {
    CGColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
}

func draw(_ pixels: Int) throws {
    let context = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)

    func box(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ radius: CGFloat, _ hex: Int) {
        context.setFillColor(color(hex))
        context.addPath(CGPath(roundedRect: CGRect(x: x, y: y, width: width, height: height), cornerWidth: radius, cornerHeight: radius, transform: nil))
        context.fillPath()
    }

    // Background, within the margin that macOS icons have.
    context.saveGState()
    context.addPath(CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), cornerWidth: 186, cornerHeight: 186, transform: nil))
    context.clip()
    let gradient = CGGradient(colorsSpace: nil, colors: [color(0x2B2350), color(0x12101F)] as CFArray, locations: [0, 1])!
    context.drawLinearGradient(gradient, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])
    context.restoreGState()

    // TV with a play sign.
    box(282, 520, 460, 290, 34, 0x35E07A)
    context.setFillColor(color(0x12101F))
    context.move(to: CGPoint(x: 462, y: 735))
    context.addLine(to: CGPoint(x: 462, y: 595))
    context.addLine(to: CGPoint(x: 584, y: 665))
    context.fillPath()

    // Sofa: back, seat, arms, legs.
    box(292, 300, 440, 180, 48, 0xB9A7FF)
    box(262, 238, 500, 110, 30, 0x9A84F5)
    box(212, 224, 104, 190, 46, 0xD3C8FF)
    box(708, 224, 104, 190, 46, 0xD3C8FF)
    box(252, 190, 36, 46, 10, 0xD3C8FF)
    box(736, 190, 36, 46, 10, 0xD3C8FF)

    let image = NSBitmapImageRep(cgImage: context.makeImage()!)
    let name = { (points: Int, scale: String) in folder.appending(path: "icon_\(points)x\(points)\(scale).png") }
    let png = image.representation(using: .png, properties: [:])!
    let sizes = [16, 32, 128, 256, 512]  // what iconutil expects
    if sizes.contains(pixels) { try png.write(to: name(pixels, "")) }
    if sizes.contains(pixels / 2) { try png.write(to: name(pixels / 2, "@2x")) }
}

for pixels in [16, 32, 64, 128, 256, 512, 1024] { try draw(pixels) }
