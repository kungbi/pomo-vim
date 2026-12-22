import SwiftUI

struct MiniView: View {
    @ObservedObject var store: TimerStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovering = false
    @FocusState private var toolbarFocus: Bool
    private var item: Countdown { store.item }
    private var t: Theme { store.theme }
    private var tint: Color { item.phase == .finished ? t.green : t.tint(item.badge) }
    private var revealTools: Bool { hovering || toolbarFocus }

    var body: some View {
        ZStack(alignment: .topLeading) {
            MiniScene(sky: t.sky, phase: item.phase, now: store.now, reduceMotion: reduceMotion)
                .allowsHitTesting(false).accessibilityHidden(true)
            title.frame(width: 124, height: 23, alignment: .leading).offset(x: 13,y: 6)
            clock.offset(x: 11,y: 25)
            transport.offset(x: 10,y: 68)
            toolbar
                .opacity(revealTools ? 1 : 0)
                .offset(x: 145,y: revealTools || reduceMotion ? 5 : 2)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.16),value: revealTools)
        }
        .frame(maxWidth: .infinity,maxHeight: .infinity)
        .contentShape(Rectangle())
        .background(DragStrip { hovering = $0 })
        .contextMenu {
            Button(item.phase.verb) { store.toggle() }
            Button("초기화") { store.reset() }
            Divider()
            Button(store.space.pinned ? "항상 위 해제" : "항상 위") { store.pin() }
            Button("기본 모드로 돌아가기") { store.mini() }
        }
    }

    @ViewBuilder private var title: some View {
        if let notice = store.notice, notice.id != item.id {
            Button { store.select(notice.id) } label: {
                Label("\(notice.name) 완료",systemImage: "checkmark.circle.fill")
                    .lineLimit(1).font(.system(size: 12,weight: .semibold)).foregroundStyle(t.green)
            }.buttonStyle(KeyStyle())
        } else {
            HStack(spacing: 4) {
                if item.phase == .finished {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(t.green)
                } else {
                    Pixel("fruit").frame(width: 17,height: 17)
                }
                Menu {
                    ForEach(store.space.entries) { entry in
                        Button { store.select(entry.id) } label: {
                            Label("\(entry.name)  ·  \(entry.display(store.now))",systemImage: entry.badge.rawValue)
                        }
                    }
                } label: {
                    let limit = item.phase == .finished ? 5 : 7
                    let name = item.name.count > limit ? String(item.name.prefix(limit-1)) + "…" : item.name
                    Text(name + (item.phase == .finished ? " 완료" : "")).lineLimit(1)
                }
                .menuStyle(.borderlessButton).menuIndicator(.visible)
                .font(.system(size: 13,weight: .semibold)).fixedSize()
                .help("\(item.name) · 타이머 선택")
                .accessibilityLabel("타이머 선택, \(item.name)")
            }
        }
    }

    private var clock: some View {
        let time = item.display(store.now)
        return HStack(spacing: 0) {
            Text(time.prefix(2)).tracking(-1)
            Text(":").foregroundStyle(tint).offset(y: -2).padding(.horizontal,1)
            Text(time.suffix(2)).tracking(-1)
        }
        .font(.system(size: 40,weight: .semibold,design: .rounded).monospacedDigit())
        .foregroundStyle(Color(rgb: 0xFFFAF4))
        .frame(height: 44).fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("남은 시간 \(time)")
        .allowsHitTesting(false)
    }

    private var transport: some View {
        HStack(spacing: 8) {
            Button { store.toggle() } label: {
                Image(systemName: item.phase.symbol)
                    .font(.system(size: 10,weight: .bold))
                    .offset(x: item.phase.symbol == "play.fill" ? 0.7 : 0)
                    .foregroundStyle(t.top)
                    .frame(width: 24,height: 24)
            }
            .buttonStyle(KeyStyle(radius: 12,color: tint))
            .accessibilityLabel(item.phase.verb)
            .help("\(item.phase.verb) (Space)")
            MiniProgress(value: item.remaining(store.now)/Double(item.duration),tint: tint)
                .frame(width: 78,height: 8)
                .allowsHitTesting(false)
        }
    }

    private var toolbar: some View {
        HStack(spacing: 1) {
            GlyphButton(symbol: "arrow.counterclockwise",description: "초기화 (R)",
                        color: .white,size: 25,font: 12) { store.reset() }
            GlyphButton(symbol: store.space.pinned ? "pin.fill" : "pin",description: "항상 위 (P)",
                        color: store.space.pinned ? t.accent : .white,size: 25,font: 12) { store.pin() }
            GlyphButton(symbol: "arrow.up.left.and.arrow.down.right",description: "기본 모드 (M)",
                        color: .white,size: 25,font: 12) { store.mini() }
        }
        .padding(2)
        .background(t.top.opacity(0.97),in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.white.opacity(0.15)))
        .focused($toolbarFocus)
        .allowsHitTesting(revealTools)
    }
}

private struct MiniProgress: View {
    let value: Double
    let tint: Color

    var body: some View {
        GeometryReader { proxy in
            let x = (proxy.size.width - 6) * value + 3
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.16)).frame(height: 3)
                Capsule().fill(LinearGradient(colors: [tint.opacity(0.6),tint],startPoint: .leading,endPoint: .trailing))
                    .frame(width: x,height: 3)
                Rectangle().fill(.white).frame(width: 5,height: 5).rotationEffect(.degrees(45))
                    .shadow(color: tint,radius: 3)
                    .offset(x: x-2.5)
            }.frame(height: proxy.size.height)
        }
    }
}

private struct MiniScene: View {
    let sky: String
    let phase: Countdown.Phase
    let now: Date
    let reduceMotion: Bool

    var body: some View {
        let tick = Int(now.timeIntervalSinceReferenceDate * 4)
        let playing = phase == .running && !reduceMotion
        let closed = phase == .paused || (playing && tick % 29 == 0)
        ZStack(alignment: .topLeading) {
            Pixel("mini-" + sky).frame(width: 236,height: 100)
            Pixel(closed ? "stargazer-closed" : "stargazer")
                .frame(width: 66,height: 54).offset(x: 164,y: 35)
            if phase == .finished {
                Image(systemName: "heart.fill").font(.system(size: 12))
                    .foregroundStyle(Color(rgb: 0xFF90AB)).offset(x: 180,y: 14)
            }
        }
    }
}
