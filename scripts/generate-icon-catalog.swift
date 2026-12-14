import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

// Raster fallback for system surfaces that fail to render the layered .icon file.
// Reuse the transparent gradient foreground generated from Design/Apple.svg.
let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let source = CGImageSourceCreateWithURL(root.appending(path: "Calories/AppIcon.icon/Assets/apple.png") as CFURL, nil)!
let artwork = CGImageSourceCreateImageAtIndex(source, 0, nil)!
let catalog = root.appending(path: "Calories/Assets.xcassets")
let output = catalog.appending(path: "CaloriesIcon.appiconset")
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
let info: [String: Any] = ["author": "xcode", "version": 1]
try JSONSerialization.data(withJSONObject: ["info": info], options: [.prettyPrinted, .sortedKeys])
    .write(to: catalog.appending(path: "Contents.json"))

func render(pixels: Int, name: String, background: CGColor) throws {
    let context = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8,
        bytesPerRow: pixels * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    context.interpolationQuality = .high
    let rect = CGRect(x: 0, y: 0, width: pixels, height: pixels)
    context.setFillColor(background)
    context.fill(rect)

    context.draw(artwork, in: rect)
    let destination = CGImageDestinationCreateWithURL(output.appending(path: name) as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, context.makeImage()!, nil)
    guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
}

// Xcode derives the installed icon sizes from these universal appearances.
let light = CGColor(srgbRed: 242 / 255, green: 242 / 255, blue: 247 / 255, alpha: 1)
let dark = CGColor(srgbRed: 28 / 255, green: 28 / 255, blue: 30 / 255, alpha: 1)
try render(pixels: 1024, name: "CaloriesIcon.png", background: light)
try render(pixels: 1024, name: "CaloriesIcon-Dark.png", background: dark)
let images: [[String: Any]] = [
    ["idiom": "universal", "platform": "ios", "size": "1024x1024", "filename": "CaloriesIcon.png"],
    ["idiom": "universal", "platform": "ios", "size": "1024x1024", "filename": "CaloriesIcon-Dark.png",
     "appearances": [["appearance": "luminosity", "value": "dark"]]]
]
try JSONSerialization.data(withJSONObject: ["images": images, "info": info], options: [.prettyPrinted, .sortedKeys])
    .write(to: output.appending(path: "Contents.json"))
print("Generated universal Any and Dark appearance icons; Xcode generates the system sizes.")
