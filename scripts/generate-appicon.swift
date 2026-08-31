#!/usr/bin/env swift
//
// Regenerates XCodeShade's app icon.
//
//   swift scripts/generate-appicon.swift XCodeShade/Resources/Assets.xcassets/AppIcon.appiconset
//
// Draws the macOS icon grid squircle with a gradient and a centred paintbrush glyph,
// re-rendering at every required pixel size rather than downscaling one large bitmap.

import AppKit

// Proportions from Apple's macOS app icon grid (824pt body on a 1024pt canvas).
let bodyInsetRatio = 100.0 / 1024.0
let cornerRadiusRatio = 185.0 / 1024.0
let glyphRatio = 0.46

let topColor = NSColor(srgbRed: 0.45, green: 0.42, blue: 0.95, alpha: 1)
let bottomColor = NSColor(srgbRed: 0.14, green: 0.16, blue: 0.35, alpha: 1)

func renderIcon(pixels: Int) -> Data {
    let size = CGFloat(pixels)
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pixels,
        pixelsHigh: pixels,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .calibratedRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else { fatalError("Cannot allocate \(pixels)px bitmap") }

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

    let inset = size * bodyInsetRatio
    let body = NSRect(x: inset, y: inset, width: size - inset * 2, height: size - inset * 2)
    let squircle = NSBezierPath(
        roundedRect: body,
        xRadius: size * cornerRadiusRatio,
        yRadius: size * cornerRadiusRatio
    )
    NSGradient(starting: topColor, ending: bottomColor)?.draw(in: squircle, angle: -90)

    let glyphSize = body.width * glyphRatio
    let configuration = NSImage.SymbolConfiguration(pointSize: glyphSize, weight: .medium)
        .applying(NSImage.SymbolConfiguration(paletteColors: [.white]))
    if let glyph = NSImage(systemSymbolName: "paintbrush.pointed.fill", accessibilityDescription: nil)?
        .withSymbolConfiguration(configuration) {
        let drawn = glyph.size
        glyph.draw(in: NSRect(
            x: body.midX - drawn.width / 2,
            y: body.midY - drawn.height / 2,
            width: drawn.width,
            height: drawn.height
        ))
    }

    NSGraphicsContext.restoreGraphicsState()

    guard let data = rep.representation(using: .png, properties: [:]) else {
        fatalError("Cannot encode \(pixels)px PNG")
    }
    return data
}

// point size -> scales, matching the macOS idiom slots in Contents.json
let slots: [(points: Int, scales: [Int])] = [
    (16, [1, 2]), (32, [1, 2]), (128, [1, 2]), (256, [1, 2]), (512, [1, 2])
]

let output = URL(fileURLWithPath: CommandLine.arguments.count > 1
    ? CommandLine.arguments[1]
    : "XCodeShade/Resources/Assets.xcassets/AppIcon.appiconset")
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)

var entries: [String] = []
for slot in slots {
    for scale in slot.scales {
        let name = scale == 1
            ? "icon_\(slot.points)x\(slot.points).png"
            : "icon_\(slot.points)x\(slot.points)@\(scale)x.png"
        try renderIcon(pixels: slot.points * scale).write(to: output.appendingPathComponent(name))
        entries.append("""
            {
              "filename" : "\(name)",
              "idiom" : "mac",
              "scale" : "\(scale)x",
              "size" : "\(slot.points)x\(slot.points)"
            }
        """)
    }
}

let contents = """
{
  "images" : [
\(entries.joined(separator: ",\n"))
  ],
  "info" : {
    "author" : "xcode",
    "version" : 1
  }
}

"""
try contents.write(to: output.appendingPathComponent("Contents.json"), atomically: true, encoding: .utf8)
print("Wrote \(entries.count) icon sizes to \(output.path)")
