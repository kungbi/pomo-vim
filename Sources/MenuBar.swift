import AppKit
import SwiftUI

/// One status item remains available even when the main window has been closed.
@MainActor
final class MenuBarController: NSObject {
    private let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private var panel: StatusPanel?
    private var monitors = [Any]()
    private let store: TimerStore
    private let reveal: (Bool) -> Void
    private var lastDescription = ""

    init(store: TimerStore, reveal: @escaping (Bool) -> Void) {
        self.store = store
        self.reveal = reveal
        super.init()
        if let button = status.button {
            button.target = self
            button.action = #selector(togglePopover(_:))
            let icon = NSImage(named: "fruit")?.copy() as? NSImage
            icon?.size = NSSize(width: 18,height: 18)
            button.image = icon
            button.imagePosition = .imageLeading
            button.font = .monospacedDigitSystemFont(ofSize: 13, weight: .medium)
            button.setAccessibilityIdentifier("PomoVimStatus")
        }
        refresh()
    }

    var popupFrame: NSRect? { panel?.frame }

    func refresh() {
        guard let button = status.button else { return }
        let item = store.space.statusTimer
        let time = item.display(store.now)
        let state = item.phase == .paused ? " Ⅱ " : item.phase == .finished ? " ✓ " : " "
        let title = state + time
        if button.title != title { button.title = title }
        let description = "PomoVim · \(item.name) · \(time) \(item.phase.detail)"
        if lastDescription != description {
            lastDescription = description
            button.toolTip = description
            button.setAccessibilityLabel(description)
        }
    }

    @objc private func togglePopover(_ sender: NSStatusBarButton) {
        if panel != nil { dismiss(); return }
        guard let bar = sender.window, let screen = bar.screen else { return }
        store.advance()

        // A single panel owns the arrow and the content. AppKit cannot flip the
        // arrow to another edge when a second display sits above the menu bar.
        let popup = StatusPanel(store: store) { [weak self] mini in
            self?.dismiss()
            self?.reveal(mini)
        }
        panel = popup
        popup.align(to: bar, on: screen)
        popup.makeKeyAndOrderFront(nil)

        for name in [NSWindow.didMoveNotification, NSWindow.didResizeNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(barMoved(_:)), name: name, object: bar)
        }
        NotificationCenter.default.addObserver(self, selector: #selector(dismiss),
                                               name: NSApplication.didChangeScreenParametersNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(dismiss),
                                                          name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
        let clicks: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        if let local = NSEvent.addLocalMonitorForEvents(matching: [clicks, .keyDown], handler: { [weak self] event in
            guard let self, let panel = self.panel else { return event }
            if event.type == .keyDown {
                if event.keyCode == 53 { self.dismiss(); return nil }
            } else if event.window !== panel && event.window !== bar &&
                      event.window?.parent !== panel {
                self.dismiss()
            }
            return event
        }) { monitors.append(local) }
        if let global = NSEvent.addGlobalMonitorForEvents(matching: clicks, handler: { [weak self] _ in
            self?.dismiss()
        }) { monitors.append(global) }
    }

    @objc private func barMoved(_ notification: Notification) {
        guard let bar = notification.object as? NSWindow, let screen = bar.screen else { return }
        panel?.align(to: bar, on: screen)
    }

    @objc private func dismiss() {
        guard let panel else { return }
        self.panel = nil
        for monitor in monitors { NSEvent.removeMonitor(monitor) }
        monitors.removeAll()
        NotificationCenter.default.removeObserver(self)
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        panel.close()
    }
}

@MainActor
private final class StatusPanel: NSPanel {
    private let host: NSHostingView<StatusPopover>
    override var canBecomeKey: Bool { true }

    init(store: TimerStore, show: @escaping (Bool) -> Void) {
        host = NSHostingView(rootView: StatusPopover(store: store, show: show))
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        appearance = NSAppearance(named: .darkAqua)
        backgroundColor = .clear
        isOpaque = false
        isReleasedWhenClosed = false
        hasShadow = true
        hidesOnDeactivate = false
        level = .popUpMenu
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .transient, .ignoresCycle]
        animationBehavior = .none
        host.sizingOptions = [.intrinsicContentSize]
        contentView = host
    }

    func align(to bar: NSWindow, on screen: NSScreen) {
        let layout = TimerLayout.popover(size: host.fittingSize, anchor: bar.frame, visible: screen.visibleFrame)
        if host.rootView.tip != layout.tip { host.rootView.tip = layout.tip }
        if frame != layout.frame { setFrame(layout.frame, display: true) }
    }
}

private struct PopupOutline: Shape {
    let tip: CGFloat
    static let arrowHeight: CGFloat = 12

    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: 0.5, dy: 0.5)
        let top = r.minY + Self.arrowHeight
        let corner: CGFloat = 19
        var p = Path()
        p.move(to: CGPoint(x: r.minX + corner, y: top))
        p.addLine(to: CGPoint(x: tip - 16, y: top))
        p.addCurve(to: CGPoint(x: tip, y: r.minY),
                   control1: CGPoint(x: tip - 10, y: top), control2: CGPoint(x: tip - 5, y: r.minY))
        p.addCurve(to: CGPoint(x: tip + 16, y: top),
                   control1: CGPoint(x: tip + 5, y: r.minY), control2: CGPoint(x: tip + 10, y: top))
        let a = CGPoint(x: r.maxX, y: top), b = CGPoint(x: r.maxX, y: r.maxY)
        let c = CGPoint(x: r.minX, y: r.maxY), d = CGPoint(x: r.minX, y: top)
        for (start,end) in [(a,b),(b,c),(c,d),(d,a)] {
            p.addArc(tangent1End: start, tangent2End: end, radius: corner)
        }
        p.closeSubpath()
        return p
    }
}

private extension Countdown.Phase {
    var detail: String {
        switch self {
        case .ready: "준비"
        case .running: "남음"
        case .paused: "일시정지"
        case .finished: "완료"
        }
    }
}

struct ReminderMenu: View {
    @ObservedObject var store: TimerStore
    var compact = false

    var body: some View {
        let n = store.space.reminderMinutes
        let label = n == 0 ? "끔" : "\(n)분마다"
        Menu {
            Text("남은 시간 알림")
            ForEach(Workspace.reminderOptions, id: \.self) { minutes in
                Button { store.setReminder(minutes) } label: {
                    let title = minutes == 0 ? "끄기" : "\(minutes)분마다"
                    if n == minutes { Label(title, systemImage: "checkmark") }
                    else { Text(title) }
                }
            }
            Divider()
            Button("알림 미리보기") { store.previewAlert() }
        } label: {
            if compact {
                Label(n == 0 ? "끔" : "\(n)분", systemImage: n == 0 ? "bell.slash" : "bell")
            } else {
                Text(label)
            }
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(compact ? .hidden : .visible)
        .fixedSize()
        .font(.system(size: 13,weight: .medium)).foregroundStyle(store.theme.muted)
        .help("남은 시간 알림 · \(label)")
        .accessibilityLabel("남은 시간 알림")
        .accessibilityValue(label)
    }
}

struct StatusPopover: View {
    @ObservedObject var store: TimerStore
    let show: (Bool) -> Void
    var tip: CGFloat = 144
    private var t: Theme { store.theme }

    var body: some View {
        let item = store.space.statusTimer
        let tint = t.tint(item.badge)
        VStack(spacing: 0) {
            HStack(spacing: 7) {
                Pixel("fruit").frame(width: 22,height: 22)
                Text("PomoVim").font(.system(size: 15,weight: .bold,design: .monospaced))
                Spacer()
                GlyphButton(symbol: "pip", description: "미니 모드로 열기", color: t.muted, size: 28) {
                    show(true)
                }.disabled(store.panel != nil)
                GlyphButton(symbol: "arrow.up.forward.app",description: "기본 창 열기", color: t.muted, size: 28) {
                    show(false)
                }
            }
            .padding(.horizontal,14).frame(height: 38).background(t.top)
            ZStack(alignment: .top) {
                Pixel(t.sky).frame(width: 288,height: 134)
                VStack(spacing: 0) {
                    HStack(spacing: 6) {
                        Image(systemName: item.badge.rawValue).foregroundStyle(tint)
                        Text(item.name).lineLimit(1)
                        Text(item.phase == .running ? "· 진행 중" : "· " + item.phase.detail).foregroundStyle(t.muted)
                    }.font(.system(size: 13,weight: .semibold)).frame(maxWidth: 208)
                    Text(item.display(store.now))
                        .font(.system(size: 45,weight: .semibold,design: .rounded).monospacedDigit())
                        .foregroundStyle(.white)
                    Track(value: item.remaining(store.now) / Double(item.duration), tint: tint)
                        .frame(width: 112).padding(.top,4)
                }.padding(.top,10)
            }
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(store.space.entries) { timer in
                            row(timer, selected: timer.id == item.id).id(timer.id)
                        }
                    }.padding(.horizontal,9)
                }
                .frame(height: min(4,CGFloat(store.space.entries.count))*36-2)
                .onAppear { proxy.scrollTo(item.id) }
                .onChange(of: item.id) { _, id in proxy.scrollTo(id) }
            }.padding(.vertical,7)
            Rectangle().fill(t.edge).frame(height: 1)
            HStack(spacing: 8) {
                Image(systemName: store.space.reminderMinutes == 0 ? "bell.slash" : "bell").foregroundStyle(t.accent)
                Text("남은 시간 알림")
                Spacer()
                ReminderMenu(store: store)
            }.padding(.horizontal,17).frame(height: 36)
            HStack(spacing: 6) {
                Button { show(false) } label: {
                    Text("PomoVim 열기").padding(.horizontal,5).frame(height: 27)
                }.buttonStyle(KeyStyle()).foregroundStyle(t.accent)
                Spacer()
                UpdateButton(updates: store.updates, theme: t, compact: true) {
                    show(false)
                    store.panel = .updates
                }.disabled(store.panel != nil)
                GlyphButton(symbol: store.space.sound ? "speaker.wave.2.fill" : "speaker.slash.fill",
                            description: store.space.sound ? "알림 소리 끄기" : "알림 소리 켜기",
                            color: t.muted,size: 28,font: 13) { store.sound() }
                GlyphButton(symbol: "power",description: "PomoVim 종료",color: t.muted,size: 28,font: 13) {
                    NSApp.terminate(nil)
                }
            }.padding(.horizontal,12).frame(height: 36).background(t.top)
        }
        .frame(width: 288)
        .font(.system(size: 13,weight: .medium))
        .foregroundStyle(t.text).background(t.base)
        .padding(.top, PopupOutline.arrowHeight).background(t.top)
        .clipShape(PopupOutline(tip: tip))
        .overlay(PopupOutline(tip: tip).stroke(t.muted.opacity(0.32), lineWidth: 1).allowsHitTesting(false))
        .preferredColorScheme(.dark)
    }

    private func row(_ item: Countdown, selected: Bool) -> some View {
        let tint = t.tint(item.badge)
        return HStack(spacing: 6) {
            Button { store.select(item.id) } label: {
                HStack(spacing: 8) {
                    Image(systemName: item.badge.rawValue).foregroundStyle(tint).frame(width: 20)
                    Text(item.name).lineLimit(1)
                    Spacer(minLength: 4)
                    Text(item.display(store.now))
                        .font(.system(size: 13,weight: .medium,design: .monospaced))
                        .foregroundStyle(selected || item.phase == .running ? tint : t.muted)
                }.frame(height: 34).contentShape(Rectangle())
            }
            .buttonStyle(.plain).disabled(store.panel != nil)
            .help("타이머 선택")
            GlyphButton(symbol: item.phase.symbol,description: "\(item.name) \(item.phase.verb)",
                        color: item.phase == .running ? t.top : tint,size: 25,font: 11,
                        fill: item.phase == .running ? tint : tint.opacity(0.13)) {
                if store.panel == nil && item.phase != .running { store.select(item.id) }
                store.toggle(item.id)
            }
        }.padding(.horizontal,10).frame(height: 34)
            .background(selected ? tint.opacity(0.13) : .clear,in: RoundedRectangle(cornerRadius: 8))
    }
}
