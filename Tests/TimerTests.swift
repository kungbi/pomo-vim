import Foundation
import CoreGraphics

@main enum TimerTests {
    static func main() throws {
        typealias T = Countdown
        precondition(T.seconds(minutes: "60",seconds: "00") == 3600)
        precondition(T.seconds(minutes: "",seconds: "1") == 1)
        precondition(T.seconds(minutes: "60",seconds: "01") == nil)
        precondition(T.seconds(minutes: "0",seconds: "0") == nil)
        precondition(T.seconds(minutes: "0",seconds: "60") == nil)
        precondition(T.seconds(minutes: "-5",seconds: "3") == nil)
        precondition(T.seconds(minutes: "abc",seconds: "2") == nil)
        precondition(T("",4500,.code).duration == 3600)
        precondition(T("",-5,.code).duration == 1)
        precondition(T.clock(3600) == "60:00" && T.clock(1) == "00:01")
        precondition(T.presets.allSatisfy { (1...60).contains($0) })
        print("PASS  Duration limits, presets and clock format")

        let start = Date(timeIntervalSince1970: 1768482000)
        var item = T("test",10,.code)
        item.toggle(at: start)
        precondition(item.display(start + 0.75) == "00:10")
        precondition(item.display(start + 1) == "00:09")
        item.toggle(at: start + 2.625)
        precondition(item.phase == .paused && item.remaining(start + 28) == 7.375)
        item.toggle(at: start + 30)
        precondition(item.finishIfDue(start + 37.36) == nil)
        precondition(item.finishIfDue(start + 37.375) == start + 37.375)
        precondition(item.phase == .finished && item.display(start + 40) == "00:00")
        precondition(item.finishIfDue(start + 42) == nil)
        item.toggle(at: start + 44)
        precondition(item.deadline == start + 54)
        item.reset(to: 300)
        precondition(item.deadline == nil && item.display(start + 80) == "05:00" && item.phase == .ready)
        print("PASS  Pause, fractional resume, one-time completion, restart and reset")

        var saved = Workspace()
        for i in 1...200 { saved.add(T(String(i),60,.timer)) }
        precondition(saved.entries.count == 203 && saved.index == 202)
        saved.pinned = true
        saved.mini = true
        saved.style = .night
        for i in saved.entries.indices { saved.entries[i].toggle(at: start) }
        saved.entries[0].toggle(at: start + 30)
        let data = try JSONEncoder().encode(saved)
        var restored = Workspace.restore(data)
        precondition(restored.running == 202 && restored.selected == saved.selected)
        precondition(restored.pinned && restored.mini && restored.style == .night)
        precondition(restored.advance(to: start + 65).count == 200)
        precondition(restored.advance(to: start + 66).isEmpty)
        precondition(restored.completed == 200 && restored.running == 2)
        precondition(restored.entries[0].display(start + 65) == "24:30")
        precondition(restored.entries[1].display(start + 65) == "03:55")
        precondition(restored.advance(to: start + 86400).count == 2)
        precondition(restored.completed == 0 && restored.running == 0)
        precondition(restored.entries[0].phase == .paused)
        print("PASS  203 independent timers, persistence, concurrent expiry, wake-up and daily count")
        for _ in 0..<203 { restored.removeCurrent() }
        precondition(restored.entries.count == 1 && restored.current.phase == .ready)
        precondition(Workspace.restore(Data("invalid".utf8)).entries.count == 3)
        print("PASS  Empty-list recovery and unreadable saved data")

        let screen = CGRect(x: -1600, y: -100, width: 1600, height: 1000)
        let size = TimerLayout.size(mini: false, sidebar: true)
        let small = TimerLayout.size(mini: false, sidebar: false)
        precondition(size == CGSize(width: 760, height: 500))
        precondition(small == CGSize(width: 560, height: 500))
        precondition(TimerLayout.size(mini: true, sidebar: true) == CGSize(width: 236, height: 100))
        precondition(size.width - small.width == TimerLayout.sidebarWidth + TimerLayout.dividerWidth)
        let full = CGRect(origin: CGPoint(x: -1400, y: 140), size: size)
        let hidden = TimerLayout.frame(from: full, size: small, savedOrigin: nil, screen: screen)
        precondition(hidden.maxX == full.maxX && hidden.maxY == full.maxY)
        precondition(TimerLayout.frame(from: hidden, size: size, savedOrigin: nil, screen: screen) == full)
        let edge = CGRect(origin: screen.origin, size: small)
        precondition(screen.contains(TimerLayout.frame(from: edge, size: size, savedOrigin: nil, screen: screen)))
        precondition(TimerLayout.size(mini: true, sidebar: false) == TimerLayout.size(mini: true, sidebar: true))
        print("PASS  Right-edge anchoring, display bounds, reopen and mini dimensions")

        let anchor = CGRect(x: 1614, y: 1410, width: 91, height: 30)
        let visible = CGRect(x: 0, y: 0, width: 2560, height: 1410)
        for offset in [CGPoint.zero, CGPoint(x: 0, y: 1440), CGPoint(x: -2560, y: -564)] {
            let area = visible.offsetBy(dx: offset.x, dy: offset.y)
            for width in [91, 81, 98] {
                var button = anchor.offsetBy(dx: offset.x, dy: offset.y)
                button.size.width = CGFloat(width)
                for height in [377, 413, 305] {
                    let popup = TimerLayout.popover(size: CGSize(width: 288, height: height), anchor: button, visible: area)
                    precondition(area.contains(popup.frame) && popup.frame.maxY == button.minY - 2)
                    precondition(popup.frame.minX + popup.tip == button.midX)
                }
            }
        }
        for x in [0, 2520] {
            let button = CGRect(x: x, y: 1410, width: 40, height: 30)
            let popup = TimerLayout.popover(size: CGSize(width: 288, height: 377), anchor: button, visible: visible)
            precondition(visible.contains(popup.frame) && (36...252).contains(popup.tip))
        }
        print("PASS  Menu popover below status bar on stacked and offset displays, resizing and edge clamping")
    }
}
