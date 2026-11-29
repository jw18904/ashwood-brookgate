// Renders the traced Milo figure (milo_figure.json) to PNG.
// Usage: render-figure <figure.json> <canvasPx> <figureHeightFraction> <background: hex or "clear"> <out.png>
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

struct Poly: Decodable { let hole: Bool; let pts: [[Double]] }
struct Figure: Decodable { let width: Double; let height: Double; let polys: [Poly] }

let args = CommandLine.arguments
let figure = try JSONDecoder().decode(Figure.self, from: Data(contentsOf: URL(fileURLWithPath: args[1])))
let size = Int(args[2])!
let fraction = Double(args[3])!
let background = args[4]
let outPath = args[5]

let clear = background == "clear"
let cg = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                   space: CGColorSpace(name: CGColorSpace.sRGB)!,
                   bitmapInfo: (clear ? CGImageAlphaInfo.premultipliedLast : CGImageAlphaInfo.noneSkipLast).rawValue)!

func color(hex: String) -> CGColor {
    let v = UInt32(hex.replacingOccurrences(of: "#", with: ""), radix: 16)!
    return CGColor(srgbRed: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255,
                   blue: CGFloat(v & 0xFF) / 255, alpha: 1)
}

if !clear {
    cg.setFillColor(color(hex: background))
    cg.fill(CGRect(x: 0, y: 0, width: size, height: size))
}

// Scale the figure to `fraction` of the canvas height, centred. Flip y (JSON is top-down).
let k = Double(size) * fraction / figure.height
let ox = (Double(size) - figure.width * k) / 2
let oy = (Double(size) - figure.height * k) / 2
let path = CGMutablePath()
for poly in figure.polys {
    let points = poly.pts.map { CGPoint(x: ox + $0[0] * k, y: Double(size) - (oy + $0[1] * k)) }
    path.addLines(between: points)
    path.closeSubpath()
}
cg.addPath(path)
cg.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 1))
cg.fillPath(using: .evenOdd)

let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: outPath) as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(dest, cg.makeImage()!, nil)
guard CGImageDestinationFinalize(dest) else { print("write failed"); exit(1) }
