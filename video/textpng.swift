// 透明 PNG に文字（背景つきの箱）を描く。字幕と画面表示の重ね合わせ用。
// 使い方: textpng <out.png> <width> <height>   （標準入力に JSON の配列）
// 要素: {"text", "x", "y", "size", "color":[r,g,b,a], "bg":[r,g,b,a], "anchor":"top-left|top-right|bottom-center", "maxWidth"}
import AppKit
import Foundation

struct Item: Decodable {
    let text: String
    let x: Double
    let y: Double
    let size: Double
    let color: [Double]?
    let bg: [Double]?
    let anchor: String?
    let maxWidth: Double?
}

let args = CommandLine.arguments
let out = args[1]
let width = Int(args[2])!
let height = Int(args[3])!
let items = try JSONDecoder().decode([Item].self, from: FileHandle.standardInput.readDataToEndOfFile())

let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8,
                           samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                           bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
let ctx = NSGraphicsContext(bitmapImageRep: rep)!
NSGraphicsContext.current = ctx
// 左上原点で扱う
ctx.cgContext.translateBy(x: 0, y: CGFloat(height))
ctx.cgContext.scaleBy(x: 1, y: -1)

func color(_ c: [Double]?, _ def: NSColor) -> NSColor {
    guard let c = c, c.count == 4 else { return def }
    return NSColor(deviceRed: c[0], green: c[1], blue: c[2], alpha: c[3])
}

for it in items {
    let font = NSFont(name: "HiraginoSans-W6", size: it.size) ?? NSFont.boldSystemFont(ofSize: it.size)
    let para = NSMutableParagraphStyle()
    para.lineBreakMode = .byWordWrapping
    para.lineBreakStrategy = .standard
    let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color(it.color, .white), .paragraphStyle: para]
    let str = NSAttributedString(string: it.text, attributes: attrs)
    let maxW = it.maxWidth ?? Double(width)
    let bounds = str.boundingRect(with: NSSize(width: maxW, height: 10000), options: [.usesLineFragmentOrigin, .usesFontLeading])
    let pad = it.size * 0.4
    let w = ceil(bounds.width) + pad * 2
    let h = ceil(bounds.height) + pad * 2
    var ox = it.x, oy = it.y
    switch it.anchor ?? "top-left" {
    case "top-right": ox = it.x - w
    case "bottom-center": ox = it.x - w / 2; oy = it.y - h
    default: break
    }
    let box = NSRect(x: ox, y: oy, width: w, height: h)
    if let bg = it.bg {
        color(bg, .clear).setFill()
        NSBezierPath(roundedRect: box, xRadius: pad, yRadius: pad).fill()
    }
    // 反転座標系で文字が上下逆にならないよう、flipped な描画コンテキストを使う
    NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx.cgContext, flipped: true)
    str.draw(with: NSRect(x: ox + pad, y: oy + pad, width: maxW, height: bounds.height + 4),
             options: [.usesLineFragmentOrigin, .usesFontLeading])
    NSGraphicsContext.current = ctx
}
NSGraphicsContext.restoreGraphicsState()
try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
