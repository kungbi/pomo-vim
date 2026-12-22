// Render the install window in points. The icons and their labels belong to Finder.
import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

let resources = URL(fileURLWithPath: CommandLine.arguments[1])
let output = URL(fileURLWithPath: CommandLine.arguments[2])
let width = 620, height = 400
let space = CGColorSpace(name: CGColorSpace.sRGB)!

func rgb(_ value: Int, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(colorSpace: space, components: [
        CGFloat(value >> 16) / 255, CGFloat(value >> 8 & 255) / 255,
        CGFloat(value & 255) / 255, alpha
    ])!
}

func asset(_ file: String) -> CGImage {
    let src = CGImageSourceCreateWithURL(resources.appendingPathComponent(file) as CFURL, nil)!
    return CGImageSourceCreateImageAtIndex(src, 0, nil)!
}

let sky = asset("sky0.png")
let cat = asset("stargazer.png")
func render(_ scale: Int) {
    let c = CGContext(data: nil, width: width * scale, height: height * scale,
                      bitsPerComponent: 8, bytesPerRow: 0, space: space,
                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    c.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
    c.interpolationQuality = .none
    func rect(_ x: Int, _ y: Int, _ w: Int, _ h: Int) -> CGRect {
        CGRect(x: x, y: height - y - h, width: w, height: h)
    }
    func pixel(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ color: Int, _ alpha: CGFloat = 1) {
        c.setFillColor(rgb(color,alpha))
        c.fill(rect(x,y,w,h))
    }
    func glow(_ x: Int, _ y: Int, _ radius: CGFloat, _ color: Int, _ alpha: CGFloat) {
        let center = CGPoint(x: x, y: height-y)
        let gradient = CGGradient(colorsSpace: space, colors: [rgb(color,alpha),rgb(color,0)] as CFArray, locations: nil)!
        c.drawRadialGradient(gradient, startCenter: center, startRadius: 0,
                             endCenter: center, endRadius: radius, options: [])
    }

    // Extend the quiet band of night sky between the moon and the treeline.
    pixel(0,0,width,height,0x161627)
    c.draw(sky.cropping(to: CGRect(x: 0,y: 0,width: 336,height: 57))!, in: rect(-26,0,672,114))
    c.draw(sky.cropping(to: CGRect(x: 0,y: 57,width: 336,height: 99))!, in: rect(-26,160,672,198))
    pixel(0,114,width,46,0x36305d)
    let tint = CGGradient(colorsSpace: space, colors: [
        rgb(0x221e40,0),rgb(0x211d41,0.8),rgb(0x26224c,0.87),rgb(0x332a5c,0)
    ] as CFArray, locations: [0,0.24,0.56,1])!
    c.drawLinearGradient(tint, start: CGPoint(x: 0,y: height-90), end: CGPoint(x: 0,y: height-246), options: [])
    // Leave a quiet foreground below the scene for Finder's optional path bar.
    let fade = CGGradient(colorsSpace: space, colors: [rgb(0x161627,0),rgb(0x161627)] as CFArray, locations: nil)!
    c.drawLinearGradient(fade, start: CGPoint(x: 0,y: height-328), end: CGPoint(x: 0,y: height-358), options: [])
    glow(158,180,88,0xb48aff,0.28)
    glow(462,180,88,0x6bafff,0.20)
    for (x,y) in [(50,125),(75,206),(226,211),(258,146),(340,225),(400,136),(522,120),(578,160),(25,181),(291,249),(375,190)] {
        pixel(x,y,2,2,0xdfc1ff,0.58)
    }
    for (x,y) in [(212,50),(406,50),(44,159),(545,215)] {
        pixel(x-4,y,10,2,0xdab7ff)
        pixel(x,y-5,2,12,0xdab7ff)
        pixel(x-1,y-1,4,4,0xffefc2)
    }
    c.draw(cat, in: rect(481,292,cat.width*2,cat.height*2))

    // Finder draws dark filenames over picture backgrounds.
    for x in [158,462] {
        func plaque(y: Int, color: Int) {
            pixel(x-58,y-12,116,24,color)
            pixel(x-62,y-8,124,16,color)
            pixel(x-60,y-10,120,20,color)
        }
        plaque(y:252, color:0x3e355d)
        plaque(y:249, color:0xeadfff)
        pixel(x-55,238,110,1,0xfff6fb)
    }

    func label(_ parts: [(String, Int)], _ name: String, _ size: CGFloat, _ baseline: Int) {
        let attr = NSMutableAttributedString()
        for (string,color) in parts {
            attr.append(NSAttributedString(string: string, attributes: [
                .init(kCTFontAttributeName as String): CTFontCreateWithName(name as CFString,size,nil),
                .init(kCTForegroundColorAttributeName as String): rgb(color)
            ]))
        }
        let line = CTLineCreateWithAttributedString(attr)
        let length = CTLineGetTypographicBounds(line,nil,nil,nil)
        c.textPosition = CGPoint(x: round((CGFloat(width)-length)/2), y: CGFloat(height-baseline))
        CTLineDraw(line,c)
    }
    label([("Pomo",0xfff3ed),("Vim",0x8df5ce)],"Menlo-Bold",33,64)
    label([("PomoVim을 오른쪽 폴더로 드래그하세요",0xe1ddff)],"AppleSDGothicNeo-Medium",15,95)
    glow(312,180,52,0xdd95ff,0.14)
    for (i,x) in [264,276,288].enumerated() {
        pixel(x,177,6,6,0xd7bcff,CGFloat(i+1)*0.25)
    }
    pixel(300,177,49,6,0xffd2df)
    for i in 1...4 {
        for sign in [-1,1] {
            pixel(343-i*4,177+sign*i*4,8,6,0xffd2df)
        }
    }

    let url = output.appendingPathComponent("scene-\(scale)x.tiff")
    let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.tiff.identifier as CFString, 1,nil)!
    let options: [CFString:Any] = [kCGImagePropertyDPIWidth:72*scale, kCGImagePropertyDPIHeight:72*scale,
                                 kCGImagePropertyTIFFDictionary:[kCGImagePropertyTIFFCompression:5]]
    CGImageDestinationAddImage(dest,c.makeImage()!,options as CFDictionary)
    precondition(CGImageDestinationFinalize(dest))
}
render(1)
render(2)
