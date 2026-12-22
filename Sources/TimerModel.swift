import Foundation

enum Style: String, Codable, CaseIterable {
    case dracula = "Dracula"
    case mocha = "Catppuccin"
    case night = "Tokyo Night"
}

enum Badge: String, Codable, CaseIterable {
    case code = "chevron.left.forwardslash.chevron.right"
    case coffee = "cup.and.saucer.fill"
    case moon = "moon.stars.fill"
    case book = "book.fill"
    case music = "music.note"
    case bolt = "bolt.fill"
    case heart = "heart.fill"
    case timer = "timer"

    var label: String {
        switch self {
        case .code: "코드"
        case .coffee: "커피"
        case .moon: "달"
        case .book: "책"
        case .music: "음악"
        case .bolt: "번개"
        case .heart: "하트"
        case .timer: "타이머"
        }
    }
}

struct Countdown: Codable, Identifiable, Equatable {
    static let presets = [5, 10, 15, 25, 30, 45, 60]
    enum Phase: String, Codable { case ready, running, paused, finished }
    let id: UUID
    var name: String
    var badge: Badge
    private(set) var duration: Int
    private(set) var phase: Phase = .ready
    private(set) var deadline: Date?
    private var held: TimeInterval

    init(_ name: String, _ seconds: Int, _ badge: Badge) {
        id = UUID()
        self.name = name
        self.badge = badge
        duration = min(3600, max(1, seconds))
        held = Double(duration)
    }

    static func seconds(minutes: String, seconds: String) -> Int? {
        guard let m = Int(minutes.isEmpty ? "0" : minutes),
              let s = Int(seconds.isEmpty ? "0" : seconds),
              (0...60).contains(m), (0...59).contains(s),
              (1...3600).contains(m * 60 + s) else { return nil }
        return m * 60 + s
    }

    static func clock(_ value: Int) -> String {
        String(format: "%02d:%02d", value / 60, value % 60)
    }

    func remaining(_ now: Date) -> TimeInterval {
        let value = deadline?.timeIntervalSince(now) ?? held
        return min(Double(duration), max(0, value))
    }

    func display(_ now: Date) -> String { Self.clock(Int(ceil(remaining(now)))) }

    mutating func toggle(at now: Date) {
        if phase == .running {
            held = remaining(now)
            phase = held > 0 ? .paused : .finished
            deadline = nil
        } else {
            if phase == .finished { held = Double(duration) }
            deadline = now.addingTimeInterval(held)
            phase = .running
        }
    }

    mutating func reset(to seconds: Int? = nil) {
        if let seconds { duration = min(3600, max(1, seconds)) }
        held = Double(duration)
        deadline = nil
        phase = .ready
    }

    // A reminder belongs to an elapsed-time boundary in the current running segment.
    // The held time excludes earlier boundaries when resuming a paused countdown.
    func reminder(since previous: Date, at now: Date, minutes: Int) -> TimerAlert? {
        guard minutes > 0, minutes < 60, let deadline, deadline > now else { return nil }
        let interval = minutes * 60
        let elapsed = duration - Int(ceil(remaining(now)))
        let boundary = elapsed / interval * interval
        let left = duration - boundary
        guard boundary > 0, Double(left) < held else { return nil }
        let time = deadline.addingTimeInterval(-Double(left))
        // Never replay stale reminders after system sleep.
        guard previous < time, time <= now, now.timeIntervalSince(time) < 5 else { return nil }
        return TimerAlert(timer: self, remaining: Int(ceil(remaining(now))))
    }

    mutating func finishIfDue(_ now: Date) -> Date? {
        guard let end = deadline, now >= end else { return nil }
        phase = .finished
        deadline = nil
        held = 0
        return end
    }
}

struct TimerAlert: Equatable {
    let timer: Countdown
    let remaining: Int
    var finished: Bool { remaining == 0 }
    var message: String {
        guard !finished else { return "타이머 완료" }
        let m = remaining / 60, s = remaining % 60
        if m == 0 { return "\(s)초 남음" }
        if s == 0 { return "\(m)분 남음" }
        return "\(m)분 \(s)초 남음"
    }
    var elapsedMinutes: Int { (timer.duration - remaining) / 60 }
}

struct FocusSettings: Codable, Equatable {
    var enabled = false
    var timerID: UUID
    var status: UUID?
    var turnOn: UUID?
    var turnOff: UUID?

    var shortcutIDs: Set<UUID> { Set([status, turnOn, turnOff].compactMap { $0 }) }
    var isComplete: Bool { shortcutIDs.count == 3 }

    func canRun(with available: Set<UUID>) -> Bool {
        isComplete && shortcutIDs.isSubset(of: available)
    }
}

struct Workspace: Codable {
    var focus: FocusSettings?
    var activeFocus: FocusSettings? {
        guard let focus, focus.enabled, focus.isComplete,
              entries.contains(where: { $0.id == focus.timerID && $0.phase == .running }) else { return nil }
        return focus
    }

    static let reminderOptions = [5, 10, 15, 20, 30, 0]
    // An absent key in v1 data uses 15 minutes. Zero explicitly turns reminders off.
    private var savedReminderMinutes: Int?
    var reminderMinutes: Int {
        get {
            guard let n = savedReminderMinutes, Self.reminderOptions.contains(n) else { return 15 }
            return n
        }
        set {
            if Self.reminderOptions.contains(newValue) { savedReminderMinutes = newValue }
        }
    }

    var entries: [Countdown]
    var selected: UUID
    var sound = true
    var pinned = false
    var mini = false
    private var savedSidebarVisible: Bool?
    var sidebarVisible: Bool {
        get { savedSidebarVisible ?? true }
        set { savedSidebarVisible = newValue }
    }
    var style = Style.dracula
    var completed = 0
    var completionDay = Date.distantPast

    init() {
        let focus = Countdown("집중", 25 * 60, .code)
        entries = [focus, Countdown("짧은 휴식", 300, .coffee), Countdown("긴 휴식", 900, .moon)]
        selected = focus.id
    }

    var index: Int { entries.firstIndex { $0.id == selected } ?? 0 }
    var current: Countdown { entries[index] }
    var running: Int { entries.lazy.filter { $0.phase == .running }.count }

    var statusTimer: Countdown {
        let chosen = current
        if chosen.phase == .running { return chosen }
        return entries.lazy.filter { $0.phase == .running }.min {
            ($0.deadline ?? .distantFuture) < ($1.deadline ?? .distantFuture)
        } ?? chosen
    }

    mutating func add(_ item: Countdown) {
        entries.append(item)
        selected = item.id
    }

    mutating func removeCurrent() {
        let i = index
        if entries[i].id == focus?.timerID { focus = nil }
        entries.remove(at: i)
        if entries.isEmpty { entries.append(Countdown("집중", 1500, .code)) }
        selected = entries[min(i, entries.count - 1)].id
    }

    mutating func advance(to now: Date, calendar: Calendar = .current) -> [Countdown] {
        if !calendar.isDate(now, inSameDayAs: completionDay) {
            completionDay = now
            completed = 0
        }
        var ended = [Countdown]()
        for i in entries.indices where entries[i].phase == .running {
            if let end = entries[i].finishIfDue(now) {
                if calendar.isDate(now, inSameDayAs: end) { completed += 1 }
                ended.append(entries[i])
            }
        }
        return ended
    }

    static func restore(_ data: Data?) -> Workspace {
        guard let data, let saved = try? JSONDecoder().decode(Self.self, from: data),
              saved.entries.contains(where: { $0.id == saved.selected }),
              Set(saved.entries.map(\.id)).count == saved.entries.count,
              saved.entries.allSatisfy({ (1...3600).contains($0.duration)
                && ($0.phase == .running) == ($0.deadline != nil) }) else { return Workspace() }
        return saved
    }
}
