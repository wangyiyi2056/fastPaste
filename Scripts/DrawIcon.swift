import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!

func color(_ hex: UInt32, alpha: CGFloat = 1) -> CGColor {
    CGColor(
        srgbRed: CGFloat((hex >> 16) & 255) / 255,
        green: CGFloat((hex >> 8) & 255) / 255,
        blue: CGFloat(hex & 255) / 255,
        alpha: alpha
    )
}

func rounded(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, radius: CGFloat) -> CGPath {
    CGPath(
        roundedRect: CGRect(x: x, y: y, width: width, height: height),
        cornerWidth: radius,
        cornerHeight: radius,
        transform: nil
    )
}

func fill(_ context: CGContext, _ path: CGPath, with tint: CGColor) {
    context.setFillColor(tint)
    context.addPath(path)
    context.fillPath()
}

func shade(
    _ context: CGContext, _ path: CGPath, _ firstColor: CGColor, _ lastColor: CGColor,
    from start: CGPoint, to end: CGPoint
) {
    let gradient = CGGradient(colorsSpace: colorSpace, colors: [firstColor, lastColor] as CFArray, locations: [0, 1])!
    context.saveGState()
    context.addPath(path)
    context.clip()
    context.drawLinearGradient(gradient, start: start, end: end, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    context.restoreGState()
}

func outline(_ context: CGContext, _ path: CGPath, with tint: CGColor, width: CGFloat) {
    context.setStrokeColor(tint)
    context.setLineWidth(width)
    context.addPath(path)
    context.strokePath()
}

func drawIcon(in context: CGContext) {
    let tile = rounded(76, 76, 872, 872, radius: 211)
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -13), blur: 26, color: color(0x101A4C, alpha: 0.33))
    fill(context, tile, with: color(0x2143BC))
    context.restoreGState()

    shade(
        context, tile, color(0x638DFF), color(0x2427A4),
        from: CGPoint(x: 228, y: 966), to: CGPoint(x: 815, y: 83)
    )
    outline(context, rounded(82, 82, 860, 860, radius: 205), with: color(0xD6E5FF, alpha: 0.26), width: 4)

    // The raised card peeks out behind the active clipboard item.
    context.saveGState()
    context.translateBy(x: 469, y: 565)
    context.rotate(by: .pi / 22)
    let history = rounded(-231, -175, 462, 350, radius: 70)
    shade(context, history, color(0xCFDEFF), color(0x719CF6), from: CGPoint(x: -85, y: 174), to: CGPoint(x: 50, y: -126))
    outline(context, rounded(-229, -173, 458, 346, radius: 68), with: color(0xF1FAFF, alpha: 0.39), width: 4)
    context.restoreGState()

    let sheet = rounded(284, 280, 498, 359, radius: 69)
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -17), blur: 31, color: color(0x15216E, alpha: 0.42))
    fill(context, sheet, with: color(0xF8FAFF))
    context.restoreGState()
    shade(
        context, sheet, color(0xFFFFFF), color(0xDEEAFF),
        from: CGPoint(x: 407, y: 647), to: CGPoint(x: 621, y: 272)
    )
    outline(context, rounded(287, 283, 492, 353, radius: 66), with: color(0xFFFFFF, alpha: 0.76), width: 4)

    fill(context, rounded(365, 477, 216, 39, radius: 19.5), with: color(0x4159C9))
    fill(context, rounded(365, 401, 169, 39, radius: 19.5), with: color(0x748BE0))

    // Curved terminals read as a text insertion caret beside the document lines.
    let caret = CGMutablePath()
    caret.move(to: CGPoint(x: 630, y: 553))
    caret.addQuadCurve(to: CGPoint(x: 667, y: 534), control: CGPoint(x: 655, y: 550))
    caret.addQuadCurve(to: CGPoint(x: 704, y: 553), control: CGPoint(x: 679, y: 550))
    caret.move(to: CGPoint(x: 667, y: 534))
    caret.addLine(to: CGPoint(x: 667, y: 385))
    caret.move(to: CGPoint(x: 630, y: 366))
    caret.addQuadCurve(to: CGPoint(x: 667, y: 385), control: CGPoint(x: 655, y: 369))
    caret.addQuadCurve(to: CGPoint(x: 704, y: 366), control: CGPoint(x: 679, y: 369))
    context.saveGState()
    context.setLineCap(.round)
    context.setLineJoin(.round)
    outline(context, caret, with: color(0x2849EC), width: 29)
    context.restoreGState()
}

enum IconError: Error {
    case missingOutputPath
    case failedToRender(Int)
}

func renderPNG(size: Int) throws -> Data {
    guard let context = CGContext(
        data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
        space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else {
        throw IconError.failedToRender(size)
    }
    let scale = CGFloat(size) / 1024
    context.scaleBy(x: scale, y: scale)
    drawIcon(in: context)
    let data = NSMutableData()
    guard let image = context.makeImage(),
          let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil)
    else {
        throw IconError.failedToRender(size)
    }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else {
        throw IconError.failedToRender(size)
    }
    return data as Data
}

// Each ICNS record starts with a four-byte type and its total length in big-endian order.
func iconRecord(_ type: String, containing data: Data) -> Data {
    var record = Data(type.utf8)
    var length = UInt32(data.count + 8).bigEndian
    withUnsafeBytes(of: &length) { record.append(contentsOf: $0) }
    record.append(data)
    return record
}

guard (2...3).contains(CommandLine.arguments.count) else {
    throw IconError.missingOutputPath
}

let output = URL(fileURLWithPath: CommandLine.arguments[1])
let master = try renderPNG(size: 1024)
let iconTypes = [
    ("icp4", 16), ("icp5", 32), ("ic11", 32), ("ic12", 64),
    ("ic07", 128), ("ic08", 256), ("ic13", 256),
    ("ic09", 512), ("ic14", 512), ("ic10", 1024)
]
var iconRecords = Data()
for (type, size) in iconTypes {
    let image = size == 1024 ? master : try renderPNG(size: size)
    iconRecords.append(iconRecord(type, containing: image))
}
try iconRecord("icns", containing: iconRecords).write(to: output, options: .atomic)
if CommandLine.arguments.count == 3 {
    let png = URL(fileURLWithPath: CommandLine.arguments[2])
    try master.write(to: png, options: .atomic)
}
