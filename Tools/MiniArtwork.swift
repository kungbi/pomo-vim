import Foundation

// Miniature night scene drawn at one logical pixel per point. The left shore
// falls into shadow to leave room for the clock, independent of the full view.
func moonLake(_ variant: Int) -> Bitmap {
    var b = Bitmap(236,100)
    var rng = Dice()
    let colors: [[RGB]] = [
        [0x17162B,0x272347,0x524387,0xAD6BB6,0xFF9B9F,0xFFD296,0x946AB5,0x342E6B],
        [0x181826,0x242245,0x514878,0xAA6E9B,0xFF9D92,0xFFDE9B,0xAD73A6,0x503968],
        [0x12182B,0x19284C,0x314C8E,0x6868BF,0xF097BF,0xFFCAA8,0x786BBA,0x23386D]
    ]
    let c = colors[variant]
    let stops = [0, 25, 43, 57, 66, 71, 73, 100]
    func sky(_ y: Int) -> RGB {
        let k = stops.firstIndex(where: { $0 > y })!
        return blend(c[k-1],c[k],Double(y-stops[k-1])/Double(stops[k]-stops[k-1]))
    }
    let mx = 159, my = 22
    for y in 0..<100 {
        let base = sky(y)
        for x in 0..<236 {
            let horizon = exp(-pow(Double(x-159)/30,2)-pow(Double(y-69)/9,2))
            let r = hypot(Double(x-mx),Double(y-my))
            let halo = 0.24 * exp(-r*r/290) + (r < 14 ? 0.07 : r < 20 ? 0.035 : 0)
            b.dot(x,y,blend(blend(base,0xFFCB97,horizon),0xFFCC9E,halo))
        }
    }
    for _ in 0..<90 {
        let x = 75 + rng.roll(161), y = rng.roll(53)
        guard hypot(Double(x-mx),Double(y-my)) > 15 else { continue }
        b.dot(x,y,blend(sky(y),0xF1D7FF,Double(2+rng.roll(8))/10))
    }
    for (x,y) in [(117,18),(137,37),(177,12),(189,31),(219,21),(229,38),(101,7)] {
        b.line(x-1,y,3,0xFFCFCC)
        b.dot(x,y-1,0xFFCFCC)
        b.dot(x,y+1,0xFFCFCC)
        b.dot(x,y,0xFFFCE6)
        if x%3 == 0 {
            b.dot(x,y-2,0xA293D4)
            b.dot(x,y+2,0xA293D4)
        }
    }
    for i in 0..<17 { b.dot(198+i,18-i/2,blend(0xFFCADD,sky(18-i/2),Double(i)/17)) }
    b.line(197,18,2,0xFFF5D7)
    for y in -10...10 {
        for x in -10...10 where x*x+y*y <= 110 && (x-5)*(x-5)+(y+4)*(y+4)>92 {
            b.dot(mx+x,my+y,blend(0xFFF6CE,0xFFBB79,Double(y+9)/25))
        }
    }
    for (x,y,length) in [(108,41,23),(166,39,14),(202,34,27),(126,52,26),(180,48,54),(138,61,35)] {
        for _ in 0..<(length/2) {
            let j = y + rng.roll(4) - 2
            b.line(x+rng.roll(length),j,2+rng.roll(12),blend(sky(j),0xFFA4BC,Double(2+rng.roll(3))/10))
        }
    }
    // Layered ridges, pine silhouettes and warm reflections.
    func ridge(_ points: [(Int,Int)], _ color: RGB, forest: Bool) {
        for (a,d) in zip(points,points.dropFirst()) {
            for x in a.0..<d.0 {
                let top = a.1 + (x-a.0)*(d.1-a.1)/(d.0-a.0) - rng.roll(2)
                if forest && x%3==0 {
                    let height = 2 + rng.roll(2+abs(x-163)/9)
                    for k in 0..<height {
                        let w = k/4
                        b.line(x-w,top-height+k,1+w*2,color)
                    }
                }
                for y in top..<73 { b.dot(x,y,color) }
            }
        }
    }
    ridge([(80,41),(113,46),(130,54),(138,52),(157,65),(165,64),(190,49),(206,56),(236,39)],blend(c[3],0x4C357D,0.64),forest:false)
    ridge([(80,40),(107,51),(128,58),(149,64),(157,69),(163,70),(180,63),(200,57),(216,58),(236,45)],blend(c[2],0x463472,0.55),forest:false)
    ridge([(80,41),(115,57),(138,66),(151,71),(161,73),(183,67),(201,61),(236,48)],0x2D2851,forest:true)
    for y in 73..<100 {
        for x in 100..<236 {
            let spread = max(0,1-Double(abs(x-mx))/30)
            b.dot(x,y,blend(sky(y),0xFFB6AB,spread*Double(101-y)/38))
        }
        if y%3 != 0 { b.line(149+rng.roll(11),y,1+rng.roll(10),blend(0xFFDEAD,c[6],Double(y-73)/32)) }
        for _ in 0..<7 {
            b.line(112+rng.roll(80),y,1+rng.roll(8),blend(sky(y),0xDDAAFE,0.35))
        }
    }
    func pine(_ x: Int,_ base: Int,_ h: Int,_ color: RGB) {
        for j in 0..<h {
            let w = j > h*9/10 ? 1 : Int(Double(j)*0.15*(0.55+Double(j%6)/7))
            b.line(x-w,base-h+j,w*2+1,color)
            if j>5 && j%3==0 { b.line(x-w-1,base-h+j,w*2+3,color) }
        }
    }
    for (x,h) in [(95,39),(111,36),(124,29),(132,23),(139,16),(145,11),(215,31),(225,39),(234,56)] {
        pine(x,81,h,0x1E1B3A)
    }
    for x in 90..<236 {
        let distance = abs(x-157)
        let y = x < 155 ? 77 + max(0,x-131)/3 : 80 - min(6,(x-161)/10)
        if distance > 10 {
            for j in y..<(y+2) { b.dot(x,j,0x211C3C) }
        }
        let ledge = max(81,97 - abs(x-147)/3) + rng.roll(3)
        for j in ledge..<100 { b.dot(x,j,j < ledge+3 ? 0x31204B : 0x131126) }
        if rng.roll(3)==0 {
            let h = 1+rng.roll(5)
            for i in 0..<h { b.dot(x,ledge-i,0x211A38) }
            b.dot(x,ledge-h,0xA56395)
        }
    }
    for (x,y) in [(139,83),(151,95),(167,84),(178,91),(218,80),(230,71),(221,95),(129,74),(158,88)] {
        b.dot(x,y,0xFFDB95)
        b.dot(x,y+1,0xBC7585)
    }
    for y in 0..<100 {
        for x in 0..<168 {
            let t = min(1,max(0,(Double(x)-90)/75))
            let amount = t*t*(3-2*t)
            let background = blend(c[0],c[1],0.12 + 0.4*sin(Double(y)/32))
            b.dot(x,y,blend(background,b.pixels[y*236+x],amount))
        }
    }
    return b
}

// Amber-eyed stargazer with a silk scarf. The face changes with timer state.
func stargazer(_ closed: Bool) -> Bitmap {
    let colors: [Character: RGB] = [
        "o":0x110F24, "d":0x1B1936, "v":0x302959, "b":0x49417B,
        "h":0x9387D0, "p":0xFF91AC, "g":0xFFC36E, "w":0xFFF0B1,
        "r":0xF86583, "s":0xB9396A, "c":0xF8CFCE
    ]
    var a = Bitmap(33,27)
    a.sprite(0,0,[
        ".....oo...........oo.............",
        "....ohooo.......ooobo............",
        "....ohvvooooooooovvdo............",
        "....ohppvhbbhbbvbppdo............",
        "....ohvpvbbvbvvvvpvdo............",
        "....ohvvvvvvvvvvvvvdo............",
        "...ohbvvvdddddddddvvdo...........",
        "...obvvddddddddddddddo...........",
        "..ohvvdddddddddddddddoo..........",
        "..obvdddddddddddddddddo..........",
        "..ovvdddddddddddddddddo..........",
        "..ovddddddddddddddddddo..........",
        "...ovddbbdddpdddbbdddo...........",
        "..ccovddddddddddddddocc..........",
        "....oovddddddddddddoo............",
        ".....oorrrrrrrrrrroo.............",
        ".....osppprrrrrrrsso.............",
        "......osssrrssssrsooo............",
        "......obvdddddddsrrro.......ooo..",
        ".....ohvvddddddddsproo.....ohbvo.",
        ".....obvvdddddddddsrdo.....ovddo.",
        ".....ovvdddddddddddddo.....odddo.",
        ".....ovdddovddddoddddoooooovddo..",
        ".....oddddovddddoddddobvvvdddoo..",
        ".....oddbbovddddoddbboovddddoo...",
        ".....obbbbobbbbboobbbboooooo.....",
        "......oooooooooooooooo..........."
    ],colors)
    for x in [6,15] {
        if closed {
            a.line(x,10,3,0xFFCE94)
            a.dot(x-1,9,0xFFCE94)
            a.dot(x+3,9,0xFFCE94)
        } else {
            a.sprite(x,8,[".w.","wwg","wgg",".g."],colors)
        }
    }
    return a
}
