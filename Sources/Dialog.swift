import SwiftUI

struct Dialog: View {
    @ObservedObject var store: TimerStore
    let panel: Panel
    @State private var name: String
    @State private var badge: Badge
    @State private var minutes: String
    @State private var seconds: String
    @FocusState private var focused: Field?
    private enum Field { case name, minutes, seconds }

    init(store: TimerStore, panel: Panel) {
        self.store = store
        self.panel = panel
        let item = store.item
        let value = panel == .add ? 1500 : item.duration
        _name = State(initialValue: panel == .add ? "" : item.name)
        _badge = State(initialValue: panel == .add ? .timer : item.badge)
        _minutes = State(initialValue: String(value/60))
        _seconds = State(initialValue: String(format: "%02d",value%60))
    }
    private var t: Theme { store.theme }
    private var duration: Int? { Countdown.seconds(minutes: minutes,seconds: seconds) }
    private var info: (title: String, action: String) {
        switch panel {
        case .add: ("타이머 추가","추가")
        case .time: ("시간 직접 설정","적용")
        case .edit: ("이름 및 아이콘 변경","저장")
        case .shortcuts: ("키보드 단축키","닫기")
        case .focus: ("Mac 집중 모드","닫기")
        case .updates: ("업데이트 확인","닫기")
        case .remove: ("타이머 삭제","삭제")
        case .replace: ("시간 변경","변경")
        }
    }

    private func submit() {
        switch panel {
        case .add,.edit:
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            store.save(name: trimmed.isEmpty ? "타이머 \(store.space.entries.count + 1)" : String(trimmed.prefix(24)),
                       badge: badge, seconds: duration ?? store.item.duration, adding: panel == .add)
        case .time:
            if let duration { store.setDuration(duration) }
        case .shortcuts, .focus, .updates: store.panel = nil
        case .remove: store.remove()
        case .replace(let seconds): store.reset(seconds)
        }
    }

    var body: some View {
        VStack(alignment: .leading,spacing: 16) {
            HStack {
                Text(info.title).font(.system(size: 18,weight: .bold))
                Spacer()
                GlyphButton(symbol: "xmark",description: "닫기",color: t.muted,size: 24,font: 13) { store.panel = nil }
            }
            if panel == .edit || panel == .add {
                VStack(alignment: .leading,spacing: 12) {
                    TextField("타이머 \(store.space.entries.count + 1)",text: $name)
                        .focused($focused,equals: .name)
                        .textFieldStyle(.plain).font(.system(size: 15))
                        .accessibilityLabel("타이머 이름")
                        .padding(.horizontal,12).frame(height: 36)
                        .background(t.side,in: RoundedRectangle(cornerRadius: 8))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(focused == .name ? t.accent : t.edge))
                        .onChange(of: name) { _, new in if new.count > 24 { name = String(new.prefix(24)) } }
                    HStack(spacing: 0) {
                        ForEach(Badge.allCases,id: \.self) { symbol in
                            let color = t.tint(symbol)
                            if symbol != Badge.allCases.first { Spacer() }
                            Button { badge = symbol } label: {
                                Image(systemName: symbol.rawValue).font(.system(size: 15,weight: .semibold))
                                    .foregroundStyle(color).frame(width: 33,height: 33)
                            }
                            .buttonStyle(KeyStyle(color: badge == symbol ? color.opacity(0.14) : t.raised,
                                                  border: badge == symbol ? color : .clear))
                            .accessibilityLabel(symbol.label).help(symbol.label)
                        }
                    }
                }
            }
            if panel == .time || panel == .add { durationForm }
            if panel == .shortcuts { shortcuts }
            if panel == .remove {
                Text("‘\(store.item.name)’ 타이머를 삭제할까요?\(store.space.entries.count == 1 ? " 기본 집중 타이머가 새로 생깁니다." : "")")
                    .foregroundStyle(t.muted).font(.system(size: 15)).fixedSize(horizontal: false, vertical: true)
            }
            if case .replace(let newValue) = panel {
                Text("‘\(store.item.name)’ 타이머를 초기화하고 시간을 \(Countdown.clock(newValue))로 설정할까요?")
                    .foregroundStyle(t.muted).font(.system(size: 15)).fixedSize(horizontal: false,vertical: true)
            }
            HStack(spacing: 10) {
                Spacer()
                if panel != .shortcuts {
                    Button { store.panel = nil } label: {
                        Text("취소").frame(width: 74,height: 36)
                    }.buttonStyle(KeyStyle(color: t.raised))
                }
                let valid = (panel != .time && panel != .add) || duration != nil
                Button(action: submit) {
                    Text(info.action).foregroundStyle(t.top).frame(width: 90,height: 36)
                }.buttonStyle(KeyStyle(color: panel == .remove ? t.red : t.accent))
                    .keyboardShortcut(.defaultAction)
                    .disabled(!valid).opacity(valid ? 1 : 0.35)
            }.font(.system(size: 14,weight: .semibold))
        }
        .padding(20).frame(width: 378)
        .background(t.base,in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(t.muted.opacity(0.2)))
        .shadow(color: .black.opacity(0.4),radius: 30,y: 10)
        .onAppear {
            if panel == .edit || panel == .add { focused = .name }
            else if panel == .time { focused = .minutes }
        }
    }

    private func numeric(_ value: Binding<String>,_ label: String,_ field: Field) -> some View {
        HStack(spacing: 6) {
            TextField("00",text: value).textFieldStyle(.plain).multilineTextAlignment(.center)
                .focused($focused,equals: field)
                .font(.system(size: 24,weight: .semibold,design: .monospaced)).frame(width: 54)
                .accessibilityLabel(label).onChange(of: value.wrappedValue) { _, new in
                    let text = String(new.filter { $0.isASCII && $0.isNumber }.prefix(3))
                    if text != new { value.wrappedValue = text }
                }
            Text(label).font(.system(size: 14,weight: .medium)).foregroundStyle(t.muted)
        }
        .onChange(of: focused) { _, next in
            if next == field {
                DispatchQueue.main.async {
                    (NSApp.keyWindow?.firstResponder as? NSTextView)?.selectAll(nil)
                }
            }
        }
        .frame(width: 98,height: 44)
        .background(t.side,in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(focused == field ? t.accent : t.edge))
    }

    private var durationForm: some View {
        VStack(spacing: 10) {
            HStack(spacing: 14) {
                numeric($minutes,"분",.minutes)
                Text(":").font(.system(size: 23,weight: .bold)).foregroundStyle(t.muted)
                numeric($seconds,"초",.seconds)
            }
            Text(duration == nil ? "1초에서 60분 사이로 입력하세요. 초는 0~59까지입니다." : "최소 1초  ·  최대 60분")
                .font(.system(size: 12)).foregroundStyle(duration == nil ? t.red : t.muted)
            HStack(spacing: 6) {
                ForEach(Countdown.presets,id: \.self) { minute in
                    Button {
                        minutes = String(minute)
                        seconds = "00"
                    } label: {
                        Text("\(minute)분").font(.system(size: 12,weight: .semibold))
                            .frame(maxWidth: .infinity).frame(height: 29)
                            .foregroundStyle(duration == minute*60 ? t.accent : t.muted)
                    }.buttonStyle(KeyStyle(radius: 7,color: t.raised))
                }
            }
        }
    }
    private var shortcuts: some View {
        VStack(spacing: 7) {
            ForEach([["시작 / 일시정지","Space"],["초기화","R"],["이전 / 다음 타이머","K / J"],
                     ["타이머 추가","N"],["시간 직접 설정","T"],["빠른 설정","1 – 7"],
                     ["타이머 목록 보기 / 숨기기","⌃⌘S"],["미니 모드","M"],["항상 위","P"],["단축키 보기","?"]],id: \.self) { pair in
                HStack {
                    Text(pair[0]).foregroundStyle(t.muted)
                    Spacer()
                    Text(pair[1]).font(.system(size: 12,weight: .semibold,design: .monospaced)).foregroundStyle(t.accent)
                        .padding(.horizontal,8).frame(height: 22).background(t.raised,in: RoundedRectangle(cornerRadius: 5))
                }
            }
        }
    }
}
