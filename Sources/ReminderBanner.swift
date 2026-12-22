import AppKit
import SwiftUI

/// An app-owned banner stays visible above other apps without taking keyboard focus.
@MainActor
final class ReminderBanner {
    private var panel: NSPanel?
    private var visible = [TimerAlert]()
    private var hide: Timer?

    func display(_ alerts: [TimerAlert], theme: Theme, preview: Bool = false, avoiding popup: NSRect? = nil) {
        guard !alerts.isEmpty, let screen = NSScreen.screens.first(where: {
            $0.frame.contains(NSEvent.mouseLocation)
        }) ?? NSScreen.main else { return }
        let area = screen.visibleFrame.insetBy(dx: 16,dy: 16)
        hide?.invalidate()
        if !preview {
            let ids = Set(alerts.map(\.timer.id))
            visible = alerts + visible.filter { !ids.contains($0.timer.id) }
        }
        let shown = preview ? alerts : visible
        let view = NSHostingView(rootView: BannerContents(alerts: shown, theme: theme, preview: preview))
        let size = view.fittingSize
        var frame = NSRect(x: area.maxX-size.width,y: area.maxY-size.height,width: size.width,height: size.height)
        if let popup, popup.intersects(frame) {
            frame.origin.y = max(area.minY, popup.minY - size.height - 12)
        }
        let banner = NSPanel(contentRect: frame,styleMask: [.borderless,.nonactivatingPanel],
                             backing: .buffered,defer: false)
        banner.appearance = NSAppearance(named: .darkAqua)
        banner.isReleasedWhenClosed = false
        banner.hidesOnDeactivate = false
        banner.ignoresMouseEvents = true
        banner.isOpaque = false
        banner.backgroundColor = .clear
        banner.hasShadow = true
        banner.level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 1)
        banner.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary,.transient,.ignoresCycle]
        banner.contentView = view
        banner.setFrame(frame, display: true)
        panel?.orderOut(nil)
        panel = banner
        banner.orderFrontRegardless()
        let timer = Timer(timeInterval: 6, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.dismiss() }
        }
        RunLoop.main.add(timer, forMode: .common)
        hide = timer
    }

    private func dismiss() {
        visible.removeAll()
        guard let banner = panel else { return }
        panel = nil
        NSAnimationContext.runAnimationGroup { context in
            context.duration = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : 0.22
            banner.animator().alphaValue = 0
        } completionHandler: {
            banner.orderOut(nil)
        }
    }
}

private struct BannerContents: View {
    let alerts: [TimerAlert]
    let theme: Theme
    let preview: Bool

    var body: some View {
        VStack(spacing: 7) {
            HStack(spacing: 6) {
                Pixel("fruit").frame(width: 18, height: 18)
                Text("PomoVim").font(.system(size: 12,weight: .semibold,design: .monospaced))
                Spacer()
                if preview { Text("미리보기") }
                else if alerts.count > 3 { Text("외 \(alerts.count - 3)개") }
            }.foregroundStyle(theme.muted)
            ForEach(Array(alerts.prefix(3)),id: \.timer.id) { update in
                let item = update.timer
                let color = update.finished ? theme.green : theme.tint(item.badge)
                HStack(spacing: 10) {
                    Image(systemName: update.finished ? "checkmark" : item.badge.rawValue)
                        .font(.system(size: 15,weight: .bold)).foregroundStyle(color)
                        .frame(width: 30,height: 30).background(color.opacity(0.14),in: RoundedRectangle(cornerRadius: 10))
                    VStack(alignment: .leading,spacing: 3) {
                        Text(item.name).font(.system(size: 14,weight: .semibold)).lineLimit(1)
                        if !update.finished, update.elapsedMinutes > 0 {
                            Text("\(update.elapsedMinutes)분 경과").foregroundStyle(theme.muted)
                        }
                    }
                    Spacer(minLength: 2)
                    Text(update.message).font(.system(size: 16,weight: .bold,design: .rounded))
                        .foregroundStyle(color).fixedSize()
                }
                Track(value: update.finished ? 1 : Double(update.remaining) / Double(item.duration),tint: color)
            }
        }
        .font(.system(size: 12,weight: .medium))
        .padding(12).frame(width: 288)
        .foregroundStyle(theme.text)
        .background(theme.base,in: RoundedRectangle(cornerRadius: 17))
        .overlay(RoundedRectangle(cornerRadius: 17).strokeBorder(theme.muted.opacity(0.28)))
    }
}
