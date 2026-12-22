import Foundation

@main enum FocusTests {
    @MainActor static func main() async throws {
        let status = UUID(), on = UUID(), off = UUID()
        let commands = [status, on, off]
        let shortcuts = MacShortcut.parseList("상태 (조회) (\(status))\n집중 켬 (\(on))\nFocus Off (\(off))\nInvalid")
        precondition(shortcuts.count == 3 && shortcuts.contains(MacShortcut(id: status, name: "상태 (조회)")))
        let activeName = try Shortcuts.focusName("Do Not Disturb\n")
        let localName = try Shortcuts.focusName("  업무 시간\r\n")
        let inactive = try Shortcuts.focusName("\n")
        precondition(activeName == "Do Not Disturb" && localName == "업무 시간" && inactive.isEmpty)
        precondition((try? Shortcuts.focusName("A\nB")) == nil)
        print("PASS  Plain Shortcuts output, empty and multi-line values")
        let suite = "PomoVim-Tests-\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let old = try JSONEncoder().encode(Workspace())
        defaults.set(old, forKey: TimerStore.key)
        precondition(!String(decoding:old,as:UTF8.self).contains("\"focus\""))
        var current = ""
        var calls: [UUID] = []
        var fail = false
        var delayedStatus = [Result<String,Shortcuts.Failure>]()
        var whileRunning: (() -> Void)?
        var available = Set(commands)
        let focus = FocusCoordinator(availableIDs: { available }) { id, reading in
            precondition(commands.contains(id) && reading == (id == status))
            calls.append(id)
            if fail { throw Shortcuts.Failure.unavailable }
            if reading && !delayedStatus.isEmpty { return try delayedStatus.removeFirst().get() }
            if reading { return current }
            current = id == on ? "연구 시간" : ""
            if let f = whileRunning {
                whileRunning = nil
                f()
            }
            return ""
        }
        let store = TimerStore(defaults: defaults, focus: focus)
        store.sound()
        let timer = store.item.id
        let rest = store.space.entries[1].id
        store.toggle()
        store.reset()
        precondition(!focus.busy && calls.isEmpty && store.space.focus == nil)
        var settings = FocusSettings(enabled: true, timerID: timer, status: status, turnOn: on, turnOff: on)
        store.setFocus(settings)
        precondition(store.space.focus == nil)
        settings.turnOff = off
        store.setFocus(settings)
        precondition(TimerStore(defaults: defaults).space.focus == settings)
        print("PASS  Shortcut list parsing, old settings, opt-in, ID validation and persistence")

        store.toggle(rest)
        precondition(calls.isEmpty && !focus.busy)
        store.toggle(timer)
        await focus.waitUntilIdle()
        precondition(current == "연구 시간" && calls == [status,on,status])
        let original = store.space.entries
        store.reorder(timer, to: 2)
        await focus.waitUntilIdle()
        precondition(store.space.activeFocus == settings && store.space.running == 2)
        precondition(store.space.entries == [original[1], original[2], original[0]])
        precondition(store.item.id == timer && current == "연구 시간" && calls == [status,on,status])
        store.reorder(timer, to: 0)
        precondition(store.space.entries == original)
        print("PASS  Reordering concurrent timers keeps the active Focus link without running shortcuts")
        store.save(name: "Study",badge: .book,seconds: 100,adding: false)
        store.select(rest)
        store.reset()
        store.toggle(rest)
        precondition(!focus.busy && current == "연구 시간" && calls.count == 3)
        store.toggle(timer)
        await focus.waitUntilIdle()
        precondition(current.isEmpty && calls == [status,on,status,status,off])
        store.toggle(timer)
        await focus.waitUntilIdle()
        store.advance(at: Date()+1550)
        await focus.waitUntilIdle()
        precondition(current.isEmpty && calls.suffix(5) == [status,on,status,status,off])
        print("PASS  Focus only on linked timer, concurrent break, rename, pause, resume and natural completion")

        current = "개인 시간"
        calls.removeAll()
        store.toggle(timer)
        await focus.waitUntilIdle()
        store.toggle(timer)
        await focus.waitUntilIdle()
        precondition(current == "개인 시간" && calls == [status])
        current = ""
        calls.removeAll()
        store.toggle(timer)
        await focus.waitUntilIdle()
        current = "수면"
        store.select(timer)
        store.reset()
        await focus.waitUntilIdle()
        precondition(current == "수면" && calls == [status,on,status,status])
        print("PASS  Existing and manually changed modes are preserved")

        current = ""
        calls.removeAll()
        whileRunning = { delayedStatus = [.failure(.shortcutError(1)), .success("")] }
        store.toggle(timer)
        await focus.waitUntilIdle()
        precondition(current == "연구 시간" && calls == [status,on,status,status,status] && !focus.failed)
        delayedStatus = [.failure(.shortcutError(1))]
        store.toggle(timer)
        await focus.waitUntilIdle()
        precondition(current.isEmpty && calls.suffix(3) == [status,status,off] && !focus.failed)
        print("PASS  Transient failures and stale mode after activation only retry status, never On or Off")

        store.toggle(timer)
        await focus.waitUntilIdle()
        delayedStatus = [.failure(.timedOut)]
        store.toggle(timer)
        await focus.waitUntilIdle()
        precondition(focus.failed && focus.message.contains("끄기 전") && current == "연구 시간")
        focus.retry()
        await focus.waitUntilIdle()
        precondition(!focus.failed && current.isEmpty && calls.suffix(2) == [status,off])
        print("PASS  Failed release retains known mode, retry verifies before switching off")

        calls.removeAll()
        whileRunning = { store.toggle(timer) }
        store.toggle(timer)
        await focus.waitUntilIdle()
        precondition(current == "" && calls == [status,on,status,status,off])
        store.toggle(timer)
        await focus.waitUntilIdle()
        settings.enabled = false
        store.setFocus(settings)
        await focus.waitUntilIdle()
        precondition(current == "" && store.item.phase == .running)
        settings.enabled = true
        store.setFocus(settings)
        await focus.waitUntilIdle()
        store.remove()
        await focus.waitUntilIdle()
        precondition(current == "" && store.space.focus == nil)
        print("PASS  Pause during activation, disable during countdown and linked timer deletion")

        settings.timerID = store.item.id
        store.setFocus(settings)
        available.remove(off)
        calls.removeAll()
        store.toggle()
        await focus.waitUntilIdle()
        precondition(focus.failed && calls.isEmpty && store.item.phase == .running)
        store.reset()
        await focus.waitUntilIdle()
        available.insert(off)
        print("PASS  Deleted Off shortcut prevents activation without stopping the timer")
        fail = true
        calls.removeAll()
        store.toggle()
        await focus.waitUntilIdle()
        precondition(focus.failed && calls == [status] && store.item.phase == .running)
        store.reset()
        await focus.waitUntilIdle()
        fail = false
        store.toggle()
        await focus.waitUntilIdle()
        precondition(focus.needsCleanup && current == "연구 시간")
        await focus.finish()
        precondition(current == "" && !focus.needsCleanup)
        print("PASS  Shortcut failure leaves timer running, graceful shutdown releases owned mode")
    }
}
