import Foundation
import Combine

struct MacShortcut: Identifiable, Equatable {
    let id: UUID
    let name: String

    static func parseList(_ text: String) -> [Self] {
        text.split(whereSeparator: \.isNewline).compactMap { line in
            guard line.last == ")", let split = line.lastIndex(of: "("),
                  let id = UUID(uuidString: String(line[line.index(after: split)...].dropLast())) else { return nil }
            let name = line[..<split].trimmingCharacters(in: .whitespaces)
            return name.isEmpty ? nil : Self(id: id, name: name)
        }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}

enum Shortcuts {
    enum Failure: LocalizedError, Equatable {
        case unavailable, invalidResult, timedOut, shortcutError(Int32)
        var errorDescription: String? {
            switch self {
            case .unavailable: "단축어를 찾을 수 없어요."
            case .invalidResult: "상태 확인 단축어가 모드 이름을 반환하지 않았어요."
            case .timedOut: "단축어가 응답하지 않아요. 실행 권한을 확인하세요."
            case .shortcutError(let code): "단축어 앱에서 실행 결과를 확인하세요. (오류 \(code))"
            }
        }
    }

    static func list() async throws -> [MacShortcut] {
        let text = try await execute(["list", "--show-identifiers"], capture: true)
        let list = MacShortcut.parseList(text)
        if !text.isEmpty && list.isEmpty { throw Failure.invalidResult }
        return list
    }

    static func run(_ id: UUID, readStatus: Bool) async throws -> String {
        // Let Shortcuts print its text result. Forcing a UTI and output path can
        // fail only when a Focus is ON and there is a nonempty value to export.
        let output = try await execute(["run", id.uuidString], capture: readStatus)
        return readStatus ? try focusName(output) : ""
    }

    static func focusName(_ output: String) throws -> String {
        let name = output.trimmingCharacters(in: .whitespacesAndNewlines)
        guard name.count <= 256, !name.contains(where: \.isNewline), !name.contains("\0") else {
            throw Failure.invalidResult
        }
        return name
    }

    // No shell, names or timer data. The CLI gets only the selected shortcut ID.
    private static func execute(_ args: [String], capture: Bool) async throws -> String {
        try await Task.detached(priority: .userInitiated) {
            let fm = FileManager.default
            let dir = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try fm.createDirectory(at: dir, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
            defer { try? fm.removeItem(at: dir) }
            let out = dir.appendingPathComponent("result.txt")
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
            process.arguments = args
            process.standardInput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            var handle: FileHandle?
            if capture {
                fm.createFile(atPath: out.path, contents: nil)
                handle = try FileHandle(forWritingTo: out)
            }
            process.standardOutput = handle ?? FileHandle.nullDevice
            try process.run()
            let timeout = ContinuousClock.now + .seconds(12)
            while process.isRunning {
                guard ContinuousClock.now < timeout else {
                    process.terminate()
                    throw Failure.timedOut
                }
                try await Task.sleep(for: .milliseconds(50))
            }
            try handle?.close()
            guard process.terminationStatus == 0 else {
                throw Failure.shortcutError(process.terminationStatus)
            }
            guard capture else { return "" }
            return try String(contentsOf: out, encoding: .utf8)
        }.value
    }
}

@MainActor
final class FocusCoordinator: ObservableObject {
    typealias Run = (UUID, Bool) async throws -> String
    private let run: Run
    private let availableIDs: () async throws -> Set<UUID>
    private var requested: FocusSettings?
    private var owned: (settings: FocusSettings, name: String)?
    private var worker: Task<Void, Never>?
    private var quitting = false
    @Published private(set) var message = ""
    @Published private(set) var failed = false
    var busy: Bool { worker != nil }
    var needsCleanup: Bool { busy || owned != nil }

    init(availableIDs: @escaping () async throws -> Set<UUID> = {
        Set(try await Shortcuts.list().map(\.id))
    }, run: @escaping Run = Shortcuts.run) {
        self.availableIDs = availableIDs
        self.run = run
    }

    func update(_ settings: FocusSettings?) {
        guard !quitting, settings != requested else { return }
        requested = settings
        schedule()
    }

    func retry() {
        guard !quitting, failed else { return }
        schedule()
    }

    private func schedule() {
        guard worker == nil else { return }
        worker = Task { await reconcile() }
    }

    func waitUntilIdle() async { await worker?.value }

    func finish() async {
        requested = nil
        if owned != nil { schedule() }
        quitting = true
        await waitUntilIdle()
    }

    // Only one sequence runs at a time, even if the user pauses during 'On'.
    private func reconcile() async {
        defer { worker = nil }
        repeat {
            let target = requested
            failed = false
            var stage = "단축어 목록 확인"
            do {
                if let previous = owned, previous.settings != target {
                    stage = "끄기 전 상태 확인"
                    message = "집중 모드 확인 중…"
                    let current = try await verifiedStatus(previous.settings, afterStart: false)
                    if current != previous.name {
                        owned = nil
                    } else if requested != previous.settings, let off = previous.settings.turnOff {
                        stage = "집중 모드 끄기"
                        _ = try await run(off, false)
                        owned = nil
                    }
                }
                if target != requested { continue }
                guard let target, let on = target.turnOn else {
                    message = ""
                    break
                }
                if let owned {
                    message = "연동 중 · " + owned.name
                    break
                }
                message = "집중 모드 확인 중…"
                stage = "단축어 목록 확인"
                guard target.canRun(with: try await availableIDs()) else { throw Shortcuts.Failure.unavailable }
                if target != requested { continue }
                stage = "켜기 전 상태 확인"
                let before = try await status(target)
                if target != requested { continue }
                if before.isEmpty {
                    stage = "집중 모드 켜기"
                    _ = try await run(on, false)
                    stage = "켜기 후 상태 확인"
                    let name = try await verifiedStatus(target, afterStart: true)
                    owned = (target, name)
                    message = "연동 중 · " + name
                } else {
                    message = "기존 집중 모드 유지 · " + before
                }
            } catch {
                // Never infer ownership from a failed query or drop a verified
                // mode on a failed release. Retry always checks the name again.
                failed = true
                message = stage + " 실패 · " + error.localizedDescription
            }
            if target == requested { break }
        } while true
    }

    // Read-only retries cover the delay between Set Focus completing and
    // Get Current Focus reflecting the change. Never replay On or Off here.
    private func verifiedStatus(_ settings: FocusSettings, afterStart: Bool) async throws -> String {
        for delay in [0, 300, 700] {
            if delay > 0 { try await Task.sleep(for: .milliseconds(delay)) }
            do {
                let name = try await status(settings)
                if !afterStart || !name.isEmpty { return name }
            } catch {
                if delay == 700 || error as? Shortcuts.Failure == .timedOut { throw error }
            }
        }
        throw Shortcuts.Failure.invalidResult
    }

    private func status(_ settings: FocusSettings) async throws -> String {
        guard settings.isComplete, let id = settings.status else { throw Shortcuts.Failure.invalidResult }
        return try await run(id, true)
    }
}
