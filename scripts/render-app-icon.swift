import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let folder = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let catalog = try JSONSerialization.jsonObject(with: Data(contentsOf: folder.appendingPathComponent("Contents.json"))) as! [String: Any]
let images = catalog["images"] as! [[String: String]]

func color(_ rgb: UInt32) -> CGColor {
    CGColor(red: CGFloat(rgb >> 16) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
            blue: CGFloat(rgb & 255) / 255, alpha: 1)
}

for entry in images {
    let size = Int(entry["size"]!.split(separator: "x")[0])! * Int(entry["scale"]!.dropLast())!
    let canvas = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                           space: CGColorSpace(name: CGColorSpace.sRGB)!,
                           bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let scale = CGFloat(size) / 128
    canvas.translateBy(x: 0, y: CGFloat(size))
    canvas.scaleBy(x: scale, y: -scale)
    let green: UInt32 = 0xc0edcf
    let tile = CGPath(roundedRect: CGRect(x: 6, y: 6, width: 116, height: 116),
                      cornerWidth: 27, cornerHeight: 27, transform: nil)
    canvas.addPath(tile)
    canvas.setFillColor(color(0x183b33))
    canvas.setStrokeColor(color(0x477563))
    canvas.setLineWidth(2)
    canvas.drawPath(using: .fillStroke)
    canvas.setLineCap(.round)
    canvas.setLineJoin(.round)
    canvas.setLineWidth(7)
    func stroke(_ points: [CGPoint], _ rgb: UInt32) {
        canvas.setStrokeColor(color(rgb))
        canvas.addLines(between: points)
        canvas.strokePath()
    }
    stroke([CGPoint(x: 57, y: 28), CGPoint(x: 71, y: 28)], green)
    stroke([CGPoint(x: 64, y: 28), CGPoint(x: 64, y: 37)], green)
    stroke([CGPoint(x: 84, y: 40), CGPoint(x: 90, y: 34)], green)
    canvas.strokeEllipse(in: CGRect(x: 33, y: 39, width: 62, height: 62))
    canvas.setStrokeColor(color(0xffcf80))
    canvas.addArc(center: CGPoint(x: 64, y: 70), radius: 31, startAngle: -.pi / 2,
                  endAngle: -0.26, clockwise: false)
    canvas.strokePath()
    stroke([CGPoint(x: 64, y: 55), CGPoint(x: 64, y: 71), CGPoint(x: 74, y: 78)], 0xf5fbf6)
    let file = folder.appendingPathComponent(entry["filename"]!)
    let output = CGImageDestinationCreateWithURL(file as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(output, canvas.makeImage()!, nil)
    precondition(CGImageDestinationFinalize(output))
}
