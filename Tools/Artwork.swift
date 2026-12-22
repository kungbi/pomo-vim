// Original pixel artwork. Coordinates are measured from the top left.
import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

typealias RGB = UInt32

func blend(_ a: RGB, _ b: RGB, _ amount: Double) -> RGB {
    let t = min(256, max(0, Int(256 * amount)))
    var c: RGB = 0
    for s in [0, 8, 16] {
        let x = Int((a >> s) & 255), y = Int((b >> s) & 255)
        c |= RGB((x * (256 - t) + y * t) >> 8) << s
    }
    return c
}

struct Bitmap {
    let w: Int, h: Int
    var pixels: [RGB]
    init(_ w: Int, _ h: Int) {
        self.w = w
        self.h = h
        pixels = .init(repeating: 0, count: w*h)
    }
    mutating func dot(_ x: Int, _ y: Int, _ c: RGB) {
        if x >= 0 && y >= 0 && x < w && y < h { pixels[y*w+x] = c | 0xff000000 }
    }
    mutating func line(_ x: Int, _ y: Int, _ width: Int, _ c: RGB) {
        for i in 0..<max(0,width) { dot(x+i, y, c) }
    }
    mutating func sprite(_ x: Int, _ y: Int, _ rows: [String], _ colors: [Character: RGB]) {
        for (j, row) in rows.enumerated() {
            for (i, ch) in row.enumerated() {
                if let c = colors[ch] { dot(x+i, y+j, c) }
            }
        }
    }
    func save(_ file: String) {
        let bytes = pixels.withUnsafeBytes { Data($0) }
        let provider = CGDataProvider(data: bytes as CFData)!
        let img = CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32,
            bytesPerRow: 4*w, space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: [.byteOrder32Little, CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue)],
            provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
        let out = CGImageDestinationCreateWithURL(URL(fileURLWithPath: file) as CFURL, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(out,img,nil)
        precondition(CGImageDestinationFinalize(out))
    }
}

struct Dice {
    private var seed: UInt64 = 121951
    mutating func roll(_ n: Int) -> Int {
        seed = seed &* 6364136223846793005 &+ 1442695040888963407
        return Int(seed >> 32) % max(1,n)
    }
}

let tomato = [
    "............gg......",
    ".....ggg...gg.......",
    "......ggghh..gggg...",
    "....rr..hhhgggg.....",
    "...rrrrhggghrrrrr...",
    "..rpprgggrrgggrrrs..",
    ".rpwwprrrrrrrrrrrrs.",
    ".rpwprrrrrrrrrrrrrs.",
    ".rprrrrrrrrrrrrrrrs.",
    ".rrrrrrrrrrrrrrrrrs.",
    ".rrrrddrrrrrrddrrrs.",
    ".rrrrddrrrrrrddrrss.",
    ".rrpprrrrddrrrrppss.",
    "..rrrrrrrrrrrrrrss..",
    "..srrrrrrrrrrrrsss..",
    "...ssrrrrrrrrssss...",
    "....ssssssssssss....",
    "......bbbbbbbb......"
]
let fruit: [Character: RGB] = ["g":0x63DF9B,"h":0xAAFFA0,"r":0xFF6B80,"p":0xFFA6A5,
                              "s":0xE44970,"b":0xAC345D,"w":0xFFF2D9,"d":0x392138]

func sleepingCat(_ awake: Bool) -> Bitmap {
    var b = Bitmap(47,22)
    let palette: [Character: RGB] = ["o":0x111120,"s":0x5C5787,"v":0x938AC2,"h":0xC2B9E8,
                                     "p":0xff91b5,"w":0xFFE5BC,"d":0x2F2C4B]
    let face = awake ? "...ovvvddvvvvvddvvvo." : "...ovvvooovvvooovvvo."
    b.sprite(0,4, [
        "...........ooooooo...............",
        "........oooohhhhhhooooo..........",
        "......oohhsshhsshhsshhhoo.......",
        ".....ohvvvssvvssvvssvvvvho......",
        "....ohvvvvvsvvvsvvvvvvvvvvo.....",
        "...ohvvvvvvvvvvvvvvvvvvvvvvo....",
        "...ovvvvvvvvvvvvvvvvvvvvvvvvo...",
        "..ohvvvvvvvvvvvvvvvvvvvvvvvvo...",
        "..ovvssssssssvvvvvvvvvvvvvvvvo..",
        "..ossoooooooosssvvvvvvvvvvvvso..",
        "...oohhhhhhhhooosssssssssssso...",
        "..ohhvvsvvsvvvhhooooooooooooo...",
        "..ovsvvsvvsvvvsso...............",
        "...ossssssssssso................",
        "....ooooooooooo................."
    ], palette)
    b.sprite(24,1, [
        "....oo..........oo...",
        "....oho........oho...",
        "....ohhoooooooohoo...",
        "....ohphhhhhhhhpho...",
        "...ohhvvsvvvsvvvvho..",
        "...ohvvvsvvvsvvvvvo..",
        "..ohvvvvvvvvvvvvvvvo.",
        "..ovvvvvvvvvvvvvvvvo.",
        awake ? "..ovvvvddvvvvvddvvvo." : "..ovvvvvvvvvvvvvvvvo.",
        face,
        "...ovppvvvvdvvvvppvo.",
        "....osvvvvdvdvvvvso..",
        ".....ossssssssssso...",
        "...ooohhhooooohhhooo.",
        "...ohvvvvo..ohvvvvvo.",
        "....ooooo....oooooo.."
    ],palette)
    return b
}

func landscape(_ variant: Int) -> Bitmap {
    var image = Bitmap(336,156)
    var rng = Dice()
    let stops: [(Int,RGB)] = [(0,0x232136),(46,0x2D294D),(77,0x494078),
        (97,0x8362A7),(110,0xD687AD),(118,0xFFAD9C),(132,0xA582B6),(156,0x464469)]
    func sky(_ y: Int) -> RGB {
        let k = stops.firstIndex { $0.0 > y } ?? stops.count-1
        let (a,u) = stops[k-1], (b,v) = stops[k]
        return blend(u,v,Double(y-a)/Double(b-a))
    }
    for y in 0..<156 {
        for x in 0..<336 {
            let r = hypot(Double(x-274),Double(y-35))
            let sun = exp(-pow((Double(x)-177)/87,2) - pow((Double(y)-119)/20,2))
            let base = blend(sky(y),0xffb891,sun * 0.65)
            let halo = r < 16 ? 0.125 : r < 21 ? 0.07 : r < 28 ? 0.035 : 0
            let c = blend(base,0xFFD5A2,halo)
            image.dot(x,y,c)
        }
    }
    for _ in 0..<198 {
        let x = rng.roll(336), y = rng.roll(96)
        if (x > 80 && x < 256 && y > 7 && y < 92) || hypot(Double(x-274),Double(y-35)) < 18 { continue }
        let star = [RGB(0x9D8FC0),0xAB99D8,0xFFF5E4,0xFBAFC8,0x93DFED][rng.roll(5)]
        image.dot(x,y,blend(sky(y),star,0.25+Double(rng.roll(7))/10))
    }
    for (x,y) in [(25,47),(83,21),(57,66),(246,19),(309,59),(301,15),(86,77),(249,75),(15,9)] {
        image.dot(x,y-1,0xE3C2FB)
        image.line(x-1,y,3,0xFFEAC9)
        image.dot(x,y+1,0xDEBCFF)
        if x % 2 == 1 { image.dot(x,y-2,0x8A78B8); image.dot(x,y+2,0x8A78B8) }
    }
    for (x,y,len) in [(46,39,24),(224,31,13),(288,78,15)] {
        for i in 0..<len {
            image.dot(x+i,y-i/2,blend(0xFFD1E3,sky(y-i/2),Double(i)/Double(len)))
        }
        image.line(x-1,y,2,0xffeddb)
    }
    // A cutout crescent and low rosy cirrus.
    for y in -12...12 {
        for x in -12...12 where x*x+y*y <= 144 && (x-5)*(x-5)+(y+4)*(y+4) > 116 {
            image.dot(x+274,y+35, y > 9 ? 0xFFCE9C : 0xFFE6B3)
        }
    }
    for (x,y,l) in [(-15,59,54),(277,58,70),(39,80,56),(245,84,64),(-4,89,112),
                    (212,97,80),(67,99,97),(139,104,91),(9,73,33),(304,70,60)] {
        let c = blend(sky(y),0xFF96AD,Double(y-30)/152)
        for j in 0..<l/3 {
            let a = rng.roll(l), b = rng.roll(7)
            image.line(x+a,y-b/2,1+rng.roll(14),blend(c,sky(y),Double(b)/10))
            if j % 2 == 0 { image.line(x+a-4,y+2+rng.roll(3),2+rng.roll(22),blend(c,sky(y),0.42)) }
        }
    }

    func contour(_ knots: [(Int,Int)], _ x: Int) -> Int {
        let k = knots.firstIndex { $0.0 > x } ?? (knots.count-1)
        let (a,b) = knots[k-1], (c,d) = knots[k]
        return b+(x-a)*(d-b)/(c-a)
    }
    let far = [(0,79),(32,88),(52,81),(79,98),(96,88),(111,101),(125,96),(150,111),
               (165,109),(174,114),(199,104),(210,107),(244,87),(256,97),(280,81),(308,92),(336,75)]
    let mid = [(0,83),(21,87),(35,93),(48,91),(67,102),(83,98),(111,112),(140,116),
               (153,121),(176,122),(191,118),(210,116),(226,107),(237,111),(274,93),(286,96),(316,79),(336,83)]
    let near = [(0,85),(41,101),(60,103),(87,114),(112,119),(142,126),(196,126),
                (222,119),(241,118),(255,111),(280,108),(301,96),(336,87)]
    for (layer,knots) in [far,mid,near].enumerated() {
        let c: RGB = [0x775894,0x51477E,0x36365F][layer]
        let lit: RGB = [0xB276A6,0x735996,0x484676][layer]
        for x in 0..<336 {
            let y = contour(knots,x) + rng.roll(3)-1
            let sunward = (contour(knots, min(335,x+5)) > y) == (x < 170)
            let length = (sunward ? 5 : 1)+rng.roll(4)
            for j in y...128 {
                image.dot(x,j,sunward && j-y < length ? blend(lit,c,Double(j-y)/Double(length)) : c)
            }
            if layer == 2 {
                image.dot(x,y-1,c)
                if rng.roll(3)==0 { image.dot(x,y-2,c) }
            }
        }
    }
    // The lake reflects the sunset between wooded banks.
    for y in 126..<156 {
        for x in 0..<336 {
            let distance = abs(Double(x-172)+Double(rng.roll(18)-9))
            let ratio = max(0,1-distance/75)
            let still = blend(0x59509A,0x292E59,Double(y-126)/32)
            image.dot(x,y,blend(still,0xEF98BF,ratio*(0.82-Double(y-126)/45)))
        }
        for _ in 0..<13 {
            let x = 91 + rng.roll(155)
            image.line(x,y,rng.roll(12)+1,blend(image.pixels[y*336+x],0xC6B0FC,0.23))
        }
        if rng.roll(4) != 0 {
            image.line(158+rng.roll(25),y,2+rng.roll(12),blend(0xFFCDAC,0x9D77B3,Double(y-126)/30))
        }
    }

    func pine(_ canvas: inout Bitmap, _ x: Int, _ y: Int, _ h: Int, _ color: RGB) {
        for j in 0..<h {
            let size = j > (h*9/10) ? 1 : j*(h/7+2)/h
            let width = Double(size) * (0.55+Double((j+2) % (h/6+1))/Double(h/6+1)*0.72)
            let r = Int(width)
            canvas.line(x-r,y-h+j,2*r+1,color)
            if j%4 == 0 && j > 3 { canvas.line(x-r-1,y-h+j,2*r+3,color) }
        }
        canvas.dot(x,y-h-1,color)
    }

    let bank = [(0,103),(34,115),(65,119),(90,124),(108,128),(128,130),
                (145,133),(157,135),(191,135),(211,131),(225,126),(265,120),(297,110),(336,101)]
    let land = [(0,114),(33,124),(69,129),(88,130),(102,134),(115,137),(127,139),
                (137,145),(156,146),(170,160),(189,152),(206,149),(215,145),(227,142),
                (243,138),(251,135),(275,130),(301,124),(336,118)]
    for x in 0..<336 where x < 144 || x > 203 {
        let y = contour(bank,x)
        let c: RGB = 0x27294F
        for j in y..<134 { image.dot(x,j,c) }
        if x%3 == 0 {
            pine(&image,x,y+1,4+rng.roll(3+abs(171-x)/10),c)
        }
    }
    for x in 0..<336 {
        let y = contour(land,x)
        guard y < 156 else { continue }
        for j in y..<156 { image.dot(x,j,0x181C36) }
        image.dot(x,y,0x473865)
        if rng.roll(3) == 0 { image.line(x,y-1,1+rng.roll(3),0x614873) }
        if rng.roll(5) == 0 { image.line(x,y+3,1+rng.roll(3),0x2d294C) }
    }
    // Cabin, chimney smoke and warm windows.
    let cabin = [
        "......rrr...................",
        "......ddd...................",
        "......ddd...................",
        "......ddd..hhhhhhhhhhh......",
        ".....hhhhhhsssssssssssh.....",
        "....hhrrssshsssssssssssh....",
        "...hhsddsdsdhsssssssssssh...",
        "..hhsddffddddhsssssssssssh..",
        ".hhsdddyfdddddhsssssssssssh.",
        "hhdddbbbbbbbdddhdddddddddddh",
        "dddbbrbbbbbbbrbddbbbbbbbbbbd",
        "..dbbbdddbbbbbdbdbbbbbbbbbd.",
        "..dbwbdwdbwwbbdbdbwwbwwwbbd.",
        "..dbybdydbyybbdbdbyybyyybbd.",
        "..dbbbdbdbbbbbdbdbbbbbbbbbd.",
        "..ddddddddddddddddddddddddd."
    ]
    for i in 0..<11 {
        let x = 84 + i/3 - i/7
        image.line(x,113-i,1+i/3,blend(0xD1A9D7,0x55477E,Double(i)/11))
    }
    image.sprite(77,115,cabin,["d":0x161A34,"b":0x59334A,"r":0xB96360,"h":0xEB8A82,
                              "s":0x653E63,"f":0xFFBA6E,"w":0xFFF29F,"y":0xFFA356])
    for i in 0..<20 {
        image.line(84+i+rng.roll(5),131+i/3,1+rng.roll(4),i<10 ? 0xB76469 : 0x835071)
    }
    for (x,y,h) in [(10,132,61),(28,130,36),(39,131,49),(52,135,27),(68,134,36),(74,132,19),
                    (116,138,14),(223,145,16),(236,142,24),(250,138,20),(264,138,45),
                    (278,135,35),(292,137,61),(306,138,48),(324,134,70),(334,136,52)] {
        pine(&image,x,y,h,0x171B36)
    }
    for x in 0..<336 where x<141 || x>208 {
        let y = 155-Int(pow(Double(abs(x-170))/170,2)*21)-rng.roll(5)
        for j in y..<156 { image.dot(x,j,0x111529) }
        if rng.roll(3)==0 { image.dot(x,y-1,0x302b50) }
        if rng.roll(10)==0 { image.dot(x,y-4-rng.roll(7),0xFFC184) }
    }
    for i in image.pixels.indices {
        let c = image.pixels[i]
        let r = Int(c>>16 & 255), g = Int(c>>8 & 255), b = Int(c & 255)
        if variant == 1 { image.pixels[i] = 0xFF000000 | blend(c,0x405374,0.17) }
        if variant == 2 {
            image.pixels[i] = 0xFF000000 | RGB(r*68/100)<<16 | RGB(min(255,g+b/9))<<8 | RGB(min(255,b+b/9))
        }
    }
    return image
}

@main enum Artwork {
    static func main() {
        let dir = CommandLine.arguments[1]
        let icons = CommandLine.arguments[2]
        for n in 0...2 { landscape(n).save("\(dir)/sky\(n).png") }
        for n in 0...2 { moonLake(n).save("\(dir)/mini-sky\(n).png") }
        stargazer(false).save("\(dir)/stargazer.png")
        stargazer(true).save("\(dir)/stargazer-closed.png")
        sleepingCat(false).save("\(dir)/cat.png")
        sleepingCat(true).save("\(dir)/awake.png")
        var logo = Bitmap(20,20)
        logo.sprite(0,1,tomato,fruit)
        logo.save("\(dir)/fruit.png")
        var contents = Data()
        var types = ["icp4", "ic11", "icp5", "ic12", "ic07", "ic13", "ic08", "ic14", "ic09", "ic10"]
        for size in [16,32,128,256,512] {
            for scale in [1,2] {
                let dim = size*scale
                var icon = Bitmap(dim,dim)
                for y in 0..<dim {
                    for x in 0..<dim {
                        let u = (Double(x)+0.5)/Double(dim), v = (Double(y)+0.5)/Double(dim)
                        let dx = max(0,abs(u-0.5)-0.22), dy = max(0,abs(v-0.5)-0.22)
                        let r = hypot(dx,dy)
                        if r < 0.187 {
                            var c = blend(0x514773,0x201F34,v)
                            if r > 0.182 { c = blend(c,0x9984c9,0.35) }
                            let i = Int((u-0.18)*31.25), j = Int((v-0.18)*31.25)
                            if (0..<20).contains(i) && (0..<20).contains(j) {
                                let pixel = logo.pixels[j*20+i]
                                if pixel>0 { c = pixel }
                                else if j>0 && logo.pixels[(j-1)*20+i]>0 { c = 0x201D30 }
                            }
                            icon.dot(x,y,c)
                        }
                    }
                }
                let file = "\(icons)/icon_\(size)x\(size)\(scale == 2 ? "@2x" : "").png"
                icon.save(file)
                contents.append(container(types.removeFirst(), try! Data(contentsOf: URL(fileURLWithPath: file))))
            }
        }
        try! container("icns",contents).write(to: URL(fileURLWithPath: dir + "/AppIcon.icns"))
    }
}

func container(_ type: String, _ payload: Data) -> Data {
    var length = UInt32(payload.count + 8).bigEndian
    return Data(type.utf8) + Data(bytes: &length, count: 4) + payload
}
