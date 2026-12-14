import AppKit

// Design/Apple.svg is the editable source for every rendition of the brand mark.
// It uses explicit absolute M/C/Z commands; no font or system glyph is required.
let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let source = try Data(contentsOf: root.appending(path: "Design/Apple.svg"))
final class AppleSVG: NSObject, XMLParserDelegate {
    var pathData = ""
    var viewBox: [Double] = []
    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
                qualifiedName qName: String?, attributes: [String: String]) {
        if elementName == "svg" {
            viewBox = (attributes["viewBox"] ?? "").split(separator: " ").compactMap { Double($0) }
        } else if elementName == "path", attributes["id"] == "apple" {
            precondition(attributes["fill-rule"] == "evenodd", "Seed cutouts require even-odd fill")
            pathData = attributes["d"] ?? ""
        }
    }
}
let svg = AppleSVG()
let parser = XMLParser(data: source)
parser.delegate = svg
guard parser.parse(), svg.viewBox == [0, 0, 204, 204], !svg.pathData.isEmpty else {
    fatalError("Expected the apple path in a 204 × 204 SVG")
}
let outline = CGMutablePath()
let scanner = Scanner(string: svg.pathData)
scanner.charactersToBeSkipped = .whitespacesAndNewlines.union(CharacterSet(charactersIn: ","))
func number() -> CGFloat {
    guard let value = scanner.scanDouble(), value.isFinite else { fatalError("Invalid SVG coordinate") }
    return CGFloat(value)
}
while !scanner.isAtEnd {
    guard let command = scanner.scanCharacters(from: .letters) else { fatalError("Missing SVG command") }
    switch command {
    case "M": outline.move(to: CGPoint(x: number(), y: number()))
    case "C":
        let c1 = CGPoint(x: number(), y: number()), c2 = CGPoint(x: number(), y: number())
        outline.addCurve(to: CGPoint(x: number(), y: number()), control1: c1, control2: c2)
    case "Z": outline.closeSubpath()
    default: fatalError("Unsupported SVG command: \(command)")
    }
}
let bounds = outline.boundingBoxOfPath
let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!

func drawTemplate(in context: CGContext, size: CGFloat) {
    let scale = size / max(bounds.width, bounds.height)
    let offsetX = (size - bounds.width * scale) / 2
    let offsetY = (size - bounds.height * scale) / 2
    context.saveGState()
    // SVG has its origin at the top left; Core Graphics uses the bottom left.
    context.translateBy(x: offsetX - bounds.minX * scale,
                        y: size - offsetY + bounds.minY * scale)
    context.scaleBy(x: scale, y: -scale)
    context.setFillColor(CGColor(gray: 0, alpha: 1))
    context.addPath(outline)
    context.drawPath(using: .eoFill)
    context.restoreGState()
}

let size = 1024
let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8,
    bytesPerRow: size * 4, space: colorSpace,
    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
let greenStops: [(offset: CGFloat, rgb: UInt32)] = [
    (0, 0x34C759), (0.35, 0x34C759), (1, 0x4AD968)
]
let colors = greenStops.map { _, rgb in
    CGColor(srgbRed: CGFloat((rgb >> 16) & 255) / 255,
            green: CGFloat((rgb >> 8) & 255) / 255, blue: CGFloat(rgb & 255) / 255, alpha: 1)
}
let gradient = CGGradient(colorsSpace: colorSpace, colors: colors as CFArray,
                          locations: greenStops.map(\.offset))!
let iconScale = CGFloat(size) / 204
let appleOffsetY = -40 / iconScale // Convert icon pixels to SVG units.
context.translateBy(x: 0, y: CGFloat(size))
context.scaleBy(x: iconScale, y: -iconScale)
context.translateBy(x: 0, y: appleOffsetY)
context.addPath(outline)
context.clip(using: .evenOdd)
context.drawLinearGradient(gradient,
                           start: CGPoint(x: bounds.midX, y: bounds.minY),
                           end: CGPoint(x: bounds.midX, y: bounds.maxY),
                           options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
let output = NSBitmapImageRep(cgImage: context.makeImage()!)
try output.representation(using: .png, properties: [:])!
    .write(to: root.appending(path: "Calories/AppIcon.icon/Assets/apple.png"))

// A vector template keeps the seeds and curves sharp in the app and Live Activity.
let catalog = root.appending(path: "Shared/Assets.xcassets")
let asset = catalog.appending(path: "MealApple.imageset")
try FileManager.default.createDirectory(at: asset, withIntermediateDirectories: true)
var mediaBox = CGRect(x: 0, y: 0, width: 24, height: 24)
let consumer = CGDataConsumer(url: asset.appending(path: "MealApple.pdf") as CFURL)!
let pdf = CGContext(consumer: consumer, mediaBox: &mediaBox, nil)!
pdf.beginPDFPage(nil)
drawTemplate(in: pdf, size: 24)
pdf.endPDFPage()
pdf.closePDF()
let info: [String: Any] = ["author": "xcode", "version": 1]
try JSONSerialization.data(withJSONObject: ["info": info], options: [.prettyPrinted, .sortedKeys])
    .write(to: catalog.appending(path: "Contents.json"))
try JSONSerialization.data(withJSONObject: [
    "images": [["filename": "MealApple.pdf", "idiom": "universal"]],
    "info": info,
    "properties": ["preserves-vector-representation": true, "template-rendering-intent": "template"]
], options: [.prettyPrinted, .sortedKeys]).write(to: asset.appending(path: "Contents.json"))

// Standalone full-color SVG, sharing the app icon's geometry and green stops.
let svgStops = greenStops.map { offset, rgb in
    String(format: "      <stop offset=\"%.0f%%\" stop-color=\"#%06X\"/>", offset * 100, rgb)
}.joined(separator: "\n")
let appSVG = """
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 204 204">
  <title>Calories app icon</title>
  <defs>
    <linearGradient id="apple-green" x2="0%" y2="100%">
\(svgStops)
    </linearGradient>
  </defs>
  <rect width="204" height="204" fill="#F2F2F7"/>
  <path fill="url(#apple-green)" fill-rule="evenodd"
    transform="translate(0 \(appleOffsetY))" d="\(svg.pathData)"/>
</svg>

"""
try appSVG.write(to: root.appending(path: "Design/AppIcon.svg"), atomically: true, encoding: .utf8)
print("Generated the green app artwork, vector MealApple and AppIcon.svg from Design/Apple.svg.")
