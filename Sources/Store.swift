import SwiftUI

enum Panel: Equatable {
    case add, edit, time, shortcuts, focus, updates, remove
    case replace(Int)
}

@MainActor
final class TimerStore: ObservableObject {
    static let key = "workspace-v1"
    @Published private(set) var space: Workspace
    @Published var panel: Panel?
    @Published private(set) var now = Date()
    @Published var notice: Countdown?
    var onChange: (() -> Void)?
    var onEnd: (() -> Void)?
    var onTick: (() -> Void)?
    var onAlerts: (([TimerAlert]) -> Void)?
    var onPreview: ((TimerAlert) -> Void)?
    let focus: FocusCoordinator
    let updates: UpdateChecker
    private var lastAdvance = Date()
    private let defaults: UserDefaults?
    private var ticker: Timer?
    private var hideNotice: Timer?
    private var activity: NSObjectProtocol?

    init(defaults: UserDefaults? = .standard, focus: FocusCoordinator? = nil) {
        self.focus = focus ?? FocusCoordinator()
        updates = UpdateChecker(defaults: defaults)
        self.defaults = defaults
        space = .restore(defaults?.data(forKey: Self.key))
    }

    var item: Countdown { space.current }
    var theme: Theme { Theme(space.style) }
    var index: Int { space.index }

    func startClock() {
        advance()
        focus.update(space.activeFocus)
        syncClock()
    }

    private func syncClock() {
        let active = space.running > 0
        if active, activity == nil {
            activity = ProcessInfo.processInfo.beginActivity(options: [.userInitiatedAllowingIdleSystemSleep],
                                                             reason: "PomoVim countdown")
        } else if !active, let activity {
            ProcessInfo.processInfo.endActivity(activity)
            self.activity = nil
        }
        ticker?.invalidate()
        let interval = active ? 0.25 : 30
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.advance() }
        }
        timer.tolerance = active ? 0.04 : 1
        RunLoop.main.add(timer, forMode: .common)
        ticker = timer
    }

    func advance(at date: Date = Date()) {
        let previous = lastAdvance
        lastAdvance = date
        let interval = space.reminderMinutes
        var alerts = [TimerAlert]()
        var due = false
        for timer in space.entries where timer.phase == .running {
            if let deadline = timer.deadline, deadline <= date {
                due = true
            } else if let reminder = timer.reminder(since: previous, at: date, minutes: interval) {
                alerts.append(reminder)
            }
        }
        if due || !Calendar.current.isDate(date, inSameDayAs: space.completionDay) {
            let ended = space.advance(to: date)
            persist()
            if let last = ended.last {
                notice = last
                hideNotice?.invalidate()
                hideNotice = Timer.scheduledTimer(withTimeInterval: 7, repeats: false) { [weak self] _ in
                    MainActor.assumeIsolated { self?.notice = nil }
                }
                alerts.insert(contentsOf: ended.map { TimerAlert(timer: $0, remaining: 0) }, at: 0)
                onEnd?()
            }
        }
        if !alerts.isEmpty {
            if space.sound { NSSound(named: due ? "Glass" : "Tink")?.play() }
            onAlerts?(alerts)
        }
        if space.running > 0 || due {
            now = date
            onTick?()
        }
    }

    func previewAlert() {
        let timer = space.statusTimer
        let interval = (space.reminderMinutes == 0 ? 15 : space.reminderMinutes) * 60
        let example = timer.duration > interval ? timer.duration - interval : timer.duration
        onPreview?(TimerAlert(timer: timer, remaining: example))
    }

    func setReminder(_ minutes: Int) {
        space.reminderMinutes = minutes
        persist()
    }

    func setFocus(_ settings: FocusSettings) {
        guard space.entries.contains(where: { $0.id == settings.timerID }),
              !settings.enabled || settings.isComplete else { return }
        advance()
        space.focus = settings
        persist()
        panel = nil
    }

    private func persist() {
        focus.update(space.activeFocus)
        if let defaults, let data = try? JSONEncoder().encode(space) {
            defaults.set(data, forKey: Self.key)
        }
        if (space.running > 0) != (activity != nil) { syncClock() }
        onChange?()
    }

    func select(_ id: UUID) {
        guard space.entries.contains(where: { $0.id == id }) else { return }
        space.selected = id
        notice = nil
        persist()
    }

    func move(_ delta: Int) {
        let count = space.entries.count
        select(space.entries[(index + delta + count) % count].id)
    }

    func reorder(_ id: UUID, to index: Int) {
        guard space.entries.indices.contains(index),
              let source = space.entries.firstIndex(where: { $0.id == id }),
              source != index else { return }
        space.entries.move(fromOffsets: IndexSet(integer: source),
                           toOffset: index > source ? index + 1 : index)
        persist()
    }

    func shift(_ id: UUID, up: Bool) {
        guard let i = space.entries.firstIndex(where: { $0.id == id }) else { return }
        reorder(id, to: up ? i - 1 : i + 1)
    }

    func toggle(_ id: UUID? = nil) {
        advance()
        guard let i = space.entries.firstIndex(where: { $0.id == (id ?? space.selected) }) else { return }
        now = Date()
        space.entries[i].toggle(at: now)
        notice = nil
        persist()
    }

    func reset(_ seconds: Int? = nil) {
        advance()
        let i = index
        space.entries[i].reset(to: seconds)
        notice = nil
        panel = nil
        persist()
    }

    func setDuration(_ seconds: Int) {
        if item.phase == .running || item.phase == .paused {
            panel = .replace(seconds)
        } else {
            reset(seconds)
        }
    }

    func save(name: String, badge: Badge, seconds: Int, adding: Bool) {
        if adding {
            space.add(Countdown(name, seconds, badge))
        } else {
            let i = index
            space.entries[i].name = name
            space.entries[i].badge = badge
        }
        panel = nil
        notice = nil
        persist()
    }

    func duplicate() {
        save(name: String(item.name.prefix(19)) + " 복사본", badge: item.badge,
             seconds: item.duration, adding: true)
    }

    func remove() {
        advance()
        space.removeCurrent()
        panel = nil
        notice = nil
        persist()
    }

    func toggleSidebar() {
        guard !space.mini, panel == nil else { return }
        space.sidebarVisible.toggle()
        persist()
    }

    func pin() { space.pinned.toggle(); persist() }
    func sound() { space.sound.toggle(); persist() }
    func changeTheme(_ style: Style) { space.style = style; persist() }
    func mini() { panel = nil; space.mini.toggle(); persist() }
}
