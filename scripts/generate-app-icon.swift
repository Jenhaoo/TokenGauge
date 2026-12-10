#!/usr/bin/env swift
//
// 生成 TokenGauge 的 1024×1024 App 图标（浅色 + 深色两套）。
//
// 用法（在仓库根目录运行）：
//   xcrun swift scripts/generate-app-icon.swift
//   xcrun swift scripts/generate-app-icon.swift /tmp/AppIcon-1024.png /tmp/AppIcon-1024-Dark.png
//
// 两套图标共用同一套几何：所有圆形元素都以画布中心 (512, 512) 为圆心，
// 底纹与圆弧保持同心，只有配色不同。深色版本供 iOS 深色外观使用。
// 只使用 CoreGraphics / CoreText，可在任何 macOS + Xcode 环境重复生成。

import AppKit
import CoreGraphics
import CoreText

let canvas = 1024.0
let center = CGPoint(x: 512, y: 512)

let defaultLightOutput = "Support/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png"
let defaultDarkOutput = "Support/Assets.xcassets/AppIcon.appiconset/AppIcon-1024-Dark.png"
let lightOutputURL = URL(
    fileURLWithPath: CommandLine.arguments.count > 1
        ? CommandLine.arguments[1]
        : defaultLightOutput
)
let darkOutputURL = URL(
    fileURLWithPath: CommandLine.arguments.count > 2
        ? CommandLine.arguments[2]
        : defaultDarkOutput
)

// MARK: - 配色

struct GradientStop {
    let location: CGFloat
    let red: Double
    let green: Double
    let blue: Double
}

struct Palette {
    let gradientStops: [GradientStop]
    let disc: CGColor
    let track: CGColor
    let arc: CGColor
    let dot: CGColor
    let glyph: CGColor
}

func color(_ red: Double, _ green: Double, _ blue: Double, _ alpha: Double = 1) -> CGColor {
    CGColor(srgbRed: red / 255, green: green / 255, blue: blue / 255, alpha: alpha)
}

// 浅色：左上珊瑚红 → 右下紫。颜色取自原图标沿对角线的采样，保留原有色调与中间过渡。
let lightPalette = Palette(
    gradientStops: [
        GradientStop(location: 0.00, red: 238, green: 92, blue: 77),
        GradientStop(location: 0.05, red: 236, green: 91, blue: 83),
        GradientStop(location: 0.10, red: 234, green: 89, blue: 88),
        GradientStop(location: 0.15, red: 232, green: 87, blue: 94),
        GradientStop(location: 0.20, red: 230, green: 86, blue: 99),
        GradientStop(location: 0.25, red: 229, green: 85, blue: 105),
        GradientStop(location: 0.30, red: 227, green: 83, blue: 111),
        GradientStop(location: 0.35, red: 226, green: 82, blue: 117),
        GradientStop(location: 0.40, red: 224, green: 80, blue: 123),
        GradientStop(location: 0.45, red: 222, green: 79, blue: 128),
        GradientStop(location: 0.50, red: 221, green: 78, blue: 134),
        GradientStop(location: 0.55, red: 219, green: 76, blue: 140),
        GradientStop(location: 0.60, red: 207, green: 76, blue: 153),
        GradientStop(location: 0.65, red: 194, green: 75, blue: 164),
        GradientStop(location: 0.70, red: 182, green: 75, blue: 177),
        GradientStop(location: 0.75, red: 169, green: 74, blue: 188),
        GradientStop(location: 0.80, red: 157, green: 74, blue: 201),
        GradientStop(location: 0.85, red: 145, green: 74, blue: 214),
        GradientStop(location: 0.90, red: 132, green: 72, blue: 225),
        GradientStop(location: 0.95, red: 120, green: 72, blue: 238),
        GradientStop(location: 1.00, red: 107, green: 71, blue: 249)
    ],
    disc: color(255, 255, 255, 0.125),
    track: color(255, 255, 255, 0.22),
    arc: color(255, 255, 255),
    dot: color(107, 71, 250),
    glyph: color(255, 255, 255)
)

// 深色：深海军蓝 → 靛蓝，圆弧与字标提亮为冷白，圆点换成亮青色。
// 保持与浅色版相同的明暗层次，小尺寸下仍能分辨底纹、圆弧与字标。
let darkPalette = Palette(
    gradientStops: [
        GradientStop(location: 0.00, red: 10, green: 18, blue: 34),
        GradientStop(location: 0.30, red: 14, green: 23, blue: 50),
        GradientStop(location: 0.60, red: 21, green: 29, blue: 72),
        GradientStop(location: 0.85, red: 27, green: 33, blue: 88),
        GradientStop(location: 1.00, red: 33, green: 37, blue: 100)
    ],
    disc: color(255, 255, 255, 0.09),
    track: color(255, 255, 255, 0.18),
    arc: color(220, 233, 255),
    dot: color(92, 213, 255),
    glyph: color(234, 242, 255)
)

// MARK: - 绘制

/// 将左上角坐标转换为 CoreGraphics 的左下角坐标。
func point(_ x: Double, _ y: Double) -> CGPoint {
    CGPoint(x: x, y: canvas - y)
}

func rect(center: CGPoint, radius: Double) -> CGRect {
    CGRect(
        x: center.x - radius,
        y: canvas - center.y - radius,
        width: radius * 2,
        height: radius * 2
    )
}

func makeIcon(palette: Palette) -> CGImage {
    guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
          let context = CGContext(
            data: nil,
            width: Int(canvas),
            height: Int(canvas),
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
          ) else {
        fatalError("无法创建位图上下文")
    }

    // MARK: 背景渐变（左上 → 右下）

    let gradientColors = palette.gradientStops.map {
        color($0.red, $0.green, $0.blue)
    } as CFArray
    let gradient = CGGradient(
        colorsSpace: colorSpace,
        colors: gradientColors,
        locations: palette.gradientStops.map(\.location)
    )!

    context.drawLinearGradient(
        gradient,
        start: point(0, 0),
        end: point(canvas, canvas),
        options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
    )

    // MARK: 半透明圆形底纹（圆心固定在画布中心）

    let discRadius = 359.0
    context.setFillColor(palette.disc)
    context.fillEllipse(in: rect(center: center, radius: discRadius))

    // MARK: 轨道与进度圆弧

    let ringRadius = 280.0
    let ringWidth = 62.0

    // 完整轨道：只在上半圈露出（下半圈被进度圆弧覆盖）。
    let track = CGMutablePath()
    track.addEllipse(in: rect(center: center, radius: ringRadius))
    context.addPath(track)
    context.setStrokeColor(palette.track)
    context.setLineWidth(ringWidth)
    context.strokePath()

    // 进度弧：下半圈，从右下 45° 经底部到左上 225°。
    let arc = CGMutablePath()
    let startAngle = 45.0
    let endAngle = 225.0
    let steps = 180
    for step in 0...steps {
        let angle = (startAngle + (endAngle - startAngle) * Double(step) / Double(steps)) * .pi / 180
        let location = point(
            center.x + ringRadius * cos(angle),
            center.y + ringRadius * sin(angle)
        )
        if step == 0 {
            arc.move(to: location)
        } else {
            arc.addLine(to: location)
        }
    }
    context.addPath(arc)
    context.setStrokeColor(palette.arc)
    context.setLineWidth(ringWidth)
    context.setLineCap(.round)
    context.strokePath()

    // 弧线终点的圆点（与渐变末端同色系）。
    let dotAngle = startAngle * .pi / 180
    let dotCenter = point(
        center.x + ringRadius * cos(dotAngle),
        center.y + ringRadius * sin(dotAngle)
    )
    context.setFillColor(palette.dot)
    context.fillEllipse(in: CGRect(
        x: dotCenter.x - 18,
        y: dotCenter.y - 18,
        width: 36,
        height: 36
    ))

    // MARK: 居中的 TG 字标

    let font = NSFont.systemFont(ofSize: 150, weight: .bold) as CTFont
    let line = CTLineCreateWithAttributedString(
        NSAttributedString(
            string: "TG",
            attributes: [
                .font: font,
                .foregroundColor: palette.glyph
            ]
        )
    )

    var ascent: CGFloat = 0
    var descent: CGFloat = 0
    var leading: CGFloat = 0
    let textWidth = CTLineGetTypographicBounds(line, &ascent, &descent, &leading)
    let capHeight = CTFontGetCapHeight(font)
    // 让字标的视觉中心（大写字母高度中心）落在画布中心。
    let baselineFromTop = center.y + Double(capHeight) / 2
    context.textMatrix = .identity
    context.textPosition = CGPoint(
        x: center.x - textWidth / 2,
        y: canvas - baselineFromTop
    )
    CTLineDraw(line, context)

    guard let image = context.makeImage() else {
        fatalError("无法生成 CGImage")
    }
    return image
}

// MARK: - 输出 PNG

func writePNG(_ image: CGImage, to url: URL, label: String) throws {
    let bitmap = NSBitmapImageRep(cgImage: image)
    guard let data = bitmap.representation(using: .png, properties: [:]) else {
        fatalError("无法编码 PNG")
    }

    try FileManager.default.createDirectory(
        at: url.deletingLastPathComponent(),
        withIntermediateDirectories: true
    )
    try data.write(to: url)
    print("已生成 \(url.path)（\(Int(canvas))×\(Int(canvas))，\(label)）")
}

try writePNG(makeIcon(palette: lightPalette), to: lightOutputURL, label: "浅色")
try writePNG(makeIcon(palette: darkPalette), to: darkOutputURL, label: "深色")
