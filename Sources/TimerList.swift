import SwiftUI

struct TimerList: View {
    @ObservedObject var store: TimerStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drag: RowDrag?
    @GestureState private var isDragging = false
    @State private var top: CGFloat = 0
    private var entries: [Countdown] { store.space.entries }
    private var t: Theme { store.theme }
    private static let inset: CGFloat = 10
    private static let spacing: CGFloat = 4
    private static let stride = TimerRow.height + spacing

    private struct RowDrag {
        let id: UUID
        let source: Int
        let grabOffset: CGFloat
        var point: CGPoint

        func target(top: CGFloat, count: Int) -> Int {
            let row = ((point.y - grabOffset - top) / TimerList.stride).rounded()
            return min(count - 1, max(0, Int(row)))
        }

        func shift(_ index: Int, target: Int) -> CGFloat {
            if source < index && index <= target { return -TimerList.stride }
            if target <= index && index < source { return TimerList.stride }
            return 0
        }
    }

    var body: some View {
        ScrollViewReader { proxy in
            GeometryReader { viewport in
                let bounds = CGRect(origin: .zero, size: viewport.size)
                let active = drag.flatMap { bounds.contains($0.point) ? $0 : nil }
                let target = active?.target(top: top, count: entries.count)
                let direction = scrollDirection(active, height: bounds.height)
                ScrollView {
                    LazyVStack(spacing: Self.spacing) {
                        ForEach(Array(entries.enumerated()), id: \.element.id) { index, item in
                            TimerRow(store: store, item: item)
                                .opacity(active?.id == item.id ? 0 : 1)
                                .offset(y: active?.shift(index, target: target ?? index) ?? 0)
                                .animation(reduceMotion || active == nil ? nil : .easeOut(duration: 0.13), value: target)
                                .id(item.id)
                        }
                        Button { store.panel = .add } label: {
                            Label("타이머 추가",systemImage: "plus")
                                .font(.system(size: 13,weight: .semibold)).foregroundStyle(t.muted)
                                .frame(maxWidth: .infinity).frame(height: 35)
                                .overlay(RoundedRectangle(cornerRadius: 9)
                                    .strokeBorder(t.muted.opacity(0.32),style: StrokeStyle(lineWidth: 1,dash: [4,4])))
                        }.buttonStyle(KeyStyle()).padding(.top,7)
                    }
                    .padding(.horizontal,Self.inset).padding(.bottom,5)
                    .onGeometryChange(for: CGFloat.self) { frame in
                        frame.frame(in: .scrollView).minY
                    } action: { top = $0 }
                }
                .simultaneousGesture(reordering(in: bounds))
                .onChange(of: isDragging) { _, active in
                    if !active { drag = nil }
                }
                .overlay(alignment: .top) {
                    if let active, let item = entries.first(where: { $0.id == active.id }) {
                        TimerRow(store: store, item: item)
                            .background(t.raised, in: RoundedRectangle(cornerRadius: 11))
                            .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(t.tint(item.badge)))
                            .shadow(color: .black.opacity(0.35), radius: 6, y: 3)
                            .padding(.horizontal, Self.inset)
                            .offset(y: min(bounds.height - TimerRow.height, max(0, active.point.y - active.grabOffset)))
                            .allowsHitTesting(false).accessibilityHidden(true)
                    }
                }
                .task(id: direction) {
                    guard direction != 0 else { return }
                    while !Task.isCancelled {
                        do { try await Task.sleep(for: .milliseconds(130)) } catch { return }
                        // The last fully visible row ends one spacing before the next row starts.
                        let next = direction < 0
                            ? Int(ceil(-top / Self.stride)) - 1
                            : Int(floor((bounds.height - top + Self.spacing) / Self.stride))
                        guard entries.indices.contains(next) else { return }
                        proxy.scrollTo(entries[next].id, anchor: direction < 0 ? .top : .bottom)
                    }
                }
                .onChange(of: store.space.selected) { _, id in
                    withAnimation(.easeOut(duration: 0.18)) { proxy.scrollTo(id) }
                }
                .onAppear { proxy.scrollTo(store.space.selected) }
            }
        }
    }

    private func scrollDirection(_ drag: RowDrag?, height: CGFloat) -> Int {
        guard let y = drag?.point.y else { return 0 }
        return y < 24 ? -1 : y > height - 24 ? 1 : 0
    }

    // Track the gesture on the viewport so a long drag survives recycling of the source row.
    private func reordering(in bounds: CGRect) -> some Gesture {
        DragGesture(minimumDistance: 5, coordinateSpace: .local)
            .updating($isDragging) { _, active, _ in active = true }
            .onChanged { value in
                if drag == nil {
                    let start = value.startLocation
                    let y = start.y - top
                    let i = Int(floor(y / Self.stride))
                    let grabOffset = y - CGFloat(i) * Self.stride
                    guard entries.count > 1, entries.indices.contains(i), grabOffset < TimerRow.height,
                          start.x >= Self.inset, start.x < bounds.width - Self.inset - TimerRow.controlWidth else { return }
                    drag = RowDrag(id: entries[i].id, source: i, grabOffset: grabOffset, point: value.location)
                }
                drag?.point = value.location
            }
            .onEnded { value in
                defer { drag = nil }
                guard var drag, bounds.contains(value.location) else { return }
                drag.point = value.location
                store.reorder(drag.id, to: drag.target(top: top, count: entries.count))
            }
    }
}

private struct TimerRow: View {
    static let height: CGFloat = 55
    private static let buttonSize: CGFloat = 26
    private static let padding: CGFloat = 10
    static let controlWidth = buttonSize + padding
    @ObservedObject var store: TimerStore
    let item: Countdown
    @State private var hovering = false
    private var t: Theme { store.theme }
    private var chosen: Bool { item.id == store.space.selected }
    private var tint: Color { t.tint(item.badge) }

    @ViewBuilder private var moveActions: some View {
        Button("위로 이동") { store.shift(item.id, up: true) }
            .disabled(item.id == store.space.entries.first?.id)
        Button("아래로 이동") { store.shift(item.id, up: false) }
            .disabled(item.id == store.space.entries.last?.id)
    }

    var body: some View {
        HStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: hovering && store.space.entries.count > 1 ? "line.3.horizontal" : item.badge.rawValue)
                    .font(.system(size: 14,weight: .semibold))
                    .frame(width: 30,height: 30).foregroundStyle(tint)
                    .background(tint.opacity(0.13),in: RoundedRectangle(cornerRadius: 10))
                VStack(alignment: .leading,spacing: 4) {
                    Text(item.name).font(.system(size: 13,weight: .semibold)).lineLimit(1)
                    HStack(spacing: 4) {
                        if item.phase == .finished {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(t.green)
                        } else if item.phase == .paused {
                            Image(systemName: "pause.fill").font(.system(size: 9)).foregroundStyle(t.gold)
                        }
                        Text(item.display(store.now))
                            .font(.system(size: 12,weight: .medium,design: .monospaced))
                            .foregroundStyle(chosen || item.phase == .running ? tint : t.muted)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.leading,Self.padding).frame(maxWidth: .infinity,alignment: .leading).frame(height: Self.height)
            .contentShape(Rectangle())
            .onTapGesture { store.select(item.id) }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { store.select(item.id) }
            .accessibilityActions { moveActions }
            .onHover { hovering = $0 }
            .help(store.space.entries.count > 1 ? "\(item.name) · 드래그해서 순서 변경" : item.name)
            GlyphButton(symbol: item.phase.symbol,description: "\(item.name) \(item.phase.verb)",
                        color: item.phase == .running ? t.top : (chosen ? tint : t.muted),size: Self.buttonSize,font: 10,
                        fill: item.phase == .running ? tint : t.text.opacity(0.07)) {
                store.toggle(item.id)
            }
            .padding(.trailing,Self.padding)
        }
        .background(chosen ? tint.opacity(0.135) : .clear,in: RoundedRectangle(cornerRadius: 11))
        .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(chosen ? tint.opacity(0.44) : .clear,lineWidth: 1))
        .contextMenu {
            moveActions
            Divider()
            Button("이름 및 아이콘 변경") { store.select(item.id); store.panel = .edit }
            Button("시간 설정") { store.select(item.id); store.panel = .time }
            Button("복제") { store.select(item.id); store.duplicate() }
            Divider()
            Button("삭제", role: .destructive) { store.select(item.id); store.panel = .remove }
        }
    }
}
