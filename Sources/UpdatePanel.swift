import SwiftUI

struct UpdateButton: View {
    @ObservedObject var updates: UpdateChecker
    let theme: Theme
    let compact: Bool
    let action: () -> Void

    var body: some View {
        let available = updates.available
        if compact {
            GlyphButton(symbol: available == nil ? "arrow.triangle.2.circlepath" : "arrow.down.circle.fill",
                        description: available.map { "PomoVim \($0.version) 업데이트" } ?? "업데이트 확인",
                        color: available == nil ? theme.muted : theme.green, size: 28, font: 13, action: action)
        } else if let release = available {
            Button(action: action) {
                Label("업데이트", systemImage: "arrow.down.circle.fill")
                    .foregroundStyle(theme.green).padding(.horizontal, 7).frame(height: 20)
            }
            .buttonStyle(KeyStyle(radius: 6, color: theme.green.opacity(0.10)))
            .help("PomoVim \(release.version) 다운로드")
        }
    }
}

struct UpdatePanel: View {
    @ObservedObject var updates: UpdateChecker
    let theme: Theme
    let close: () -> Void
    @State private var openFailed = false

    private var status: (symbol: String, title: String, detail: String, tint: Color) {
        if updates.checking {
            return ("", "새 버전을 확인하고 있어요", "GitHub Releases에 연결 중입니다.", theme.accent)
        }
        if let error = updates.errorMessage {
            return ("exclamationmark.triangle.fill", "업데이트를 확인하지 못했어요", error, theme.gold)
        }
        if let next = updates.available {
            let hint = next.hasDMG ? "DMG를 받은 뒤 앱을 종료하고 기존 앱을 교체하세요." : "GitHub에서 설치 파일과 변경 사항을 확인하세요."
            return ("arrow.down.circle.fill", "PomoVim \(next.version) 사용 가능", hint, theme.green)
        }
        if updates.latest != nil {
            return ("checkmark.circle.fill", "최신 버전을 사용 중이에요", "현재 설치된 버전보다 새로운 정식 릴리스가 없어요.", theme.green)
        }
        return ("arrow.triangle.2.circlepath", "업데이트 확인", "GitHub에서 최신 버전을 확인하세요.", theme.accent)
    }

    private func open(_ url: URL) {
        openFailed = !NSWorkspace.shared.open(url)
    }

    private func refresh() {
        openFailed = false
        Task { await updates.check(manual: true) }
    }

    var body: some View {
        let s = status
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 10) {
                Pixel("fruit").frame(width: 34, height: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text("PomoVim").font(.system(size: 18, weight: .bold, design: .monospaced))
                    Text("설치된 버전  \(updates.installed)").font(.system(size: 12)).foregroundStyle(theme.muted)
                }
                Spacer()
                GlyphButton(symbol: "xmark", description: "닫기", color: theme.muted, size: 25, font: 13, action: close)
            }
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 7) {
                    if updates.checking { ProgressView().controlSize(.small) }
                    else { Image(systemName: s.symbol).foregroundStyle(s.tint) }
                    Text(s.title).font(.system(size: 15, weight: .semibold))
                    Spacer()
                }
                Text(s.detail).foregroundStyle(theme.muted).fixedSize(horizontal: false, vertical: true)
            }
            .padding(14).background(theme.side, in: RoundedRectangle(cornerRadius: 12))
            Toggle("매일 자동으로 업데이트 확인", isOn: $updates.automatic)
                .toggleStyle(.switch).controlSize(.small).tint(theme.accent)
                .frame(maxWidth: .infinity, alignment: .leading)
            if openFailed { Text("브라우저를 열 수 없어요. 기본 브라우저 설정을 확인하세요.").foregroundStyle(theme.gold) }
            HStack(spacing: 10) {
                Button { open(updates.latest?.page ?? PomoRelease.releasesURL) } label: {
                    Label("GitHub 릴리스", systemImage: "arrow.up.right.square").foregroundStyle(theme.accent)
                }.buttonStyle(.plain)
                Spacer()
                if let download = updates.available?.download, updates.errorMessage == nil, !updates.checking {
                    Button { open(download) } label: {
                        Label("DMG 다운로드", systemImage: "arrow.down.to.line").foregroundStyle(theme.top)
                            .padding(.horizontal, 13).frame(height: 34)
                    }.buttonStyle(KeyStyle(color: theme.accent))
                } else {
                    Button(action: refresh) {
                        Text(updates.checking ? "확인 중…" : "다시 확인").foregroundStyle(theme.top)
                            .frame(width: 100, height: 34)
                    }.buttonStyle(KeyStyle(color: theme.accent)).disabled(updates.checking).opacity(updates.checking ? 0.5 : 1)
                }
            }.font(.system(size: 13, weight: .semibold))
        }
        .font(.system(size: 13, weight: .medium))
        .padding(20).frame(width: 390)
        .background(theme.base, in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(theme.muted.opacity(0.2)))
        .shadow(color: .black.opacity(0.4), radius: 30, y: 10)
        .onAppear(perform: refresh)
    }
}
