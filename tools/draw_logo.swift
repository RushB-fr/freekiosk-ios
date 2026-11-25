// Redraws the FreeKiosk logo (freekiosk/src/assets/images/logo.png) as vector shapes, so the app icon
// and the in-app logo are sharp at any size. Geometry measured on the 512 px original.
// Usage: draw_logo <out.png> <canvas px> <logo px>   (white background, logo centred)
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let a = CommandLine.arguments
let canvas = Int(a[2])!, logoPx = Double(a[3])!
let ctx = CGContext(data: nil, width: canvas, height: canvas, bitsPerComponent: 8, bytesPerRow: 0,
                    space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
ctx.fill(CGRect(x: 0, y: 0, width: canvas, height: canvas))

// Work in the original's 512 space, y down.
let s = logoPx / 512, o = (Double(canvas) - logoPx) / 2
ctx.translateBy(x: o, y: Double(canvas) - o)
ctx.scaleBy(x: s, y: -s)

let blue = CGColor(srgbRed: 1 / 255, green: 115 / 255, blue: 229 / 255, alpha: 1)
let white = CGColor(red: 1, green: 1, blue: 1, alpha: 1)
func rounded(_ r: CGRect, _ radius: CGFloat) -> CGPath { CGPath(roundedRect: r, cornerWidth: radius, cornerHeight: radius, transform: nil) }

// Tablet body, screen, home button.
ctx.setFillColor(blue); ctx.addPath(rounded(CGRect(x: 111, y: 76, width: 290, height: 360), 31)); ctx.fillPath()
ctx.setFillColor(white); ctx.addPath(rounded(CGRect(x: 136, y: 108, width: 240, height: 270), 15.5)); ctx.fillPath()
ctx.fillEllipse(in: CGRect(x: 256 - 13.5, y: 407.5 - 13.5, width: 27, height: 27))

// Padlock: open shackle (stroked, round caps), body, keyhole.
ctx.setStrokeColor(blue); ctx.setLineWidth(24); ctx.setLineCap(.round)
let p = CGMutablePath()
p.move(to: CGPoint(x: 210.5, y: 232))
p.addLine(to: CGPoint(x: 210.5, y: 204.5))
// Ends just before horizontal: with the round cap, the right leg stops at y = 213 like the original.
p.addArc(center: CGPoint(x: 256, y: 204.5), radius: 45.5, startAngle: .pi, endAngle: 2 * .pi - 0.0785, clockwise: false)
ctx.addPath(p); ctx.strokePath()
ctx.setFillColor(blue); ctx.addPath(rounded(CGRect(x: 184, y: 224, width: 145, height: 109), 17)); ctx.fillPath()
ctx.setFillColor(white)
ctx.fillEllipse(in: CGRect(x: 256 - 14, y: 253, width: 28, height: 28))
ctx.addPath(rounded(CGRect(x: 250, y: 262, width: 12, height: 42), 6)); ctx.fillPath()

let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: a[1]) as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
print(CGImageDestinationFinalize(dest) ? "ok \(a[1])" : "failed")
