// Draws the menu bar icon: a sharp B with two blurred echoes. A template image, so only alpha matters.
// Usage: swift scripts/make-menu-icon.swift <output directory>
import AppKit
import CoreImage

let space = CGColorSpace(name: CGColorSpace.sRGB)!
let ci = CIContext()

func render(scale: CGFloat) -> Data {
    let w = Int(26 * scale), h = Int(18 * scale)
    func context() -> CGContext {
        CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                  space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    }
    let output = context()
    let base = NSFont.systemFont(ofSize: 15, weight: .heavy)
    let font = NSFont(descriptor: base.fontDescriptor.withDesign(.rounded)!, size: 15)!
    // Furthest echo first: (x, blur, opacity)
    for (x, blur, alpha) in [(13.0, 1.5, 0.45), (7.5, 0.7, 0.65), (1.0, 0.0, 1.0)] {
        let layer = context()
        layer.scaleBy(x: scale, y: scale)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: layer, flipped: false)
        NSAttributedString(string: "B", attributes: [.font: font, .foregroundColor: NSColor.black.withAlphaComponent(alpha)])
            .draw(at: NSPoint(x: x, y: 0))
        NSGraphicsContext.restoreGraphicsState()
        var image = CIImage(cgImage: layer.makeImage()!)
        if blur > 0 { image = image.clampedToExtent().applyingGaussianBlur(sigma: blur * scale) }
        let rect = CGRect(x: 0, y: 0, width: w, height: h)
        output.draw(ci.createCGImage(image, from: rect, format: .RGBA8, colorSpace: space)!, in: rect)
    }
    let rep = NSBitmapImageRep(cgImage: output.makeImage()!)
    rep.size = NSSize(width: 26, height: 18)
    return rep.representation(using: .png, properties: [:])!
}

let directory = URL(fileURLWithPath: CommandLine.arguments[1])
try render(scale: 1).write(to: directory.appendingPathComponent("MenuIcon.png"))
try render(scale: 2).write(to: directory.appendingPathComponent("MenuIcon@2x.png"))
