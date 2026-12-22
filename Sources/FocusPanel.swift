import SwiftUI

struct FocusButton: View {
    @ObservedObject var store: TimerStore
    @ObservedObject var focus: FocusCoordinator

    var body: some View {
        let linked = store.space.focus?.enabled == true
        let tint = focus.failed ? store.theme.gold : (linked ? store.theme.accent : store.theme.muted)
        let detail = focus.message.isEmpty ? (linked ? "연동 켬" : "연동 끔") : focus.message
        GlyphButton(symbol: focus.failed ? "exclamationmark.triangle" : (linked ? "moon.fill" : "moon"),
                    description: "Mac 집중 모드 · " + detail, color: tint, size: 26, font: 14,
                    fill: linked ? tint.opacity(0.14) : .clear) {
            store.panel = .focus
        }
    }
}

struct FocusPanel: View {
    @ObservedObject var store: TimerStore
    @ObservedObject private var focus: FocusCoordinator
    @State private var draft: FocusSettings
    @State private var shortcuts = [MacShortcut]()
    @State private var loading = true
    @State private var checking = false
    @State private var result = ""
    @State private var warning = false
    @State private var guide = false
    private var t: Theme { store.theme }

    init(store: TimerStore) {
        self.store = store
        focus = store.focus
        let timer = store.space.entries.first { $0.name == "집중" } ?? store.item
        _draft = State(initialValue: store.space.focus ?? FocusSettings(timerID: timer.id))
    }

    private func available(_ id: UUID?) -> Bool {
        shortcuts.contains { $0.id == id }
    }

    private var ready: Bool {
        draft.canRun(with: Set(shortcuts.map(\.id)))
    }

    private var hint: String {
        if loading { return "이 Mac의 단축어를 불러오는 중…" }
        if checking { return "상태 확인 단축어를 실행하는 중…" }
        if !result.isEmpty { return result }
        if !focus.message.isEmpty && draft == store.space.focus { return focus.message }
        if !ready { return "서로 다른 단축어 3개를 선택하세요." }
        return "이미 켜져 있는 집중 모드는 그대로 유지해요."
    }

    private func refresh(showGuideIfEmpty: Bool = false) async {
        loading = true
        warning = false
        result = ""
        defer { loading = false }
        do {
            let items = try await Shortcuts.list()
            shortcuts = items
            func match(_ name: String) -> UUID? {
                let found = items.filter { $0.name == name }
                return found.count == 1 ? found.first?.id : nil
            }
            if draft.status == nil { draft.status = match("PomoVim Status") }
            if draft.turnOn == nil { draft.turnOn = match("PomoVim On") }
            if draft.turnOff == nil { draft.turnOff = match("PomoVim Off") }
            if items.isEmpty {
                result = "단축어를 만든 다음 새로고침하세요."
                guide = showGuideIfEmpty
            }
        } catch {
            shortcuts = []
            warning = true
            result = "단축어 앱을 열고 다시 불러와 주세요."
        }
    }

    private func check() async {
        guard let id = draft.status, available(id) else { return }
        checking = true
        defer { checking = false }
        do {
            let name = try await Shortcuts.run(id, readStatus: true)
            result = name.isEmpty ? "상태 확인 완료 · 현재 집중 모드 꺼짐" : "현재 집중 모드 · " + name
            warning = false
        } catch {
            result = "상태 확인 실패 · " + error.localizedDescription
            warning = true
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 9) {
                Image(systemName: "moon.stars.fill").foregroundStyle(t.accent)
                Text("Mac 집중 모드").font(.system(size: 18, weight: .bold))
                Spacer()
                Toggle("자동 연동", isOn: $draft.enabled).toggleStyle(.switch).tint(t.accent)
                    .disabled(guide || checking)
            }
            if guide {
                instructions
            } else {
                Text("선택한 타이머를 시작하면 켜고, 일시정지하거나 끝내면 꺼요.")
                    .font(.system(size: 13)).foregroundStyle(t.muted)
                VStack(spacing: 8) {
                    row("타이머", "timer") {
                        Picker("타이머", selection: $draft.timerID) {
                            ForEach(store.space.entries) { item in
                                Text(item.name).tag(item.id)
                            }
                        }
                    }
                    Divider()
                    picker("상태 확인", "eye", $draft.status)
                    picker("시작할 때", "play.fill", $draft.turnOn)
                    picker("멈출 때", "pause.fill", $draft.turnOff)
                }
                .disabled(loading || checking)
                .padding(12).background(t.side, in: RoundedRectangle(cornerRadius: 12))
                HStack(spacing: 6) {
                    Button("단축어 설정 방법") { guide = true }.foregroundStyle(t.accent)
                    Spacer()
                    if focus.failed && draft == store.space.focus {
                        Button("다시 시도") {
                            result = ""
                            warning = false
                            focus.retry()
                        }.foregroundStyle(t.gold).disabled(checking || loading || focus.busy)
                    }
                    Button("상태 확인") { Task { await check() } }
                        .disabled(!available(draft.status) || checking || loading || focus.busy)
                        .help("선택한 상태 확인 단축어만 실행")
                    GlyphButton(symbol: "arrow.clockwise", description: "단축어 새로고침",
                                color: t.muted, size: 24, font: 13) {
                        Task { await refresh() }
                    }.disabled(loading || checking)
                }.buttonStyle(.plain)
                Text(hint).foregroundStyle(warning || (focus.failed && result.isEmpty) ? t.gold : t.muted)
                    .lineLimit(2).frame(height: 34, alignment: .topLeading)
            }
            HStack(spacing: 10) {
                Button {
                    NSWorkspace.shared.open(URL(string: "shortcuts://")!)
                } label: {
                    Label("단축어 열기", systemImage: "arrow.up.forward.app")
                }.buttonStyle(.plain).foregroundStyle(t.accent)
                Spacer()
                if guide {
                    Button {
                        guide = false
                        Task { await refresh() }
                    } label: {
                        Text("돌아가기").foregroundStyle(t.top).frame(width: 90,height: 34)
                    }.buttonStyle(KeyStyle(color: t.accent))
                } else {
                    Button { store.panel = nil } label: {
                        Text("취소").frame(width: 70,height: 34)
                    }.buttonStyle(KeyStyle(color: t.raised))
                    let valid = !checking && !loading && (!draft.enabled || ready)
                    Button { store.setFocus(draft) } label: {
                        Text("저장").foregroundStyle(t.top).frame(width: 76,height: 34)
                    }.buttonStyle(KeyStyle(color: t.accent))
                        .keyboardShortcut(.defaultAction).disabled(!valid).opacity(valid ? 1 : 0.36)
                }
            }
        }
        .padding(20).frame(width: 422)
        .font(.system(size: 13, weight: .medium))
        .background(t.base,in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(t.muted.opacity(0.24)))
        .shadow(color: .black.opacity(0.4),radius: 30,y: 10)
        .task { await refresh(showGuideIfEmpty: true) }
        .onChange(of: draft.status) { result = ""; warning = false }
    }

    private var instructions: some View {
        VStack(alignment: .leading, spacing: 13) {
            Text("단축어 앱에서 아래 세 개를 만들면 이름으로 자동 선택해요. 이미 만든 단축어도 목록에서 고를 수 있어요.")
                .foregroundStyle(t.muted)
            VStack(alignment: .leading, spacing: 10) {
                step("PomoVim Status", "현재 집중 모드 가져오기 → 입력에서 텍스트 가져오기")
                step("PomoVim On", "집중 모드 설정 → 원하는 모드 켬 → 끌 때까지")
                step("PomoVim Off", "집중 모드 설정 → 같은 모드 끔")
            }.padding(14).frame(maxWidth: .infinity, alignment: .leading)
                .background(t.side, in: RoundedRectangle(cornerRadius: 12))
            Text("켜기와 끄기에 같은 모드를 지정하세요. 전환 동작은 피하고, 상태 확인에는 조회 동작만 넣으세요.")
                .foregroundStyle(t.muted)
        }.fixedSize(horizontal: false, vertical: true)
    }

    private func step(_ name: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(name).font(.system(size: 13, weight: .bold, design: .monospaced)).foregroundStyle(t.accent)
            Text(text)
        }
    }

    private func row<Content: View>(_ title: String, _ symbol: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol).frame(width: 18).foregroundStyle(t.accent)
            Text(title).frame(width: 74,alignment: .leading)
            content().labelsHidden().pickerStyle(.menu).frame(maxWidth: .infinity, alignment: .trailing)
        }.frame(height: 27)
    }

    private func picker(_ title: String, _ symbol: String, _ id: Binding<UUID?>) -> some View {
        row(title, symbol) {
            Picker(title, selection: id) {
                Text("단축어 선택").tag(UUID?.none)
                if let saved = id.wrappedValue, !available(saved) {
                    Text(loading ? "불러오는 중…" : "단축어를 다시 선택하세요").tag(Optional(saved))
                }
                ForEach(shortcuts) { shortcut in
                    Text(shortcut.name).tag(Optional(shortcut.id))
                }
            }
        }
    }
}
