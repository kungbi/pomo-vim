import Foundation

@main enum StoreTests {
    @MainActor static func main() {
        let suite = "PomoVim-Tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        do {
            let list = TimerStore(defaults: defaults)
            list.toggle()
            let second = list.space.entries[1].id
            list.toggle(second)
            list.toggle(second)
            let before = list.space.entries
            var changes = 0
            list.onChange = { changes += 1 }
            list.reorder(before[0].id, to: 2)
            precondition(list.space.entries == [before[1], before[2], before[0]])
            precondition(list.item == before[0] && list.space.statusTimer == before[0])
            list.shift(before[2].id, up: true)
            precondition(list.space.entries == [before[2], before[1], before[0]])
            let saved = TimerStore(defaults: defaults)
            precondition(saved.space.entries == list.space.entries && saved.item == before[0])
            precondition(saved.item.phase == .running && saved.space.entries[1].phase == .paused)
            saved.move(1)
            precondition(saved.item.id == before[2].id)
            saved.move(-1)
            precondition(saved.item.id == before[0].id)
            print("PASS  Timer reorder preserves selection, deadlines, pause state, navigation and saved order")

            list.shift(before[2].id, up: true)
            list.shift(before[0].id, up: false)
            list.reorder(second, to: 1)
            list.reorder(UUID(), to: 0)
            precondition(changes == 2)
            list.reorder(before[0].id, to: 0)
            list.shift(before[2].id, up: false)
            precondition(list.space.entries == before && changes == 4)
            list.remove()
            list.remove()
            list.shift(list.item.id, up: true)
            list.shift(list.item.id, up: false)
            precondition(changes == 6 && list.space.entries.count == 1)
            defaults.removeObject(forKey: TimerStore.key)
            print("PASS  First, last and single timer boundaries, invalid moves and no-op drops")
        }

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
