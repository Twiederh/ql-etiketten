import AppKit
let ziel = CommandLine.arguments[1]
for (n, g) in [16, 32, 128, 256, 512].flatMap({ [("icon_\($0)x\($0)", $0), ("icon_\($0)x\($0)@2x", $0 * 2)] }) {
    let s = CGFloat(g) / 1024, c = CGContext(data: nil, width: g, height: g, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.scaleBy(x: s, y: s)
    func eck(_ r: CGRect, _ e: CGFloat) { c.addPath(CGPath(roundedRect: r, cornerWidth: e, cornerHeight: e, transform: nil)); c.fillPath() }
    c.setFillColor(CGColor(srgbRed: 0.16, green: 0.36, blue: 0.62, alpha: 1)); eck(CGRect(x: 100, y: 100, width: 824, height: 824), 185)
    c.setFillColor(gray: 1, alpha: 1); eck(CGRect(x: 200, y: 330, width: 624, height: 364), 40)
    c.setFillColor(gray: 0.1, alpha: 1)
    var x: CGFloat = 260
    for (i, b) in [18, 12, 30, 12, 18, 30, 12, 24, 12, 30, 18, 12, 24, 12, 30, 12, 18, 30, 12, 24, 18, 12, 24, 18].enumerated() { if i % 2 == 0 { c.fill(CGRect(x: x, y: 450, width: CGFloat(b), height: 184)) }; x += CGFloat(b) * 1.12 }
    eck(CGRect(x: 260, y: 385, width: 330, height: 34), 17)
    let r = NSBitmapImageRep(cgImage: c.makeImage()!)
    try! r.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(ziel)/\(n).png"))
}
