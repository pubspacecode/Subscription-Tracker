// Render the shared vector source in top-left coordinates, without store-icon masking.
import AppKit
let source = URL(fileURLWithPath: CommandLine.arguments[1])
let destination = URL(fileURLWithPath: CommandLine.arguments[2])
let size = Int(CommandLine.arguments[3])!
let mode = CommandLine.arguments[4]
let logo = try! JSONSerialization.jsonObject(with: Data(contentsOf: source)) as! [String: Any]
let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
    space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: (mode == "foreground" || mode == "badge" || mode == "play" ? CGImageAlphaInfo.premultipliedLast : CGImageAlphaInfo.noneSkipLast).rawValue)!
context.scaleBy(x: CGFloat(size)/1024, y: CGFloat(size)/1024)
context.translateBy(x: 0, y: 1024)
context.scaleBy(x: 1, y: -1)
if mode == "badge" {
    context.addPath(CGPath(roundedRect: CGRect(x: 0,y: 0,width: 1024,height: 1024), cornerWidth: 280, cornerHeight: 280, transform: nil))
    context.clip()
}
if mode != "foreground" {
    let colors: [CGColor]
    switch mode {
    case "dark": colors = [CGColor(srgbRed: 0.17, green: 0.14, blue: 0.25, alpha: 1), CGColor(srgbRed: 0.065, green: 0.055, blue: 0.10, alpha: 1)]
    case "tinted": colors = [CGColor(gray: 0.14, alpha: 1), CGColor(gray: 0.045, alpha: 1)]
    default: colors = [CGColor(srgbRed: 169.0/255, green: 156.0/255, blue: 1, alpha: 1), CGColor(srgbRed: 99.0/255, green: 82.0/255, blue: 212.0/255, alpha: 1)]
    }
    let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors as CFArray, locations: [0,1])!
    context.drawLinearGradient(gradient, start: CGPoint(x: 60,y: 0), end: CGPoint(x: 960,y: 1024), options: [.drawsBeforeStartLocation,.drawsAfterEndLocation])
}
let ink = mode == "dark" ? CGColor(srgbRed: 0.76, green: 0.71, blue: 1, alpha: 1) : CGColor(gray: 1, alpha: 1)
context.setStrokeColor(ink); context.setFillColor(ink)
context.setLineWidth(logo["strokeWidth"] as! CGFloat); context.setLineCap(.round); context.setLineJoin(.round)
let regex = try! NSRegularExpression(pattern: "[MLCZ]|-?[0-9]+(?:\\.[0-9]+)?")
for item in logo["paths"] as! [[String:String]] {
    let data = item["d"]!
    let tokens = regex.matches(in: data, range: NSRange(data.startIndex..., in: data)).map { String(data[Range($0.range, in: data)!]) }
    var index = 0
    let path = CGMutablePath()
    func number() -> CGFloat { defer { index += 1 }; return CGFloat(Double(tokens[index])!) }
    while index < tokens.count {
        let command = tokens[index]; index += 1
        switch command {
        case "M": path.move(to: CGPoint(x: number(),y: number()))
        case "L": path.addLine(to: CGPoint(x: number(),y: number()))
        case "C":
            let a = CGPoint(x: number(),y: number()), b = CGPoint(x: number(),y: number()), c = CGPoint(x: number(),y: number())
            path.addCurve(to: c, control1: a, control2: b)
        case "Z": path.closeSubpath()
        default: fatalError("Unsupported vector command")
        }
    }
    context.addPath(path)
    if item["style"] == "fill" { context.fillPath() } else { context.strokePath() }
}
let image = context.makeImage()!
let rep = NSBitmapImageRep(cgImage: image)
try! rep.representation(using: .png, properties: [:])!.write(to: destination)
