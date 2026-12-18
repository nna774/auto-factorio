// 位置つき PNG 部品を重ねて 1 枚にする。立ち絵の差分合成用。
// 使い方: compose <out.png> <canvasW> <canvasH> <cropX> <cropY> <cropW> <cropH> <outH>
// 標準入力: [{"path", "x", "y"}...]（下から上の順）
import AppKit
import Foundation

struct Part: Decodable { let path: String; let x: Double; let y: Double }

let a = CommandLine.arguments
let out = a[1]
let (cw, ch) = (Int(a[2])!, Int(a[3])!)
let crop = CGRect(x: Double(a[4])!, y: Double(a[5])!, width: Double(a[6])!, height: Double(a[7])!)
let outH = Double(a[8])!
let parts = try JSONDecoder().decode([Part].self, from: FileHandle.standardInput.readDataToEndOfFile())

let space = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(data: nil, width: cw, height: ch, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
for p in parts {
    guard let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: p.path) as CFURL, nil),
          let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else { continue }
    // CG は左下原点
    ctx.draw(img, in: CGRect(x: p.x, y: Double(ch) - p.y - Double(img.height), width: Double(img.width), height: Double(img.height)))
}
let full = ctx.makeImage()!
let cropped = full.cropping(to: crop)!
let scale = outH / crop.height
let ow = Int((crop.width * scale).rounded()), oh = Int(outH)
let octx = CGContext(data: nil, width: ow, height: oh, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                     bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
octx.interpolationQuality = .high
octx.draw(cropped, in: CGRect(x: 0, y: 0, width: ow, height: oh))
let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: out) as CFURL, "public.png" as CFString, 1, nil)!
CGImageDestinationAddImage(dest, octx.makeImage()!, nil)
CGImageDestinationFinalize(dest)
