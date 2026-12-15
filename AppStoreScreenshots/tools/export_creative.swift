import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

// Export approved artwork at Apple's exact dimensions as opaque sRGB PNG.
let args = CommandLine.arguments
guard args.count == 5, let w = Int(args[3]), let h = Int(args[4]),
      let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: args[1]) as CFURL, nil),
      let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
      let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
      let context = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8,
                              bytesPerRow: w * 4, space: colorSpace,
                              bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
else { fatalError("Usage: export_creative.swift input output width height") }
let sourceAspect = Double(image.width) / Double(image.height)
let targetAspect = Double(w) / Double(h)
guard abs(sourceAspect / targetAspect - 1) < 0.01 else {
    fatalError("Aspect ratio differs by more than 1%; refusing to distort artwork")
}
context.setFillColor(CGColor(red: 1, green: 0.98, blue: 0.95, alpha: 1))
context.fill(CGRect(x: 0, y: 0, width: w, height: h))
context.interpolationQuality = .high
context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
let out = URL(fileURLWithPath: args[2])
try FileManager.default.createDirectory(at: out.deletingLastPathComponent(), withIntermediateDirectories: true)
let destination = CGImageDestinationCreateWithURL(out as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(destination, context.makeImage()!, nil)
guard CGImageDestinationFinalize(destination) else { fatalError("PNG export failed") }
print(out.path)
