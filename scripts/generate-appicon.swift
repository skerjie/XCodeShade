#!/usr/bin/env swift
//
// Regenerates XCodeShade's app icon.
//
//   swift scripts/generate-appicon.swift XCodeShade/Resources/Assets.xcassets/AppIcon.appiconset
//
// Draws the "Shade" icon on the macOS icon grid: a dark shade pulled halfway down over
// light code. Re-renders at every required pixel size rather than downscaling one large
// bitmap, and switches to a simpler drawing at 32px and below.

import AppKit
import SwiftUI

// All geometry is in points of a 1024pt canvas with the origin at the top left.
let canvasSize: CGFloat = 1024.0

// Proportions from Apple's macOS app icon grid (824pt body on a 1024pt canvas).
let body = CGRect(x: 100.0, y: 100.0, width: 824.0, height: 824.0)
let bodyCornerRadius: CGFloat = 185.4

let amber = NSColor(srgbRed: 1.0, green: 0.690, blue: 0.180, alpha: 1.0)
let ink = NSColor(srgbRed: 0.208, green: 0.169, blue: 0.412, alpha: 1.0)
let cream = NSColor(srgbRed: 1.0, green: 0.945, blue: 0.839, alpha: 1.0)
let brown = NSColor(srgbRed: 0.651, green: 0.329, blue: 0.0, alpha: 1.0)
// Keeps the dark half visible on a dark Dock.
let rim = NSColor(white: 1.0, alpha: 0.26)
let rimWidth: CGFloat = 8.0

// The artwork is drawn on its own 1024pt square, which is then scaled into the body.
// The light half starts just under the shade's edge: amber behind the whole shade would show
// through the antialiased outline of the icon as an orange fringe.
let lightHalf = CGRect(x: 0.0, y: 500.0, width: 1024.0, height: 524.0)
let shade = CGRect(x: 0.0, y: 0.0, width: 1024.0, height: 508.0)
let pullTab = CGRect(x: 664.0, y: 440.0, width: 188.0, height: 164.0)
let pullTabCornerRadius: CGFloat = 44.0

let codeLines: [(frame: CGRect, color: NSColor)] = [
    (CGRect(x: 176.0, y: 176.0, width: 300.0, height: 84.0), amber),
    (CGRect(x: 282.0, y: 322.0, width: 456.0, height: 84.0), cream),
    (CGRect(x: 282.0, y: 618.0, width: 280.0, height: 84.0), ink),
    (CGRect(x: 176.0, y: 764.0, width: 440.0, height: 84.0), brown)
]

// Four lines and the pull tab blur together at 16 and 32px, so those sizes use two thick lines.
let maxSmallPixels = 32
let smallShade = CGRect(x: 0.0, y: 0.0, width: 1024.0, height: 512.0)
let smallCodeLines: [(frame: CGRect, color: NSColor)] = [
    (CGRect(x: 190.0, y: 200.0, width: 560.0, height: 140.0), amber),
    (CGRect(x: 190.0, y: 690.0, width: 400.0, height: 140.0), ink)
]

func fillRoundedRect(
    _ rect: CGRect,
    radius: CGFloat,
    color: NSColor,
    in context: CGContext
) {
    context.setFillColor(color.cgColor)
    context.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
    context.fillPath()
}

func drawArtwork(isSmall: Bool, in context: CGContext) {
    context.setFillColor(amber.cgColor)
    context.fill(lightHalf)
    context.setFillColor(ink.cgColor)
    context.fill(isSmall ? smallShade : shade)

    if !isSmall {
        fillRoundedRect(pullTab, radius: pullTabCornerRadius, color: ink, in: context)
    }
    for line in isSmall ? smallCodeLines : codeLines {
        fillRoundedRect(line.frame, radius: line.frame.height / 2.0, color: line.color, in: context)
    }
}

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

    guard let context = NSGraphicsContext(bitmapImageRep: rep)?.cgContext else {
        fatalError("Cannot create \(pixels)px context")
    }

    // Flip to a top left origin and scale the 1024pt canvas to the bitmap.
    context.translateBy(x: 0.0, y: size)
    context.scaleBy(x: size / canvasSize, y: -size / canvasSize)

    let outline = RoundedRectangle(cornerRadius: bodyCornerRadius, style: .continuous).path(in: body).cgPath
    context.addPath(outline)
    context.clip()

    context.saveGState()
    context.translateBy(x: body.minX, y: body.minY)
    context.scaleBy(x: body.width / canvasSize, y: body.height / canvasSize)
    drawArtwork(isSmall: pixels <= maxSmallPixels, in: context)
    context.restoreGState()

    context.setStrokeColor(rim.cgColor)
    context.setLineWidth(rimWidth)
    context.addPath(outline)
    context.strokePath()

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
