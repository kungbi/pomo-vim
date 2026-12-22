import SwiftUI
import AppKit

@main
struct PomoVim {
    @MainActor static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        withExtendedLifetime(delegate) { app.run() }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuItemValidation {
    private let store = TimerStore(defaults: CommandLine.arguments.contains("--preview") ? nil : .standard)
    private var window: NSWindow!
    private var menuBar: MenuBarController!
    private let banner = ReminderBanner()
    private var monitor: Any?
    private var small = false
    private var fullOrigin: NSPoint?
    private var miniOrigin: NSPoint?
    private var targetSize: NSSize {
        TimerLayout.size(mini: store.space.mini, sidebar: store.space.sidebarVisible)
    }
    private var pinned = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        makeMenu()
        small = store.space.mini
        window = NSWindow(contentRect: NSRect(origin: .zero,size: targetSize),
                          styleMask: [.titled,.closable,.miniaturizable,.fullSizeContentView],
                          backing: .buffered,defer: false)
        window.title = "PomoVim"
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.titlebarSeparatorStyle = .none
        window.isReleasedWhenClosed = false
        window.hidesOnDeactivate = false
        window.isRestorable = false
        window.delegate = self
        window.appearance = NSAppearance(named: .darkAqua)
        window.backgroundColor = NSColor(store.theme.base)
        let content = NSHostingView(rootView: MainView(store: store))
        content.sizingOptions = []
        window.contentView = content
        window.center()
        if small, let area = window.screen?.visibleFrame {
            window.setFrameOrigin(NSPoint(x: area.maxX-targetSize.width-20,y: area.maxY-targetSize.height-20))
        }
        updateFrame()
        menuBar = MenuBarController(store: store) { [weak self] mini in
            guard let self else { return }
            if self.store.space.mini != mini { self.store.mini() }
            self.revealWindow()
        }
        store.onChange = { [weak self] in
            self?.updateFrame()
            self?.menuBar.refresh()
        }
        store.onTick = { [weak self] in self?.menuBar.refresh() }
        store.onAlerts = { [weak self] alerts in
            guard let self else { return }
            self.banner.display(alerts, theme: self.store.theme, avoiding: self.menuBar.popupFrame)
        }
        store.onPreview = { [weak self] alert in
            guard let self else { return }
            self.banner.display([alert], theme: self.store.theme, preview: true, avoiding: self.menuBar.popupFrame)
        }
        store.onEnd = { [weak self] in
            guard let self else { return }
            if self.window.isVisible && !self.window.isMiniaturized && !NSApp.isActive {
                NSApp.requestUserAttention(.informationalRequest)
            }
        }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            self?.handle(event) == true ? nil : event
        }
        NSWorkspace.shared.notificationCenter.addObserver(self,selector: #selector(woke),
                                                          name: NSWorkspace.didWakeNotification,object: nil)
        store.startClock()
        checkForUpdatesIfNeeded()
        let updateTimer = Timer.scheduledTimer(withTimeInterval: 3600, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkForUpdatesIfNeeded() }
        }
        updateTimer.tolerance = 120
        window.makeKeyAndOrderFront(nil)
    }

    private func checkForUpdatesIfNeeded() {
        Task { await store.updates.check() }
    }

    @objc private func woke() {
        store.advance()
        checkForUpdatesIfNeeded()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        revealWindow()
        return true
    }

    private func revealWindow() {
        NSApp.unhide(nil)
        NSApp.activate(ignoringOtherApps: true)
        if window.isMiniaturized { window.deminiaturize(nil) }
        window.makeKeyAndOrderFront(nil)
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard store.focus.needsCleanup else { return .terminateNow }
        Task {
            await store.focus.finish()
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }

    func windowWillClose(_ notification: Notification) { store.panel = nil }

    // Keep the system controls on the same baseline as our full-size title bar.
    func windowDidUpdate(_ notification: Notification) {
        guard !small else { return }
        for (i, type) in [NSWindow.ButtonType.closeButton,.miniaturizeButton,.zoomButton].enumerated() {
            guard let button = window.standardWindowButton(type), let bar = button.superview else { continue }
            let center = bar.convert(NSPoint(x: 18 + 20 * CGFloat(i),y: window.frame.height - TimerLayout.headerHeight/2),from: nil)
            let point = NSPoint(x: center.x-button.frame.width/2,y: center.y-button.frame.height/2)
            if button.frame.origin != point { button.setFrameOrigin(point) }
        }
    }

    private func updateFrame() {
        let mini = store.space.mini
        // In the full window only the header's DragStrip should move the window.
        // Background dragging competes with the sidebar's reorder gesture.
        window.isMovableByWindowBackground = mini
        let pin = store.space.pinned
        if pin != pinned {
            pinned = pin
            window.collectionBehavior = pin ? [.canJoinAllSpaces,.fullScreenAuxiliary,.stationary] : [.fullScreenAuxiliary]
            window.level = pin ? .floating : .normal
        }
        let size = targetSize
        if mini != small || window.frame.size != size {
            let previous = window.frame
            let screen = window.screen?.visibleFrame ?? previous
            var savedOrigin: NSPoint?
            if mini != small {
                if mini { fullOrigin = previous.origin }
                else { miniOrigin = previous.origin }
                savedOrigin = mini ? miniOrigin : fullOrigin
            }
            let frame = TimerLayout.frame(from: previous, size: size, savedOrigin: savedOrigin, screen: screen)
            small = mini
            window.setFrame(frame, display: true)
        }
        for control in [NSWindow.ButtonType.closeButton,.miniaturizeButton,.zoomButton] {
            window.standardWindowButton(control)?.isHidden = small
        }
    }

    private func handle(_ event: NSEvent) -> Bool {
        guard window.isKeyWindow,
              event.modifierFlags.intersection([.command,.control,.option]).isEmpty else { return false }
        if store.panel != nil {
            if event.keyCode == 53 {
                if (window.firstResponder as? NSTextView)?.hasMarkedText() == true { return false }
                store.panel = nil
                return true
            }
            return false
        }
        if event.isARepeat && ![38,40,125,126].contains(event.keyCode) { return true }
        switch event.keyCode {
        case 49: store.toggle()
        case 15: store.reset()
        case 38,125: store.move(1)
        case 40,126: store.move(-1)
        case 35: store.pin()
        case 46: store.mini()
        case 53 where small: store.mini()
        case 45 where !small: store.panel = .add
        case 17 where !small: store.panel = .time
        case 44 where !small: store.panel = .shortcuts
        default:
            guard !small, let s = event.charactersIgnoringModifiers, let i = Int(s),
                  (1...Countdown.presets.count).contains(i) else { return false }
            store.setDuration(Countdown.presets[i-1]*60)
        }
        return true
    }

    @objc private func focusPanel(_ sender: NSMenuItem) {
        if store.space.mini { store.mini() }
        revealWindow()
        store.panel = .focus
    }

    @objc private func toggleSidebar(_ sender: NSMenuItem) { store.toggleSidebar() }

    @objc private func updatePanel(_ sender: NSMenuItem) {
        if store.space.mini { store.mini() }
        revealWindow()
        store.panel = .updates
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        if menuItem.action == #selector(focusPanel(_:)) || menuItem.action == #selector(updatePanel(_:)) {
            return store.panel == nil
        }
        if menuItem.action == #selector(toggleSidebar(_:)) {
            menuItem.title = store.space.sidebarVisible ? "타이머 목록 숨기기" : "타이머 목록 보기"
            return !small && store.panel == nil && window?.isKeyWindow == true
        }
        return true
    }

    private func makeMenu() {
        let main = NSMenu()
        func group(_ title: String) -> NSMenu {
            let submenu = NSMenu(title: title)
            let entry = NSMenuItem()
            entry.submenu = submenu
            main.addItem(entry)
            return submenu
        }
        let app = group("PomoVim")
        app.addItem(withTitle: "업데이트 확인…", action: #selector(updatePanel(_:)), keyEquivalent: "").target = self
        app.addItem(withTitle: "Mac 집중 모드…", action: #selector(focusPanel(_:)), keyEquivalent: ",").target = self
        app.addItem(.separator())
        app.addItem(withTitle: "PomoVim 가리기",action: #selector(NSApplication.hide(_:)),keyEquivalent: "h")
        app.addItem(.separator())
        app.addItem(withTitle: "PomoVim 종료",action: #selector(NSApplication.terminate(_:)),keyEquivalent: "q")
        let edit = group("편집")
        edit.addItem(withTitle: "실행 취소",action: Selector(("undo:")),keyEquivalent: "z")
        edit.addItem(withTitle: "잘라내기",action: #selector(NSText.cut(_:)),keyEquivalent: "x")
        edit.addItem(withTitle: "복사",action: #selector(NSText.copy(_:)),keyEquivalent: "c")
        edit.addItem(withTitle: "붙여넣기",action: #selector(NSText.paste(_:)),keyEquivalent: "v")
        edit.addItem(withTitle: "전체 선택",action: #selector(NSText.selectAll(_:)),keyEquivalent: "a")
        let win = group("윈도우")
        let sidebar = win.addItem(withTitle: "타이머 목록 숨기기",action: #selector(toggleSidebar(_:)),keyEquivalent: "s")
        sidebar.keyEquivalentModifierMask = [.command, .control]
        sidebar.target = self
        win.addItem(.separator())
        win.addItem(withTitle: "최소화",action: #selector(NSWindow.performMiniaturize(_:)),keyEquivalent: "m")
        win.addItem(withTitle: "닫기",action: #selector(NSWindow.performClose(_:)),keyEquivalent: "w")
        NSApp.mainMenu = main
    }
}
