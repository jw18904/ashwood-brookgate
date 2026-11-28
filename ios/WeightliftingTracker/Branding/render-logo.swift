import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

// Usage: render <fontPostScriptName> <canvasPx> <inkWidthFraction> <out.png>
let args = CommandLine.arguments
let fontName = args[1] as CFString
let size = CGFloat(Double(args[2])!)
let fraction = CGFloat(Double(args[3])!)
let outPath = args[4]

let black = CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 1)

func line(pointSize: CGFloat) -> (CTLine, CTFont) {
    let font = CTFontCreateWithName(fontName, pointSize, nil)
    let attrs: [CFString: Any] = [kCTFontAttributeName: font, kCTForegroundColorAttributeName: black]
    let str = CFAttributedStringCreate(nil, "Milo" as CFString, attrs as CFDictionary)!
    return (CTLineCreateWithAttributedString(str), font)
}

// CTFontCreateWithName silently falls back to another font if the name is wrong.
let (_, probeFont) = line(pointSize: 100)
let actual = CTFontCopyPostScriptName(probeFont) as String
guard actual == fontName as String else {
    print("Font not found: \(fontName) (got \(actual))")
    exit(1)
}

let space = CGColorSpace(name: CGColorSpace.sRGB)!
guard let cg = CGContext(data: nil, width: Int(size), height: Int(size), bitsPerComponent: 8,
                         bytesPerRow: 0, space: space,
                         bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else {
    print("no context"); exit(2)
}

// Scale the font so the word's ink width is `fraction` of the canvas.
let (probeLine, _) = line(pointSize: 100)
let probeInk = CTLineGetImageBounds(probeLine, cg)
let (finalLine, _) = line(pointSize: 100 * (size * fraction) / probeInk.width)
let ink = CTLineGetImageBounds(finalLine, cg)

cg.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
cg.fill(CGRect(x: 0, y: 0, width: size, height: size))
cg.textPosition = CGPoint(x: (size - ink.width) / 2 - ink.minX,
                          y: (size - ink.height) / 2 - ink.minY)
CTLineDraw(finalLine, cg)

let image = cg.makeImage()!
let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: outPath) as CFURL,
                                           UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(dest, image, nil)
guard CGImageDestinationFinalize(dest) else { print("write failed"); exit(3) }
