#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation

guard CommandLine.arguments.count >= 2 else {
    fputs("Usage: generate-icon.swift <output.iconset>\n", stderr)
    exit(1)
}

let outputDir = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)

let specs: [(name: String, px: Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]

func renderIcon(size: Int) -> Data {
    let s = CGFloat(size)
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    guard let ctx = CGContext(
        data: nil,
        width: size,
        height: size,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else {
        fatalError("Failed to create CGContext")
    }

    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)
    ctx.interpolationQuality = .high

    // 1. Apple macOS Squircle Container
    let inset = s * 0.088
    let cardRect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let cornerRadius = cardRect.width * 0.228
    let squirclePath = CGPath(roundedRect: cardRect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)

    // Soft ambient drop shadow
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.022), blur: s * 0.045, color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.30))
    ctx.addPath(squirclePath)
    ctx.setFillColor(CGColor(red: 0.07, green: 0.14, blue: 0.30, alpha: 1))
    ctx.fillPath()
    ctx.restoreGState()

    // Background Gradient (Deep Cobalt -> Vibrant System Blue -> Cyan Glow)
    ctx.saveGState()
    ctx.addPath(squirclePath)
    ctx.clip()

    let bgColors = [
        CGColor(red: 0.04, green: 0.10, blue: 0.24, alpha: 1.0),
        CGColor(red: 0.06, green: 0.36, blue: 0.86, alpha: 1.0),
        CGColor(red: 0.14, green: 0.62, blue: 1.00, alpha: 1.0)
    ] as CFArray
    if let grad = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0.0, 0.56, 1.0]) {
        ctx.drawLinearGradient(
            grad,
            start: CGPoint(x: cardRect.minX, y: cardRect.minY),
            end: CGPoint(x: cardRect.maxX, y: cardRect.maxY),
            options: []
        )
    }

    // Subtle radial highlight at top-left
    let glowColors = [
        CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.22),
        CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.0)
    ] as CFArray
    if let glow = CGGradient(colorsSpace: colorSpace, colors: glowColors, locations: [0.0, 1.0]) {
        let center = CGPoint(x: cardRect.midX - cardRect.width * 0.12, y: cardRect.maxY - cardRect.height * 0.12)
        ctx.drawRadialGradient(glow, startCenter: center, startRadius: 0, endCenter: center, endRadius: cardRect.width * 0.68, options: [])
    }

    // Inner glass specular border
    ctx.addPath(squirclePath)
    ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.28))
    ctx.setLineWidth(max(1.0, s * 0.012))
    ctx.strokePath()
    ctx.restoreGState()

    // 2. Back Stacked Card (subtle layered history depth)
    let backCardW = s * 0.44
    let backCardH = s * 0.50
    let backCardRect = CGRect(
        x: (s - backCardW) / 2 + s * 0.055,
        y: (s - backCardH) / 2 - s * 0.035,
        width: backCardW,
        height: backCardH
    )
    let backPath = CGPath(roundedRect: backCardRect, cornerWidth: s * 0.055, cornerHeight: s * 0.055, transform: nil)
    ctx.saveGState()
    ctx.addPath(backPath)
    ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.24))
    ctx.fillPath()
    ctx.restoreGState()

    // 3. Front Frosted Glass Clipboard Sheet
    let boardW = s * 0.46
    let boardH = s * 0.55
    let boardRect = CGRect(
        x: (s - boardW) / 2 - s * 0.025,
        y: (s - boardH) / 2 - s * 0.03,
        width: boardW,
        height: boardH
    )
    let boardPath = CGPath(roundedRect: boardRect, cornerWidth: s * 0.062, cornerHeight: s * 0.062, transform: nil)

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.02), blur: s * 0.035, color: CGColor(red: 0.02, green: 0.06, blue: 0.18, alpha: 0.34))
    ctx.addPath(boardPath)
    ctx.setFillColor(CGColor(red: 0.98, green: 0.99, blue: 1.0, alpha: 0.96))
    ctx.fillPath()
    ctx.restoreGState()

    // 4. Precision Top Clipboard Clasp
    let claspW = s * 0.22
    let claspH = s * 0.082
    let claspRect = CGRect(
        x: boardRect.midX - claspW / 2,
        y: boardRect.maxY - claspH * 0.52,
        width: claspW,
        height: claspH
    )
    let claspPath = CGPath(roundedRect: claspRect, cornerWidth: claspH * 0.45, cornerHeight: claspH * 0.45, transform: nil)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.01), blur: s * 0.02, color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.22))
    ctx.addPath(claspPath)
    ctx.setFillColor(CGColor(red: 0.09, green: 0.18, blue: 0.38, alpha: 1.0))
    ctx.fillPath()
    ctx.restoreGState()

    // Inner metallic highlight on clasp
    let claspHole = CGRect(
        x: claspRect.midX - claspW * 0.22,
        y: claspRect.midY - claspH * 0.16,
        width: claspW * 0.44,
        height: claspH * 0.32
    )
    ctx.addPath(CGPath(roundedRect: claspHole, cornerWidth: claspHole.height / 2, cornerHeight: claspHole.height / 2, transform: nil))
    ctx.setFillColor(CGColor(red: 0.46, green: 0.78, blue: 1.0, alpha: 0.95))
    ctx.fillPath()

    // 5. Crisp Minimalist Snippet Lines inside Board
    let lineX = boardRect.minX + boardRect.width * 0.16
    let lineH = max(1.5, s * 0.036)
    let lineSpecs: [(yFrac: CGFloat, wFrac: CGFloat, color: CGColor)] = [
        (0.66, 0.56, CGColor(red: 0.08, green: 0.42, blue: 0.95, alpha: 0.90)),
        (0.50, 0.68, CGColor(red: 0.14, green: 0.22, blue: 0.36, alpha: 0.30)),
        (0.35, 0.52, CGColor(red: 0.14, green: 0.22, blue: 0.36, alpha: 0.22)),
        (0.20, 0.40, CGColor(red: 0.14, green: 0.22, blue: 0.36, alpha: 0.18))
    ]
    for spec in lineSpecs {
        let rect = CGRect(
            x: lineX,
            y: boardRect.minY + boardRect.height * spec.yFrac,
            width: boardRect.width * spec.wFrac,
            height: lineH
        )
        let p = CGPath(roundedRect: rect, cornerWidth: lineH / 2, cornerHeight: lineH / 2, transform: nil)
        ctx.addPath(p)
        ctx.setFillColor(spec.color)
        ctx.fillPath()
    }

    // 6. Luminous Amber Favorite Badge at Bottom-Right
    let badgeDiameter = s * 0.225
    let badgeRect = CGRect(
        x: boardRect.maxX - badgeDiameter * 0.62,
        y: boardRect.minY - badgeDiameter * 0.18,
        width: badgeDiameter,
        height: badgeDiameter
    )
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.014), blur: s * 0.025, color: CGColor(red: 0.0, green: 0.0, blue: 0.0, alpha: 0.26))
    ctx.addEllipse(in: badgeRect)
    ctx.setFillColor(CGColor(red: 1.0, green: 0.62, blue: 0.04, alpha: 1.0))
    ctx.fillPath()
    ctx.restoreGState()

    // 5-Point Star inside Favorite Badge
    let starCenter = CGPoint(x: badgeRect.midX, y: badgeRect.midY)
    let outerR = badgeDiameter * 0.30
    let innerR = badgeDiameter * 0.13
    let starPath = CGMutablePath()
    for i in 0..<10 {
        let angle = CGFloat.pi / 2 + CGFloat(i) * (CGFloat.pi / 5)
        let r = (i % 2 == 0) ? outerR : innerR
        let pt = CGPoint(x: starCenter.x + cos(angle) * r, y: starCenter.y + sin(angle) * r)
        if i == 0 {
            starPath.move(to: pt)
        } else {
            starPath.addLine(to: pt)
        }
    }
    starPath.closeSubpath()
    ctx.addPath(starPath)
    ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.98))
    ctx.fillPath()

    guard let cgImg = ctx.makeImage() else {
        fatalError("Failed to create CGImage")
    }
    let rep = NSBitmapImageRep(cgImage: cgImg)
    guard let pngData = rep.representation(using: .png, properties: [:]) else {
        fatalError("Failed to encode PNG")
    }
    return pngData
}

for spec in specs {
    let data = renderIcon(size: spec.px)
    let fileURL = outputDir.appendingPathComponent(spec.name)
    try data.write(to: fileURL)
}
print("Generated \(specs.count) iconset PNGs in \(outputDir.path)")
