import Foundation

@main enum ReminderTests {
    @MainActor static func main() throws {
        let t = Date()
        var item = Countdown("집중", 2700, .code)
        item.toggle(at:t)
        precondition(item.reminder(since:t, at:t+899.99, minutes:15) == nil)
        let first = item.reminder(since:t+899.75, at:t+900.1, minutes:15)
        precondition(first?.elapsedMinutes == 15 && first?.message == "30분 남음")
        precondition(item.reminder(since:t+900.1, at:t+900.35, minutes:15) == nil)
        precondition(item.reminder(since:t+1799, at:t+1800, minutes:15)?.message == "15분 남음")
        precondition(item.reminder(since:t+2699, at:t+2700, minutes:15) == nil)
        precondition(item.reminder(since:t+899, at:t+900, minutes:0) == nil)
        precondition(item.reminder(since:t, at:t+1220, minutes:15) == nil)
        precondition(item.reminder(since:t, at:t+600, minutes:10)?.message == "35분 남음")
        item.toggle(at:t+900)
        precondition(item.reminder(since:t, at:t+1800, minutes:15) == nil)
        item.toggle(at:t+1110)
        precondition(item.reminder(since:t+1109, at:t+1110, minutes:15) == nil)
        precondition(item.reminder(since:t+2009, at:t+2010.2, minutes:15)?.message == "15분 남음")
        item.reset(to: 900)
        item.toggle(at:t)
        precondition(item.reminder(since:t, at:t+900, minutes:15) == nil)
        item.reset(to: 1501)
        item.toggle(at:t)
        precondition(item.reminder(since:t+899, at:t+900.2, minutes:15)?.message == "10분 1초 남음")
        print("PASS  Elapsed boundaries, pause/resume, wake, seconds and no duplicate at completion")

        let db = "PomoVim-tests-\(UUID())"
        let defaults = UserDefaults(suiteName: db)!
        defer { defaults.removePersistentDomain(forName: db) }
        var legacy = Workspace()
        legacy.entries[0].reset(to: 2700)
        legacy.pinned = true
        legacy.sound = false
        let raw = try JSONEncoder().encode(legacy)
        precondition(!String(decoding:raw,as:UTF8.self).contains("savedReminderMinutes"))
        defaults.set(raw, forKey: TimerStore.key)
        let store = TimerStore(defaults: defaults)
        precondition(store.space.reminderMinutes == 15 && store.space.pinned && store.item.duration == 2700)
        store.setReminder(0)
        precondition(TimerStore(defaults: defaults).space.reminderMinutes == 0)
        store.setReminder(15)
        precondition(TimerStore(defaults: defaults).space.reminderMinutes == 15)
        print("PASS  Upgrade from v1, retained settings and reminder preferences")

        let firstID = store.item.id
        store.save(name: "긴 집중", badge:.timer, seconds:3600,adding:true)
        let longID = store.item.id
        store.toggle(firstID)
        precondition(store.space.statusTimer.id == firstID)
        store.toggle()
        precondition(store.space.statusTimer.id == longID)
        store.move(-1)
        precondition(store.space.statusTimer.id == firstID)
        var batches = [[TimerAlert]]()
        store.onAlerts = { batches.append($0) }
        let start = Date()
        for seconds in [899.0,900.12,900.33,1800.2,2700.2,3600.1] {
            store.advance(at:start+seconds)
        }
        precondition(batches.count == 4)
        precondition(batches[0].map(\.remaining) == [1800,2700])
        precondition(batches[1].map(\.remaining) == [900,1800])
        precondition(batches[2].map(\.remaining) == [0,900])
        precondition(batches[3].map(\.remaining) == [0])
        precondition(store.space.running == 0 && store.space.completed == 2)
        print("PASS  Menu-bar priority, concurrent reminders, mixed completion and 60-minute run")
    }
}
