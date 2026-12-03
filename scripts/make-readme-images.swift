// Draws the README illustration: a made-up screen seen while facing it, turning and looked away.
// Nothing is captured from a real screen.
// Usage: swift scripts/make-readme-images.swift <output.png>
import AppKit
import CoreImage

let scale: CGFloat = 2
let panel = CGSize(width: 380, height: 238)
let gap: CGFloat = 18, caption: CGFloat = 34
let total = CGSize(width: panel.width * 3 + gap * 4, height: panel.height + caption + gap * 2)
let space = CGColorSpace(name: CGColorSpace.sRGB)!

func bitmap(_ size: CGSize) -> CGContext {
    let c = CGContext(data: nil, width: Int(size.width * scale), height: Int(size.height * scale),
                      bitsPerComponent: 8, bytesPerRow: 0, space: space,
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.scaleBy(x: scale, y: scale)
    return c
}

func draw(into context: CGContext, _ body: () -> Void) {
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
    body()
    NSGraphicsContext.restoreGraphicsState()
}

func fill(_ rect: NSRect, _ color: NSColor, radius: CGFloat = 0) {
    color.setFill()
    NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
}

func write(_ text: String, _ x: CGFloat, _ y: CGFloat, size: CGFloat,
           weight: NSFont.Weight = .regular, color: NSColor = NSColor(white: 0.15, alpha: 1)) {
    NSAttributedString(string: text, attributes: [
        .font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: color,
    ]).draw(at: NSPoint(x: x, y: y))
}

/// A pretend desktop with a pretend message on it.
func screen() -> CGImage {
    let c = bitmap(panel)
    draw(into: c) {
        fill(NSRect(origin: .zero, size: panel), NSColor(srgbRed: 0.36, green: 0.52, blue: 0.66, alpha: 1))
        fill(NSRect(x: 0, y: panel.height - 16, width: panel.width, height: 16), NSColor(white: 1, alpha: 0.75))
        write("Mail   File   Edit   View", 12, panel.height - 14, size: 9, weight: .medium)
        fill(NSRect(x: 26, y: 18, width: 328, height: 188), .white, radius: 10)
        for (i, color) in [NSColor.systemRed, .systemYellow, .systemGreen].enumerated() {
            fill(NSRect(x: 38 + CGFloat(i) * 13, y: 190, width: 8, height: 8), color, radius: 4)
        }
        write("Offer letter (private)", 40, 164, size: 17, weight: .bold)
        let lines = ["Hi Sam,", "We would like to offer you the role starting in March.",
                     "Your yearly salary will be 64,000 with a signing bonus.",
                     "Please keep these details to yourself until Friday.",
                     "The contract is attached for you to review.", "Best wishes,", "Robin"]
        for (i, line) in lines.enumerated() { write(line, 40, 140 - CGFloat(i) * 17, size: 11.5) }
    }
    return c.makeImage()!
}

/// The same recipe the app uses: blur grows with strength, and a dark tint joins near the end.
func hidden(_ image: CGImage, strength: Double) -> CGImage {
    guard strength > 0 else { return image }
    let source = CIImage(cgImage: image)
    let blurred = source.clampedToExtent()
        .applyingGaussianBlur(sigma: 16 * strength * Double(scale))
        .cropped(to: source.extent)
    let tint = max(0, (strength - 0.7) / 0.3) * 0.6
    let shade = CIImage(color: CIColor(red: 0, green: 0, blue: 0, alpha: tint)).cropped(to: source.extent)
    // Mix in sRGB, as the window server does, so the tint is as dark as on screen.
    return CIContext(options: [.workingColorSpace: space]).createCGImage(
        shade.composited(over: blurred), from: source.extent, format: .RGBA8, colorSpace: space)!
}

let page = bitmap(total)
let clear = screen()
let panels: [(String, Double)] = [("Facing the screen", 0), ("Turning away", 0.3), ("Looked away", 1)]
draw(into: page) {
    fill(NSRect(origin: .zero, size: total), NSColor(srgbRed: 0.047, green: 0.231, blue: 0.165, alpha: 1), radius: 16)
}
for (i, item) in panels.enumerated() {
    let rect = CGRect(x: gap + CGFloat(i) * (panel.width + gap), y: gap + caption,
                      width: panel.width, height: panel.height)
    page.saveGState()
    page.addPath(CGPath(roundedRect: rect, cornerWidth: 10, cornerHeight: 10, transform: nil))
    page.clip()
    page.draw(hidden(clear, strength: item.1), in: rect)
    page.restoreGState()
    draw(into: page) {
        let label = NSAttributedString(string: item.0, attributes: [
            .font: NSFont.systemFont(ofSize: 14, weight: .semibold), .foregroundColor: NSColor.white])
        label.draw(at: NSPoint(x: rect.midX - label.size().width / 2, y: gap + 4))
    }
}
let png = NSBitmapImageRep(cgImage: page.makeImage()!).representation(using: .png, properties: [:])!
try png.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
