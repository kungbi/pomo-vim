import SwiftUI

struct DragStrip: NSViewRepresentable {
    var onHover: ((Bool) -> Void)? = nil

    final class Handle: NSView {
        var onHover: ((Bool) -> Void)?
        override func mouseDown(with event: NSEvent) { window?.performDrag(with: event) }
        override func mouseEntered(with event: NSEvent) { onHover?(true) }
        override func mouseExited(with event: NSEvent) { onHover?(false) }
    }

    func makeNSView(context: Context) -> Handle {
        let view = Handle()
        // A floating mini window is often in the background while the user types in another app.
        if onHover != nil {
            view.addTrackingArea(NSTrackingArea(rect: .zero,
                options: [.inVisibleRect, .mouseEnteredAndExited, .activeAlways],
                owner: view, userInfo: nil))
        }
        view.onHover = onHover
        return view
    }

    func updateNSView(_ view: Handle, context: Context) { view.onHover = onHover }
}

struct MainView: View {
    @ObservedObject var store: TimerStore
    private var t: Theme { store.theme }
    var body: some View {
        ZStack {
            if store.space.mini {
                MiniView(store: store)
            } else {
                VStack(spacing: 0) {
                    header
                    Rectangle().fill(t.edge).frame(height: 1)
                    HStack(spacing: 0) {
                        if store.space.sidebarVisible {
                            Sidebar(store: store).frame(width: TimerLayout.sidebarWidth)
                            Rectangle().fill(t.edge).frame(width: TimerLayout.dividerWidth)
                        }
                        VStack(spacing: 0) {
                            Face(store: store)
                            Controls(store: store).frame(height: TimerLayout.controlsHeight)
                        }
                    }
                    StatusLine(store: store).frame(height: TimerLayout.statusHeight)
                }
                .disabled(store.panel != nil)
                .accessibilityHidden(store.panel != nil)
                if let panel = store.panel {
                    Color.black.opacity(0.54).onTapGesture { store.panel = nil }
                    if panel == .focus {
                        FocusPanel(store: store)
                    } else if panel == .updates {
                        UpdatePanel(updates: store.updates, theme: t) { store.panel = nil }
                    } else {
                        Dialog(store: store, panel: panel).id(String(describing: panel))
                    }
                }
            }
        }
        .foregroundStyle(t.text)
        .background(t.base)
        .preferredColorScheme(.dark)
        .ignoresSafeArea()
    }

    private var header: some View {
        HStack(spacing: 6) {
            Rectangle().fill(t.edge).frame(width: 1,height: 16).padding(.trailing,5)
            Pixel("fruit").frame(width: 22,height: 22)
            Text("PomoVim").font(.system(size: 15,weight: .bold,design: .monospaced)).tracking(-0.45)
            GlyphButton(symbol: "sidebar.left",
                        description: store.space.sidebarVisible ? "타이머 목록 숨기기 (⌃⌘S)" : "타이머 목록 보기 (⌃⌘S)",
                        color: store.space.sidebarVisible ? t.muted : t.accent, size: 28, font: 15,
                        fill: store.space.sidebarVisible ? .clear : t.accent.opacity(0.12)) {
                store.toggleSidebar()
            }
            .padding(.leading, 2)
            Spacer()
            GlyphButton(symbol: "keyboard",description: "키보드 단축키 (?)",color: t.muted,size: 28,font: 15) {
                store.panel = .shortcuts
            }
            FocusButton(store: store, focus: store.focus)
            ReminderMenu(store: store, compact: true)
            GlyphButton(symbol: store.space.sound ? "speaker.wave.2.fill" : "speaker.slash.fill",
                        description: store.space.sound ? "알림 소리 끄기" : "알림 소리 켜기",color: t.muted,size: 28,font: 14) { store.sound() }
            GlyphButton(symbol: "pip",description: "미니 모드 (M)",color: t.muted,size: 28,font: 16) { store.mini() }
            Rectangle().fill(t.edge).frame(width: 1,height: 16).padding(.horizontal,3)
            Button { store.pin() } label: {
                HStack(spacing: 6) {
                    Image(systemName: store.space.pinned ? "pin.fill" : "pin").rotationEffect(.degrees(36))
                    Text("항상 위")
                }
                .font(.system(size: 13,weight: .semibold))
                .padding(.horizontal,9).frame(height: 28)
                .foregroundStyle(store.space.pinned ? t.accent : t.muted)
            }
            .buttonStyle(KeyStyle(color: store.space.pinned ? t.accent.opacity(0.16) : t.raised,
                                  border: store.space.pinned ? t.accent.opacity(0.4) : t.edge))
            .accessibilityValue(store.space.pinned ? "켬" : "끔")
            .help("다른 창 위에 고정 (P)")
        }
        .padding(.leading,80).padding(.trailing,12)
        .frame(height: TimerLayout.headerHeight)
        .background(DragStrip()).background(t.top)
    }
}

struct Sidebar: View {
    @ObservedObject var store: TimerStore
    private var t: Theme { store.theme }
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Text("타이머").font(.system(size: 14,weight: .bold))
                Text("\(store.space.entries.count)").font(.system(size: 12,weight: .semibold,design: .monospaced))
                    .foregroundStyle(t.muted).padding(.horizontal,6).frame(height: 19)
                    .background(t.raised,in: RoundedRectangle(cornerRadius: 5))
                Spacer()
                GlyphButton(symbol: "plus",description: "타이머 추가 (N)",color: t.muted,size: 26,font: 14) { store.panel = .add }
            }
            .padding(.leading,16).padding(.trailing,12).padding(.top,11).padding(.bottom,9)

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 4) {
                        ForEach(store.space.entries) { entry in
                            TimerRow(store: store,item: entry).id(entry.id)
                        }
                        Button { store.panel = .add } label: {
                            Label("타이머 추가",systemImage: "plus")
                                .font(.system(size: 13,weight: .semibold)).foregroundStyle(t.muted)
                                .frame(maxWidth: .infinity).frame(height: 35)
                                .overlay(RoundedRectangle(cornerRadius: 9)
                                    .strokeBorder(t.muted.opacity(0.32),style: StrokeStyle(lineWidth: 1,dash: [4,4])))
                        }.buttonStyle(KeyStyle()).padding(.top,7)
                    }
                    .padding(.horizontal,10).padding(.bottom,5)
                }
                .onChange(of: store.space.selected) { _, id in
                    withAnimation(.easeOut(duration: 0.18)) { proxy.scrollTo(id) }
                }
                .onAppear { proxy.scrollTo(store.space.selected) }
            }
            Cat(store: store)
        }
        .background(t.side)
    }
}

struct TimerRow: View {
    @ObservedObject var store: TimerStore
    let item: Countdown
    private var t: Theme { store.theme }
    private var chosen: Bool { item.id == store.space.selected }
    private var tint: Color { t.tint(item.badge) }

    var body: some View {
        HStack(spacing: 0) {
            Button { store.select(item.id) } label: {
                HStack(spacing: 8) {
                    Image(systemName: item.badge.rawValue).font(.system(size: 14,weight: .semibold))
                        .frame(width: 30,height: 30).foregroundStyle(tint)
                        .background(tint.opacity(0.13),in: RoundedRectangle(cornerRadius: 10))
                    VStack(alignment: .leading,spacing: 4) {
                        Text(item.name).font(.system(size: 13,weight: .semibold)).lineLimit(1)
                        HStack(spacing: 4) {
                            if item.phase == .finished {
                                Image(systemName: "checkmark.circle.fill").foregroundStyle(t.green)
                            } else if item.phase == .paused {
                                Image(systemName: "pause.fill").font(.system(size: 9)).foregroundStyle(t.gold)
                            }
                            Text(item.display(store.now))
                                .font(.system(size: 12,weight: .medium,design: .monospaced))
                                .foregroundStyle(chosen || item.phase == .running ? tint : t.muted)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .padding(.leading,10).frame(maxWidth: .infinity,alignment: .leading).frame(height: 55)
                .contentShape(Rectangle())
            }.buttonStyle(.plain).help(item.name)
            GlyphButton(symbol: item.phase.symbol,description: "\(item.name) \(item.phase.verb)",
                        color: item.phase == .running ? t.top : (chosen ? tint : t.muted),size: 26,font: 10,
                        fill: item.phase == .running ? tint : t.text.opacity(0.07)) {
                store.toggle(item.id)
            }
            .padding(.trailing,10)
        }
        .background(chosen ? tint.opacity(0.135) : .clear,in: RoundedRectangle(cornerRadius: 11))
        .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(chosen ? tint.opacity(0.44) : .clear,lineWidth: 1))
        .contextMenu {
            Button("이름 및 아이콘 변경") { store.select(item.id); store.panel = .edit }
            Button("시간 설정") { store.select(item.id); store.panel = .time }
            Button("복제") { store.select(item.id); store.duplicate() }
            Divider()
            Button("삭제", role: .destructive) { store.select(item.id); store.panel = .remove }
        }
    }
}

struct Cat: View {
    @ObservedObject var store: TimerStore
    var body: some View {
        let active = store.space.running > 0
        HStack(alignment: .bottom,spacing: 4) {
            Pixel(active ? "awake" : "cat").frame(width: 81,height: 38)
            Text(active ? "♪" : "z ᶻ")
                .font(.system(size: 15,weight: .semibold,design: .monospaced))
                .foregroundStyle(store.theme.faint).offset(x: -6,y: -28)
        }
        .frame(height: 49,alignment: .bottom)
        .frame(maxWidth: .infinity)
        .padding(.bottom,6).accessibilityHidden(true)
    }
}

struct Face: View {
    @ObservedObject var store: TimerStore
    private var item: Countdown { store.item }
    private var t: Theme { store.theme }
    var body: some View {
        GeometryReader { frame in
            let fraction = item.remaining(store.now) / Double(item.duration)
            let w = frame.size.width, h = frame.size.height
            let tint = t.tint(item.badge)
            let time = item.display(store.now)
            ZStack {
                Pixel(t.sky).frame(width: w,height: h)
                Button { store.panel = .edit } label: {
                    HStack(spacing: 8) {
                        Image(systemName: item.phase == .finished ? "checkmark.circle.fill" : item.badge.rawValue)
                            .foregroundStyle(tint)
                        Text(item.name).lineLimit(1)
                        Image(systemName: "pencil").font(.system(size: 13,weight: .semibold)).foregroundStyle(t.muted)
                    }
                    .font(.system(size: 15,weight: .semibold))
                    .frame(maxWidth: 240).fixedSize(horizontal: false,vertical: true).padding(6)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain).help("이름 및 아이콘 변경")
                .position(x: w/2,y: h*0.146)

                HStack(spacing: 0) {
                    Text(time.prefix(2)).tracking(-3)
                    Text(":").foregroundStyle(tint).offset(y: -5).padding(.horizontal,3)
                    Text(time.suffix(2)).tracking(-3)
                }
                .font(.system(size: min(108,h*0.344),weight: .semibold,design: .rounded).monospacedDigit())
                .foregroundStyle(Color(rgb: 0xFFFAF5))
                .shadow(color: Color(rgb: 0x161023).opacity(0.32),radius: 7,y: 4)
                .accessibilityElement(children: .ignore)
                .accessibilityAddTraits(.isStaticText)
                .accessibilityLabel("남은 시간 \(time)")
                .position(x: w/2,y: h*0.379)
                if item.phase == .finished {
                    Text("타이머 완료").font(.system(size: 14,weight: .bold)).foregroundStyle(t.green)
                        .position(x: w/2,y: h*0.606)
                } else {
                    Track(value: fraction,tint: tint).frame(width: min(248,h*0.82))
                        .position(x: w/2,y: h*0.6)
                        .help("설정 시간 \(Countdown.clock(item.duration))")
                }
                if let ended = store.notice, ended.id != item.id {
                    Button { store.select(ended.id) } label: {
                        Label("\(ended.name) 완료", systemImage: "checkmark.circle.fill")
                            .font(.system(size: 13,weight: .bold)).foregroundStyle(t.green)
                            .lineLimit(1).padding(.horizontal,14).padding(.vertical,8)
                    }
                    .buttonStyle(KeyStyle(color: t.side))
                    .position(x: w/2,y: h*0.86)
                }
            }
        }
    }
}

struct Controls: View {
    @State private var showMenu = false
    @ObservedObject var store: TimerStore
    private var t: Theme { store.theme }
    var body: some View {
        let item = store.item
        let tint = t.tint(item.badge)
        VStack(spacing: 0) {
            HStack {
                Text("빠른 설정").font(.system(size: 13,weight: .bold))
                Spacer()
                Button { store.panel = .time } label: {
                    Label("직접 설정",systemImage: "slider.horizontal.3")
                        .font(.system(size: 13,weight: .semibold)).foregroundStyle(t.muted)
                        .padding(.vertical,5)
                }.buttonStyle(KeyStyle())
            }
            HStack(spacing: 7) {
                ForEach(Countdown.presets,id: \.self) { minute in
                    let selected = item.duration == minute * 60
                    Button { store.setDuration(minute*60) } label: {
                        Text("\(minute)분")
                            .font(.system(size: 13,weight: .semibold))
                            .frame(maxWidth: .infinity).frame(height: 32)
                            .foregroundStyle(selected ? tint : t.muted)
                    }
                    .buttonStyle(KeyStyle(radius: 9,color: selected ? tint.opacity(0.16) : t.raised,
                                          border: selected ? tint.opacity(0.8) : t.edge))
                }
            }.padding(.top,8)

            HStack(spacing: 10) {
                GlyphButton(symbol: "arrow.counterclockwise",description: "초기화 (R)",color: t.muted,
                            size: 42,font: 16,fill: t.raised) { store.reset() }
                Button { store.toggle() } label: {
                    HStack(spacing: 9) {
                        Image(systemName: item.phase.symbol).font(.system(size: 15,weight: .bold))
                        Text(item.phase.verb).font(.system(size: 16,weight: .bold))
                    }
                    .foregroundStyle(t.top).frame(width: 168,height: 42)
                }
                .buttonStyle(KeyStyle(radius: 10,color: tint)).help("시작 또는 일시정지 (Space)")
                GlyphButton(symbol: "ellipsis",description: "타이머 관리",color: t.muted,
                            size: 42,font: 17,fill: t.raised) { showMenu = true }
                    .popover(isPresented: $showMenu,arrowEdge: .top) {
                        VStack(spacing: 2) {
                            option("이름 및 아이콘 변경","pencil") { store.panel = .edit }
                            option("시간 설정","slider.horizontal.3") { store.panel = .time }
                            option("타이머 복제","plus.square.on.square") { store.duplicate() }
                            Divider().padding(.vertical,3)
                            option("타이머 삭제","trash",color: t.red) { store.panel = .remove }
                        }.padding(8).frame(width: 198).background(t.base)
                    }
            }.padding(.top,20)
        }
        .padding(.horizontal,28).frame(maxWidth: .infinity,maxHeight: .infinity)
        .background(t.base)
    }

    private func option(_ label: String,_ icon: String,color: Color? = nil,action: @escaping () -> Void) -> some View {
        Button {
            showMenu = false
            action()
        } label: {
            HStack(spacing: 9) {
                Image(systemName: icon).frame(width: 17)
                Text(label)
                Spacer()
            }
            .font(.system(size: 14,weight: .medium)).foregroundStyle(color ?? t.text)
            .frame(height: 33).padding(.horizontal,9)
        }.buttonStyle(KeyStyle(radius: 6))
    }
}

struct StatusLine: View {
    @ObservedObject var store: TimerStore
    var body: some View {
        let t = store.theme
        let phase = store.item.phase
        let color = phase == .paused ? t.gold : phase == .running ? t.cyan : t.green
        HStack(spacing: 0) {
            HStack(spacing: 7) {
                Image(systemName: "terminal.fill").font(.system(size: 13,weight: .bold))
                Text(phase.mode).font(.system(size: 12,weight: .bold,design: .monospaced))
            }.padding(.leading,11).padding(.trailing,10).frame(maxHeight: .infinity)
                .foregroundStyle(t.top).background(color)
            Path { path in
                path.move(to: .zero)
                path.addLine(to: CGPoint(x: 10,y: TimerLayout.statusHeight/2))
                path.addLine(to: CGPoint(x: 0,y: TimerLayout.statusHeight))
            }.fill(color).frame(width: 10)
            Label("\(store.space.running)개 실행 중",systemImage: "timer").padding(.leading,11)
            Spacer()
            UpdateButton(updates: store.updates, theme: t, compact: false) { store.panel = .updates }
            Spacer()
            Label("오늘 \(store.space.completed)회 완료",systemImage: "checkmark.circle").padding(.trailing,12)
            Rectangle().fill(t.muted.opacity(0.18)).frame(width: 1,height: 13)
            Menu {
                ForEach(Style.allCases,id: \.self) { style in
                    Button { store.changeTheme(style) } label: {
                        if style == store.space.style { Label(style.rawValue,systemImage: "checkmark") }
                        else { Text(style.rawValue) }
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "paintpalette").foregroundStyle(t.accent)
                    Text(store.space.style.rawValue).font(.system(size: 12,weight: .medium,design: .monospaced))
                    Image(systemName: "chevron.down").font(.system(size: 9,weight: .bold))
                }
            }
            .menuStyle(.borderlessButton).menuIndicator(.visible).fixedSize().padding(.horizontal,11).help("테마 변경")
        }
        .font(.system(size: 12,weight: .medium)).foregroundStyle(t.muted).background(t.raised)
    }
}
