// Draws the app icon: "Blurr" on dark green, sharp at the B and blurred toward the last r.
// Usage: swift scripts/make-icon.swift <output.png>
import AppKit
import CoreImage
import CoreImage.CIFilterBuiltins

let size = 1024
let canvas = CGRect(x: 0, y: 0, width: size, height: size)
let space = CGColorSpace(name: CGColorSpace.sRGB)!

func bitmap() -> CGContext {
    CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
              space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
}

func draw(into context: CGContext, _ body: () -> Void) {
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
    body()
    NSGraphicsContext.restoreGraphicsState()
}

// The word, on a transparent layer.
var fontSize: CGFloat = 300
func word() -> NSAttributedString {
    let base = NSFont.systemFont(ofSize: fontSize, weight: .heavy)
    let font = base.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: fontSize) } ?? base
    return NSAttributedString(string: "Blurr", attributes: [.font: font, .foregroundColor: NSColor.white, .kern: -4])
}
while word().size().width > 660 { fontSize -= 2 }
let text = word()
let origin = CGPoint(x: (CGFloat(size) - text.size().width) / 2, y: (CGFloat(size) - text.size().height) / 2)
let textLayer = bitmap()
draw(into: textLayer) { text.draw(at: origin) }
let bWidth = NSAttributedString(string: "B", attributes: text.attributes(at: 0, effectiveRange: nil)).size().width

// Blur grows from nothing right after the B to strongest at the final r.
let gradient = CIFilter.linearGradient()
gradient.point0 = CGPoint(x: origin.x + bWidth, y: 0)
gradient.point1 = CGPoint(x: origin.x + text.size().width, y: 0)
gradient.color0 = CIColor(red: 0, green: 0, blue: 0)
gradient.color1 = CIColor(red: 1, green: 1, blue: 1)
let blur = CIFilter.maskedVariableBlur()
blur.inputImage = CIImage(cgImage: textLayer.makeImage()!)
blur.mask = gradient.outputImage!.cropped(to: canvas)
blur.radius = 30
let blurred = CIContext().createCGImage(blur.outputImage!, from: canvas, format: .RGBA8, colorSpace: space)!

// Static dark green rounded square on the macOS icon grid, then the word.
let icon = bitmap()
draw(into: icon) {
    let body = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 186, yRadius: 186)
    NSColor(srgbRed: 0.047, green: 0.231, blue: 0.165, alpha: 1).setFill()
    body.fill()
    body.addClip()
    NSGraphicsContext.current!.cgContext.draw(blurred, in: canvas)
}
let png = NSBitmapImageRep(cgImage: icon.makeImage()!).representation(using: .png, properties: [:])!
try png.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
