#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation

let canvasSize = 1024
let width = CGFloat(canvasSize)
let height = CGFloat(canvasSize)

let scriptURL = URL(fileURLWithPath: CommandLine.arguments[0]).standardizedFileURL
let projectRoot = scriptURL.deletingLastPathComponent().deletingLastPathComponent()
let outputURL = projectRoot.appendingPathComponent("Resources/AppIcon.png")

func rgba(_ hex: UInt32, _ alpha: CGFloat = 1.0) -> CGColor {
    let r = CGFloat((hex >> 16) & 0xFF) / 255.0
    let g = CGFloat((hex >> 8) & 0xFF) / 255.0
    let b = CGFloat(hex & 0xFF) / 255.0
    return CGColor(colorSpace: CGColorSpaceCreateDeviceRGB(), components: [r, g, b, alpha])!
}

func makeGradient(_ colors: [CGColor], _ locations: [CGFloat]) -> CGGradient {
    CGGradient(
        colorsSpace: CGColorSpaceCreateDeviceRGB(),
        colors: colors as CFArray,
        locations: locations
    )!
}

func makeSquirclePath(rect: CGRect, cornerRadius: CGFloat) -> CGPath {
    let path = CGMutablePath()
    path.addRoundedRect(in: rect, cornerWidth: cornerRadius, cornerHeight: cornerRadius)
    return path
}

func makeMouseBodyPath(centerX: CGFloat, centerY: CGFloat, bodyWidth: CGFloat, bodyHeight: CGFloat) -> CGPath {
    // Pulsar X2-inspired symmetrical ultralight gaming mouse contour (CG coords: +Y is up)
    let hw = bodyWidth * 0.5
    let hh = bodyHeight * 0.5
    let topY = centerY + hh
    let bottomY = centerY - hh

    let p = CGMutablePath()
    // Start at top center
    p.move(to: CGPoint(x: centerX, y: topY))
    // Right front corner down to right waist
    p.addCurve(
        to: CGPoint(x: centerX + hw * 0.90, y: centerY + hh * 0.36),
        control1: CGPoint(x: centerX + hw * 0.62, y: topY),
        control2: CGPoint(x: centerX + hw * 0.88, y: centerY + hh * 0.72)
    )
    // Right subtle ergonomic waist curve to wider rear flare
    p.addCurve(
        to: CGPoint(x: centerX + hw * 0.97, y: centerY - hh * 0.32),
        control1: CGPoint(x: centerX + hw * 0.84, y: centerY + hh * 0.08),
        control2: CGPoint(x: centerX + hw * 0.96, y: centerY - hh * 0.08)
    )
    // Right rear down to bottom center
    p.addCurve(
        to: CGPoint(x: centerX, y: bottomY),
        control1: CGPoint(x: centerX + hw * 0.99, y: centerY - hh * 0.76),
        control2: CGPoint(x: centerX + hw * 0.64, y: bottomY)
    )
    // Bottom center up to left rear flare
    p.addCurve(
        to: CGPoint(x: centerX - hw * 0.97, y: centerY - hh * 0.32),
        control1: CGPoint(x: centerX - hw * 0.64, y: bottomY),
        control2: CGPoint(x: centerX - hw * 0.99, y: centerY - hh * 0.76)
    )
    // Left waist (clean side profile showcasing Mouse 4 & 5)
    p.addCurve(
        to: CGPoint(x: centerX - hw * 0.90, y: centerY + hh * 0.36),
        control1: CGPoint(x: centerX - hw * 0.96, y: centerY - hh * 0.08),
        control2: CGPoint(x: centerX - hw * 0.84, y: centerY + hh * 0.08)
    )
    // Left front corner back to top center
    p.addCurve(
        to: CGPoint(x: centerX, y: topY),
        control1: CGPoint(x: centerX - hw * 0.88, y: centerY + hh * 0.72),
        control2: CGPoint(x: centerX - hw * 0.62, y: topY)
    )
    p.closeSubpath()
    return p
}

guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
      let ctx = CGContext(
        data: nil,
        width: canvasSize,
        height: canvasSize,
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
ctx.clear(CGRect(x: 0, y: 0, width: width, height: height))

// 1. macOS HIG Squircle (824x824 centered at 100,100 with radius 185)
let squircleRect = CGRect(x: 100, y: 100, width: 824, height: 824)
let squirclePath = makeSquirclePath(rect: squircleRect, cornerRadius: 185)

// Outer icon drop shadow
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -18), blur: 32, color: rgba(0x000000, 0.44))
ctx.addPath(squirclePath)
ctx.setFillColor(rgba(0x161B24))
ctx.fillPath()
ctx.restoreGState()

// Clip everything inside the squircle
ctx.saveGState()
ctx.addPath(squirclePath)
ctx.clip()

// 2. Background obsidian-slate gradient
let bgGradient = makeGradient(
    [rgba(0x2B3445), rgba(0x1A202B), rgba(0x10141C)],
    [0.0, 0.55, 1.0]
)
ctx.drawLinearGradient(
    bgGradient,
    start: CGPoint(x: width * 0.5, y: squircleRect.maxY),
    end: CGPoint(x: width * 0.5, y: squircleRect.minY),
    options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
)

// Subtle top-center studio overhead glow
let overheadGlow = makeGradient(
    [rgba(0x7B95C2, 0.22), rgba(0x7B95C2, 0.0)],
    [0.0, 1.0]
)
ctx.drawRadialGradient(
    overheadGlow,
    startCenter: CGPoint(x: 520, y: 785),
    startRadius: 0,
    endCenter: CGPoint(x: 520, y: 745),
    endRadius: 520,
    options: [.drawsAfterEndLocation]
)

// Faint precision grid dots for subtle hardware/gaming utility texture
ctx.saveGState()
ctx.setFillColor(rgba(0xFFFFFF, 0.032))
let dotSpacing: CGFloat = 46
for x in stride(from: squircleRect.minX + 42, through: squircleRect.maxX - 30, by: dotSpacing) {
    for y in stride(from: squircleRect.minY + 42, through: squircleRect.maxY - 30, by: dotSpacing) {
        ctx.fillEllipse(in: CGRect(x: x - 1.4, y: y - 1.4, width: 2.8, height: 2.8))
    }
}
ctx.restoreGState()

// Mouse geometry (shifted slightly right to optically balance protruding left thumb buttons)
let mouseCX: CGFloat = 538
let mouseCY: CGFloat = 510
let mouseW: CGFloat = 336
let mouseH: CGFloat = 556
let mouseBody = makeMouseBodyPath(centerX: mouseCX, centerY: mouseCY, bodyWidth: mouseW, bodyHeight: mouseH)

// 3. Ambient colored bounce glow from Mouse 5 (cyan, upper) and Mouse 4 (amber, lower)
let cyanSideCenter = CGPoint(x: mouseCX - mouseW * 0.50, y: mouseCY + 94)
let amberSideCenter = CGPoint(x: mouseCX - mouseW * 0.50, y: mouseCY - 38)

let bgCyanGlow = makeGradient(
    [rgba(0x38E8FF, 0.36), rgba(0x38E8FF, 0.10), rgba(0x38E8FF, 0.0)],
    [0.0, 0.45, 1.0]
)
ctx.drawRadialGradient(
    bgCyanGlow,
    startCenter: cyanSideCenter,
    startRadius: 0,
    endCenter: CGPoint(x: cyanSideCenter.x - 40, y: cyanSideCenter.y + 8),
    endRadius: 270,
    options: [.drawsAfterEndLocation]
)

let bgAmberGlow = makeGradient(
    [rgba(0xFFB547, 0.34), rgba(0xFFB547, 0.09), rgba(0xFFB547, 0.0)],
    [0.0, 0.45, 1.0]
)
ctx.drawRadialGradient(
    bgAmberGlow,
    startCenter: amberSideCenter,
    startRadius: 0,
    endCenter: CGPoint(x: amberSideCenter.x - 40, y: amberSideCenter.y - 8),
    endRadius: 260,
    options: [.drawsAfterEndLocation]
)

// Subtle signal pulse arcs radiating left from the two side buttons
func drawPulseArc(center: CGPoint, radius: CGFloat, startDeg: CGFloat, endDeg: CGFloat, color: CGColor, lineWidth: CGFloat) {
    ctx.saveGState()
    ctx.setStrokeColor(color)
    ctx.setLineWidth(lineWidth)
    ctx.setLineCap(.round)
    ctx.addArc(
        center: center,
        radius: radius,
        startAngle: startDeg * .pi / 180.0,
        endAngle: endDeg * .pi / 180.0,
        clockwise: false
    )
    ctx.strokePath()
    ctx.restoreGState()
}

let cyanArcCenter = CGPoint(x: cyanSideCenter.x - 10, y: cyanSideCenter.y)
drawPulseArc(center: cyanArcCenter, radius: 66, startDeg: 145, endDeg: 215, color: rgba(0x63F0FF, 0.55), lineWidth: 10)
drawPulseArc(center: cyanArcCenter, radius: 108, startDeg: 152, endDeg: 208, color: rgba(0x63F0FF, 0.25), lineWidth: 8)

let amberArcCenter = CGPoint(x: amberSideCenter.x - 10, y: amberSideCenter.y)
drawPulseArc(center: amberArcCenter, radius: 66, startDeg: 145, endDeg: 215, color: rgba(0xFFC25C, 0.55), lineWidth: 10)
drawPulseArc(center: amberArcCenter, radius: 108, startDeg: 152, endDeg: 208, color: rgba(0xFFC25C, 0.25), lineWidth: 8)

// 4. Hero side thumb buttons (drawn slightly behind the main shell edge for embedded hardware realism)
struct SideButtonSpec {
    let rect: CGRect
    let topColor: CGColor
    let bottomColor: CGColor
    let glowColor: CGColor
    let highlightColor: CGColor
}

let sideButtons: [SideButtonSpec] = [
    // Mouse 5 (Forward / Upper) — Electric Cyan
    SideButtonSpec(
        rect: CGRect(x: 344, y: 554, width: 62, height: 102),
        topColor: rgba(0x95F8FF),
        bottomColor: rgba(0x0CB7EA),
        glowColor: rgba(0x38E8FF, 0.85),
        highlightColor: rgba(0xFFFFFF, 0.72)
    ),
    // Mouse 4 (Back / Lower) — Warm Amber-Gold
    SideButtonSpec(
        rect: CGRect(x: 344, y: 422, width: 62, height: 102),
        topColor: rgba(0xFFE08C),
        bottomColor: rgba(0xEE8A12),
        glowColor: rgba(0xFFB547, 0.85),
        highlightColor: rgba(0xFFFFFF, 0.70)
    )
]

for btn in sideButtons {
    let radius = btn.rect.width * 0.42
    let path = CGPath(roundedRect: btn.rect, cornerWidth: radius, cornerHeight: radius, transform: nil)

    // Outer luminous glow
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: -6, height: 0), blur: 30, color: btn.glowColor)
    ctx.addPath(path)
    ctx.setFillColor(btn.bottomColor)
    ctx.fillPath()
    ctx.restoreGState()

    // Gradient capsule fill
    ctx.saveGState()
    ctx.addPath(path)
    ctx.clip()
    let grad = makeGradient([btn.topColor, btn.bottomColor], [0.0, 1.0])
    ctx.drawLinearGradient(
        grad,
        start: CGPoint(x: btn.rect.minX, y: btn.rect.maxY),
        end: CGPoint(x: btn.rect.maxX, y: btn.rect.minY),
        options: []
    )

    // Crisp left-edge specular highlight strip
    let specRect = CGRect(x: btn.rect.minX + 6, y: btn.rect.minY + 14, width: 10, height: btn.rect.height - 28)
    let specPath = CGPath(roundedRect: specRect, cornerWidth: 5, cornerHeight: 5, transform: nil)
    ctx.addPath(specPath)
    ctx.setFillColor(btn.highlightColor)
    ctx.fillPath()
    ctx.restoreGState()
}

// 5. Mouse body drop shadow
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -24), blur: 48, color: rgba(0x000000, 0.65))
ctx.addPath(mouseBody)
ctx.setFillColor(rgba(0x232832))
ctx.fillPath()
ctx.restoreGState()

// 6. Mouse shell shading (clipped to body)
ctx.saveGState()
ctx.addPath(mouseBody)
ctx.clip()

// Main matte charcoal-graphite vertical gradient
let bodyGrad = makeGradient(
    [rgba(0x525B6C), rgba(0x313845), rgba(0x1E232C), rgba(0x171B22)],
    [0.0, 0.42, 0.80, 1.0]
)
ctx.drawLinearGradient(
    bodyGrad,
    start: CGPoint(x: mouseCX - 40, y: mouseCY + mouseH * 0.5),
    end: CGPoint(x: mouseCX + 40, y: mouseCY - mouseH * 0.5),
    options: []
)

// Subtle sculpted crown highlight along the palm dome
let crownGlow = makeGradient(
    [rgba(0x9BA9C2, 0.24), rgba(0x9BA9C2, 0.0)],
    [0.0, 1.0]
)
ctx.drawRadialGradient(
    crownGlow,
    startCenter: CGPoint(x: mouseCX + 14, y: mouseCY - 40),
    startRadius: 0,
    endCenter: CGPoint(x: mouseCX + 8, y: mouseCY - 60),
    endRadius: 245,
    options: [.drawsAfterEndLocation]
)

// Subtle cyan & amber rim light bleeding onto the left matte shell edge
let shellCyanBounce = makeGradient(
    [rgba(0x38E8FF, 0.34), rgba(0x38E8FF, 0.0)],
    [0.0, 1.0]
)
ctx.drawRadialGradient(
    shellCyanBounce,
    startCenter: CGPoint(x: mouseCX - mouseW * 0.46, y: 605),
    startRadius: 0,
    endCenter: CGPoint(x: mouseCX - mouseW * 0.43, y: 605),
    endRadius: 112,
    options: [.drawsAfterEndLocation]
)

let shellAmberBounce = makeGradient(
    [rgba(0xFFB547, 0.32), rgba(0xFFB547, 0.0)],
    [0.0, 1.0]
)
ctx.drawRadialGradient(
    shellAmberBounce,
    startCenter: CGPoint(x: mouseCX - mouseW * 0.46, y: 473),
    startRadius: 0,
    endCenter: CGPoint(x: mouseCX - mouseW * 0.43, y: 473),
    endRadius: 112,
    options: [.drawsAfterEndLocation]
)

// Subtle recessed horizontal separation line behind main click triggers
ctx.saveGState()
let splitY: CGFloat = mouseCY + 106
let splitPath = CGMutablePath()
splitPath.move(to: CGPoint(x: mouseCX - mouseW * 0.52, y: splitY))
splitPath.addQuadCurve(
    to: CGPoint(x: mouseCX + mouseW * 0.52, y: splitY),
    control: CGPoint(x: mouseCX, y: splitY - 18)
)
ctx.addPath(splitPath)
ctx.setStrokeColor(rgba(0x0B0E14, 0.55))
ctx.setLineWidth(4.5)
ctx.strokePath()
ctx.restoreGState()

// Center click divider seam (top edge to behind scroll wheel)
ctx.saveGState()
ctx.move(to: CGPoint(x: mouseCX, y: mouseCY + mouseH * 0.52))
ctx.addLine(to: CGPoint(x: mouseCX, y: splitY - 9))
ctx.setStrokeColor(rgba(0x0B0E14, 0.72))
ctx.setLineWidth(5.0)
ctx.strokePath()
ctx.restoreGState()

// Subtle highlight on upper primary buttons for crisp bevel
ctx.saveGState()
let leftClickShine = makeGradient(
    [rgba(0xFFFFFF, 0.14), rgba(0xFFFFFF, 0.0)],
    [0.0, 1.0]
)
ctx.drawRadialGradient(
    leftClickShine,
    startCenter: CGPoint(x: mouseCX - 62, y: mouseCY + 205),
    startRadius: 0,
    endCenter: CGPoint(x: mouseCX - 55, y: mouseCY + 185),
    endRadius: 110,
    options: [.drawsAfterEndLocation]
)
ctx.drawRadialGradient(
    leftClickShine,
    startCenter: CGPoint(x: mouseCX + 62, y: mouseCY + 205),
    startRadius: 0,
    endCenter: CGPoint(x: mouseCX + 55, y: mouseCY + 185),
    endRadius: 110,
    options: [.drawsAfterEndLocation]
)
ctx.restoreGState()

// Anodized dark recess around scroll wheel
let wheelWellRect = CGRect(x: mouseCX - 28, y: mouseCY + 124, width: 56, height: 122)
let wheelWellPath = CGPath(roundedRect: wheelWellRect, cornerWidth: 28, cornerHeight: 28, transform: nil)
ctx.addPath(wheelWellPath)
ctx.setFillColor(rgba(0x0F1218, 0.92))
ctx.fillPath()

// Sleek metallic scroll wheel
let wheelRect = CGRect(x: mouseCX - 19, y: mouseCY + 134, width: 38, height: 102)
let wheelPath = CGPath(roundedRect: wheelRect, cornerWidth: 19, cornerHeight: 19, transform: nil)
ctx.saveGState()
ctx.addPath(wheelPath)
ctx.clip()
let wheelGrad = makeGradient(
    [rgba(0x1D222B), rgba(0x6D778A), rgba(0x363D4A), rgba(0x14171E)],
    [0.0, 0.32, 0.68, 1.0]
)
ctx.drawLinearGradient(
    wheelGrad,
    start: CGPoint(x: wheelRect.midX, y: wheelRect.maxY),
    end: CGPoint(x: wheelRect.midX, y: wheelRect.minY),
    options: []
)
// Fine tactile knurling lines
ctx.setStrokeColor(rgba(0x0A0C10, 0.48))
ctx.setLineWidth(3.0)
for y in stride(from: wheelRect.minY + 12, through: wheelRect.maxY - 12, by: 10.0) {
    ctx.move(to: CGPoint(x: wheelRect.minX + 4, y: y))
    ctx.addLine(to: CGPoint(x: wheelRect.maxX - 4, y: y))
}
ctx.strokePath()
ctx.restoreGState()

// Subtle inner shell rim light
ctx.saveGState()
ctx.addPath(mouseBody)
ctx.setStrokeColor(rgba(0xDCE6F7, 0.24))
ctx.setLineWidth(6.0)
ctx.strokePath()
ctx.restoreGState()

// Subtle minimal status dot near lower palm (echoing ultralight wireless aesthetic)
let dotRect = CGRect(x: mouseCX - 7, y: mouseCY - 178, width: 14, height: 14)
ctx.saveGState()
ctx.setFillColor(rgba(0x9BAAC4, 0.26))
ctx.fillEllipse(in: dotRect)
ctx.restoreGState()

ctx.restoreGState() // end mouse shell clip

// Crisp outer edge hairline around the mouse body
ctx.saveGState()
ctx.addPath(mouseBody)
ctx.setStrokeColor(rgba(0x090C11, 0.68))
ctx.setLineWidth(3.0)
ctx.strokePath()
ctx.restoreGState()

// 7. Crisp inner glass rim stroke inside squircle (macOS native polish)
ctx.saveGState()
let rimRect = squircleRect.insetBy(dx: 2, dy: 2)
let rimPath = makeSquirclePath(rect: rimRect, cornerRadius: 183)
ctx.addPath(rimPath)
ctx.replacePathWithStrokedPath()
ctx.setLineWidth(4.0)
ctx.clip()
let rimGrad = makeGradient(
    [rgba(0xFFFFFF, 0.24), rgba(0xFFFFFF, 0.06), rgba(0x000000, 0.22)],
    [0.0, 0.45, 1.0]
)
ctx.drawLinearGradient(
    rimGrad,
    start: CGPoint(x: width * 0.5, y: squircleRect.maxY),
    end: CGPoint(x: width * 0.5, y: squircleRect.minY),
    options: []
)
ctx.restoreGState()

ctx.restoreGState() // end squircle clip

guard let cgImage = ctx.makeImage() else {
    fatalError("Failed to create CGImage")
}

let rep = NSBitmapImageRep(cgImage: cgImage)
rep.size = NSSize(width: canvasSize, height: canvasSize)
guard let pngData = rep.representation(using: .png, properties: [:]) else {
    fatalError("Failed to encode PNG")
}

try FileManager.default.createDirectory(at: outputURL.deletingLastPathComponent(), withIntermediateDirectories: true)
try pngData.write(to: outputURL, options: .atomic)
print("Generated \(outputURL.path)")
