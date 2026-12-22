import Foundation

@main enum StoreTests {
    @MainActor static func main() {
        let suite = "PomoVim-Tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = TimerStore(defaults: defaults)
        store.sound()
        store.startClock()
        store.pin()
        precondition(store.space.sidebarVisible)
        store.toggleSidebar()
        precondition(!store.space.sidebarVisible)
        store.mini()
        store.toggleSidebar()
        precondition(!store.space.sidebarVisible)
        store.mini()
        precondition(!store.space.sidebarVisible)
        store.mini()
        store.changeTheme(.mocha)
        store.save(name: "독서", badge: .book, seconds: 1, adding: true)
        let bookID = store.item.id
        store.duplicate()
        precondition(store.item.id != bookID && store.item.duration == 1)
        store.remove()
        precondition(store.item.id == bookID)
        store.toggle()
        store.setDuration(3600)
        precondition(store.panel == .replace(3600) && store.item.duration == 1)
        store.panel = nil
        store.move(1)
        store.toggle()
        precondition(store.space.running == 2)
        store.save(name: "코딩",badge: .code,seconds: 0,adding: false)
        precondition(store.item.phase == .running && store.item.duration == 1500)

        let restored = TimerStore(defaults: defaults)
        precondition(restored.space.running == 2 && restored.space.style == .mocha)
        precondition(restored.item.name == "코딩" && restored.space.pinned && restored.space.mini)
        precondition(!restored.space.sound && !restored.space.sidebarVisible)
        print("PASS  Add, duplicate, delete, edit, duration confirmation and local storage")

        var signals = 0
        store.onEnd = { signals += 1 }
        RunLoop.main.run(until: Date()+1.7)
        precondition(signals == 1 && store.space.completed == 1 && store.notice?.id == bookID)
        precondition(store.space.running == 1 && store.item.phase == .running)
        store.mini()
        let before = store.space.entries
        let selected = store.space.selected
        store.toggleSidebar()
        precondition(store.space.sidebarVisible && before == store.space.entries && selected == store.space.selected)
        precondition(TimerStore(defaults:defaults).space.sidebarVisible)
        store.panel = .edit
        store.toggleSidebar()
        precondition(store.space.sidebarVisible)
        store.panel = nil
        print("PASS  Sidebar toggle preserves countdown, selection, mini mode and saved visibility")
        store.toggle()
        precondition(store.item.phase == .paused)
        store.reset()
        precondition(store.item.phase == .ready && store.item.duration == 1500)
        let after = TimerStore(defaults: defaults)
        precondition(after.space.running == 0 && after.space.completed == 1)
        print("PASS  Live run loop, completion event, concurrent countdown, pause and reset")
    }
}
