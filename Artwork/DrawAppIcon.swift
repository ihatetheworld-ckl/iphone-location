import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!

func color(_ rgb: UInt32, alpha: CGFloat = 1) -> CGColor {
    CGColor(
        red: CGFloat((rgb >> 16) & 255) / 255,
        green: CGFloat((rgb >> 8) & 255) / 255,
        blue: CGFloat(rgb & 255) / 255,
        alpha: alpha
    )
}

func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

func rounded(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ radius: CGFloat) -> CGPath {
    CGPath(
        roundedRect: CGRect(x: x, y: y, width: width, height: height),
        cornerWidth: radius,
        cornerHeight: radius,
        transform: nil
    )
}

func gradient(_ colors: [CGColor]) -> CGGradient {
    CGGradient(colorsSpace: colorSpace, colors: colors as CFArray, locations: nil)!
}

func paint(_ context: CGContext, _ path: CGPath, using fill: CGColor) {
    context.setFillColor(fill)
    context.addPath(path)
    context.fillPath()
}

func paint(_ context: CGContext, _ path: CGPath, using colors: [CGColor],
           from start: CGPoint, to end: CGPoint, rule: CGPathFillRule = .winding) {
    context.saveGState()
    context.addPath(path)
    context.clip(using: rule)
    context.drawLinearGradient(gradient(colors), start: start, end: end,
                               options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    context.restoreGState()
}

func outline(_ context: CGContext, _ path: CGPath, using ink: CGColor, width: CGFloat) {
    context.setStrokeColor(ink)
    context.setLineWidth(width)
    context.setLineCap(.round)
    context.setLineJoin(.round)
    context.addPath(path)
    context.strokePath()
}

func drawTile(in context: CGContext) {
    let face = rounded(94, 90, 836, 836, 186)
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -15), blur: 28, color: color(0x05111E, alpha: 0.37))
    paint(context, face, using: color(0x102133))
    context.restoreGState()

    context.saveGState()
    context.addPath(face)
    context.clip()
    context.drawLinearGradient(gradient([color(0x1A4B59), color(0x132D43), color(0x111B31)]),
                               start: point(225, 67), end: point(805, 962),
                               options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    context.drawRadialGradient(gradient([color(0x43E5C0, alpha: 0.21), color(0x43E5C0, alpha: 0)]),
                               startCenter: point(504, 360), startRadius: 24,
                               endCenter: point(504, 360), endRadius: 492,
                               options: [.drawsBeforeStartLocation])

    let roads = CGMutablePath()
    roads.move(to: point(-47, 390))
    roads.addCurve(to: point(997, 581), control1: point(307, 511), control2: point(668, 337))
    roads.move(to: point(-42, 577))
    roads.addCurve(to: point(997, 758), control1: point(350, 525), control2: point(691, 640))
    roads.move(to: point(161, 955))
    roads.addQuadCurve(to: point(331, 60), control: point(280, 530))
    roads.move(to: point(729, 969))
    roads.addQuadCurve(to: point(856, 60), control: point(764, 429))
    outline(context, roads, using: color(0x8BDACD, alpha: 0.12), width: 3.5)

    let river = CGMutablePath()
    river.move(to: point(12, 739))
    river.addCurve(to: point(330, 720), control1: point(146, 767), control2: point(263, 780))
    river.addCurve(to: point(802, 511), control1: point(449, 614), control2: point(566, 554))
    river.addCurve(to: point(998, 338), control1: point(887, 494), control2: point(926, 448))
    outline(context, river, using: color(0x72DACA, alpha: 0.19), width: 6)
    context.restoreGState()
    outline(context, rounded(96, 92, 832, 832, 184), using: color(0xB9FFF1, alpha: 0.26), width: 3)
}

func drawMark(in context: CGContext) {
    // The lower tip flows into the cable. Punch out the pin's center as a single shape.
    let pin = CGMutablePath()
    pin.move(to: point(512, 218))
    pin.addCurve(to: point(699, 407), control1: point(616, 218), control2: point(699, 303))
    pin.addCurve(to: point(548, 636), control1: point(699, 493), control2: point(626, 563))
    pin.addQuadCurve(to: point(535, 665), control: point(535, 651))
    pin.addLine(to: point(535, 704))
    pin.addLine(to: point(489, 704))
    pin.addLine(to: point(489, 665))
    pin.addQuadCurve(to: point(476, 636), control: point(489, 651))
    pin.addCurve(to: point(325, 407), control1: point(398, 563), control2: point(325, 493))
    pin.addCurve(to: point(512, 218), control1: point(325, 303), control2: point(408, 218))
    pin.closeSubpath()
    pin.addEllipse(in: CGRect(x: 433, y: 326, width: 158, height: 158))

    // A dark inner rim separates the mark from the road detail behind the aperture.
    paint(context, CGPath(ellipseIn: CGRect(x: 423, y: 316, width: 178, height: 178), transform: nil),
          using: color(0x15384A, alpha: 0.84))
    paint(context, pin, using: [color(0xD2FFE9), color(0x68EAD5), color(0x32C8BC)],
          from: point(436, 218), to: point(593, 704), rule: .evenOdd)

    let plug = rounded(433, 689, 158, 118, 34)
    paint(context, plug, using: [color(0x86F1DC), color(0x42D1C5)],
          from: point(433, 688), to: point(594, 806))
    paint(context, rounded(466, 745, 92, 30, 15), using: color(0x142F45))
    paint(context, rounded(488, 756, 48, 7, 3.5), using: color(0xB6FFF0, alpha: 0.72))
}

func render(size: Int) -> CGImage {
    let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8,
                            bytesPerRow: 0, space: colorSpace,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.setAllowsAntialiasing(true)
    context.setShouldAntialias(true)
    context.translateBy(x: 0, y: CGFloat(size))
    context.scaleBy(x: CGFloat(size) / 1024, y: -CGFloat(size) / 1024)
    drawTile(in: context)
    drawMark(in: context)
    return context.makeImage()!
}

enum ArtworkError: Error { case writeFailed(String) }

let iconSet = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: iconSet, withIntermediateDirectories: true)
for baseSize in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let suffix = scale == 1 ? "" : "@2x"
        let name = "icon_\(baseSize)x\(baseSize)\(suffix).png"
        let target = iconSet.appendingPathComponent(name)
        guard let destination = CGImageDestinationCreateWithURL(target as CFURL, UTType.png.identifier as CFString, 1, nil) else {
            throw ArtworkError.writeFailed(name)
        }
        CGImageDestinationAddImage(destination, render(size: baseSize * scale), nil)
        guard CGImageDestinationFinalize(destination) else { throw ArtworkError.writeFailed(name) }
    }
}
