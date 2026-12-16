import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// Draw at every Finder size to keep the dial crisp in both the list and icon views.
let output = URL(fileURLWithPath: CommandLine.arguments[1])
let space = CGColorSpace(name: CGColorSpace.sRGB)!
func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> CGColor {
    CGColor(srgbRed: r, green: g, blue: b, alpha: 1)
}

func chunk(_ tag: String, _ payload: Data) -> Data {
    var result = Data(tag.utf8)
    var length = UInt32(payload.count + 8).bigEndian
    withUnsafeBytes(of: &length) { result.append(contentsOf: $0) }
    result.append(payload)
    return result
}

let renditions = [("icp4", 16), ("icp5", 32), ("ic07", 128), ("ic08", 256), ("ic09", 512),
                  ("ic11", 32), ("ic12", 64), ("ic13", 256), ("ic14", 512), ("ic10", 1024)]
var family = Data()
for (tag, size) in renditions {
    let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                        space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.scaleBy(x: CGFloat(size) / 1024, y: CGFloat(size) / 1024)
    let tile = CGPath(roundedRect: CGRect(x: 89, y: 89, width: 846, height: 846),
                      cornerWidth: 188, cornerHeight: 188, transform: nil)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 18, color: CGColor(gray: 0, alpha: 0.28))
    ctx.setFillColor(rgb(0.13, 0.16, 0.15))
    ctx.addPath(tile)
    ctx.fillPath()
    ctx.restoreGState()
    ctx.addPath(tile)
    ctx.clip()
    let gradient = CGGradient(colorsSpace: space,
                              colors: [rgb(0.23, 0.23, 0.22), rgb(0.09, 0.13, 0.12)] as CFArray,
                              locations: [0, 1])!
    ctx.drawLinearGradient(gradient, start: CGPoint(x: 89, y: 935), end: CGPoint(x: 935, y: 89), options: [])
    ctx.setLineWidth(4)
    ctx.setStrokeColor(CGColor(gray: 1, alpha: 0.14))
    ctx.addPath(tile)
    ctx.strokePath()
    ctx.setStrokeColor(rgb(0.57, 0.85, 0.76))
    ctx.setLineWidth(53)
    ctx.setLineCap(.round)
    let center = CGPoint(x: 512, y: 520)
    ctx.addArc(center: center, radius: 249, startAngle: .pi/2, endAngle: -209 * .pi/180, clockwise: true)
    ctx.strokePath()
    let angle = 120.0 * Double.pi / 180
    let dot = CGPoint(x: center.x + 249*cos(angle), y: center.y + 249*sin(angle))
    ctx.setFillColor(rgb(0.91, 0.94, 0.91))
    ctx.fillEllipse(in: CGRect(x: dot.x-30, y: dot.y-30, width: 60, height: 60))
    let png = NSMutableData()
    let dest = CGImageDestinationCreateWithData(png, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
    precondition(CGImageDestinationFinalize(dest))
    family.append(chunk(tag, png as Data))
}
try chunk("icns", family).write(to: output)
