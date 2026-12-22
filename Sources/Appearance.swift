import SwiftUI

extension Color {
    init(rgb c: Int) {
        self.init(.sRGB, red: Double((c>>16)&255)/255, green: Double((c>>8)&255)/255,
                  blue: Double(c&255)/255, opacity: 1)
    }
}

struct Theme {
    let style: Style
    let base, side, top, raised, text, muted, faint, accent, green, gold, pink, cyan, red: Color
    let sky: String
    var edge: Color { text.opacity(0.085) }

    init(_ style: Style) {
        self.style = style
        let values: [Int]
        switch style {
        case .dracula:
            sky = "sky0"
            values = [0x22212C,0x1D1C27,0x191923,0x333142,0xF8F8F2,0xB4AFCB,0x918BA9,
                      0xB49AFF,0x8BE9B4,0xFFCA80,0xFF80BF,0x80FFEA,0xFF9580]
        case .mocha:
            sky = "sky1"
            values = [0x1E1E2E,0x181825,0x11111B,0x313244,0xCDD6F4,0xBAC2DE,0x9399B2,
                      0xCBA6F7,0xA6E3A1,0xFAB387,0xF5C2E7,0x94E2D5,0xF38BA8]
        case .night:
            sky = "sky2"
            values = [0x1A1B26,0x16161E,0x12131C,0x292E42,0xD7E0FF,0xA8B5DD,0x8790B0,
                      0x7AA2F7,0x9ECE6A,0xE0AF68,0xBB9AF7,0x7DCFFF,0xF7768E]
        }
        let colors = values.map(Color.init(rgb:))
        (base,side,top,raised,text,muted,faint) = (colors[0],colors[1],colors[2],colors[3],colors[4],colors[5],colors[6])
        (accent,green,gold,pink,cyan,red) = (colors[7],colors[8],colors[9],colors[10],colors[11],colors[12])
    }

    func tint(_ badge: Badge) -> Color {
        switch badge {
        case .code: accent
        case .coffee: green
        case .moon: gold
        case .book: cyan
        case .music: pink
        case .bolt: gold
        case .heart: red
        case .timer: accent
        }
    }
}

extension Countdown.Phase {
    var verb: String {
        switch self {
        case .ready: "시작"
        case .running: "일시정지"
        case .paused: "계속"
        case .finished: "다시 시작"
        }
    }
    var symbol: String {
        switch self {
        case .running: "pause.fill"
        case .finished: "arrow.clockwise"
        default: "play.fill"
        }
    }
    var mode: String {
        switch self {
        case .ready: "NORMAL"
        case .running: "RUNNING"
        case .paused: "PAUSED"
        case .finished: "DONE"
        }
    }
}

struct Pixel: View {
    let file: String
    init(_ file: String) { self.file = file }
    var body: some View {
        if let img = NSImage(named: file) {
            Image(nsImage: img).resizable().interpolation(.none).accessibilityHidden(true)
        }
    }
}

struct KeyStyle: ButtonStyle {
    var radius: CGFloat = 8
    var color: Color = .clear
    var border: Color = .clear
    @State private var hover = false
    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius,style: .continuous)
        configuration.label
            .contentShape(shape)
            .background(shape.fill(color))
            .background(shape.fill(.white.opacity(hover ? 0.09 : 0)))
            .overlay(shape.strokeBorder(border, lineWidth: 1))
            .brightness(hover ? 0.035 : 0)
            .opacity(configuration.isPressed ? 0.72 : 1)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .onHover { hover = $0 }
            .animation(.easeOut(duration: 0.12), value: hover)
    }
}

struct GlyphButton: View {
    let symbol: String
    let description: String
    let color: Color
    var size: CGFloat = 32
    var font: CGFloat = 15
    var fill: Color = .clear
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: font, weight: .medium))
                .foregroundStyle(color)
                .frame(width: size,height: size)
        }
        .buttonStyle(KeyStyle(radius: min(10,size/3),color: fill))
        .help(description)
        .accessibilityLabel(description)
    }
}

struct Track: View {
    let value: Double
    let tint: Color
    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.16))
                Capsule().fill(tint)
                    .frame(width: proxy.size.width * max(0,min(value,1)))
            }
        }
        .frame(height: 4)
    }
}
