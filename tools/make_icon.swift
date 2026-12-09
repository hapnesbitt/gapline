// tools/make_icon.swift: draws Gapline's app icon (1024 px PNGs) into the asset catalog.
// Run from the repo root:  swift tools/make_icon.swift
// The picture: three lines of a headline on Arc's black, with an amber block where the missing word goes.
// Three variants (iOS 18+ home screen): light/default (opaque, no alpha), dark (transparent background,
// the system supplies its dark backdrop) and tinted (grayscale; the system colors it).
import AppKit

let size = 1024
let out = "Gapline/Assets.xcassets/AppIcon.appiconset"

// Arc's colors, as in GaplineApp.swift Theme (amber 1.0/0.72/0.18, ink 0.06/0.06/0.07).
func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: r, green: g, blue: b, alpha: a)
}
let amber = rgb(1.0, 0.72, 0.18)
let inkTop = rgb(0.12, 0.12, 0.135), inkBottom = rgb(0.04, 0.04, 0.05)
let paper = rgb(0.91, 0.90, 0.87)

enum Variant: String { case light = "AppIcon", dark = "AppIcon-dark", tinted = "AppIcon-tinted" }

func draw(_ v: Variant) throws {
    let cs = CGColorSpace(name: CGColorSpace.sRGB)!
    // Light: no alpha channel at all (App Store rejects icons with transparency).
    let info: CGImageAlphaInfo = v == .dark ? .premultipliedLast : .noneSkipLast
    let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                        space: cs, bitmapInfo: info.rawValue)!
    let s = CGFloat(size)

    switch v {
    case .light:
        let grad = CGGradient(colorsSpace: cs, colors: [inkTop, inkBottom] as CFArray, locations: [0, 1])!
        ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: s), end: CGPoint(x: 0, y: 0), options: [])
    case .tinted:
        ctx.setFillColor(rgb(0, 0, 0)); ctx.fill(CGRect(x: 0, y: 0, width: s, height: s))
    case .dark:
        ctx.clear(CGRect(x: 0, y: 0, width: s, height: s))
    }

    let lineColor = v == .tinted ? rgb(0.55, 0.55, 0.55) : paper
    let gapColor = v == .tinted ? rgb(1, 1, 1) : amber

    // Geometry (y grows upward in CoreGraphics). Bars 72 px tall, 96 px apart; the word block is taller.
    let left: CGFloat = 176, right: CGFloat = 848, bar: CGFloat = 72, gapH: CGFloat = 132
    let midY = s / 2, step: CGFloat = 176
    func pill(_ x0: CGFloat, _ x1: CGFloat, _ cy: CGFloat, _ h: CGFloat, _ c: CGColor) {
        let r = CGRect(x: x0, y: cy - h / 2, width: x1 - x0, height: h)
        ctx.addPath(CGPath(roundedRect: r, cornerWidth: h / 2, cornerHeight: h / 2, transform: nil))
        ctx.setFillColor(c); ctx.fillPath()
    }
    // Line 1: a full line.
    pill(left, right, midY + step, bar, lineColor)
    // Line 2: words, then the gap (amber block with rounded corners), then more words.
    pill(left, 352, midY, bar, lineColor)
    let g = CGRect(x: 392, y: midY - gapH / 2, width: 272, height: gapH)
    ctx.addPath(CGPath(roundedRect: g, cornerWidth: 28, cornerHeight: 28, transform: nil))
    ctx.setFillColor(gapColor); ctx.fillPath()
    pill(704, right, midY, bar, lineColor)
    // Line 3: a shorter closing line.
    pill(left, 616, midY - step, bar, lineColor)

    let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
    let png = rep.representation(using: .png, properties: [:])!
    try png.write(to: URL(fileURLWithPath: "\(out)/\(v.rawValue).png"))
}

try FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
for v in [Variant.light, .dark, .tinted] { try draw(v) }

// One 1024 px image per variant: Xcode 14+ makes every smaller size from it.
let contents = """
{
  "images" : [
    { "filename" : "AppIcon.png", "idiom" : "universal", "platform" : "ios", "size" : "1024x1024" },
    { "appearances" : [ { "appearance" : "luminosity", "value" : "dark" } ],
      "filename" : "AppIcon-dark.png", "idiom" : "universal", "platform" : "ios", "size" : "1024x1024" },
    { "appearances" : [ { "appearance" : "luminosity", "value" : "tinted" } ],
      "filename" : "AppIcon-tinted.png", "idiom" : "universal", "platform" : "ios", "size" : "1024x1024" }
  ],
  "info" : { "author" : "xcode", "version" : 1 }
}

"""
try contents.write(toFile: "\(out)/Contents.json", atomically: true, encoding: .utf8)
try """
{
  "info" : { "author" : "xcode", "version" : 1 }
}

""".write(toFile: "Gapline/Assets.xcassets/Contents.json", atomically: true, encoding: .utf8)
print("wrote \(out)")
