import SwiftUI
import MExplorerCore

/// ForkLift식 상단 툴바: 내비게이션·작업 아이콘 그룹 + 우측 검색창.
struct TopToolbar: View {
    @Environment(AppModel.self) private var model
    @State private var settings = SettingsStore.shared
    @State private var searchText = ""

    private var pane: PaneModel { model.activePane }

    var body: some View {
        HStack(spacing: 6) {
            // 내비게이션
            group {
                iconButton("chevron.left", help: L("Back"),
                           disabled: !pane.history.canGoBack) { pane.goBack() }
                iconButton("chevron.right", help: L("Forward"),
                           disabled: !pane.history.canGoForward) { pane.goForward() }
                iconButton("chevron.up", help: L("Enclosing Folder"),
                           disabled: pane.url.path == "/" || pane.virtualTitle != nil) { pane.goUp() }
            }

            Divider().frame(height: 18)

            // 파일 작업
            group {
                iconButton("arrow.clockwise", help: L("Refresh")) { pane.refresh() }
                iconButton("folder.badge.plus", help: L("New Folder")) { model.sheet = .newFolder }
                iconButton("doc.badge.plus", help: L("New File")) { model.sheet = .newFile }
            }

            Divider().frame(height: 18)

            // 패인 간 전송
            group {
                iconButton("doc.on.doc", help: L("Copy to Other Pane")) {
                    model.copySelectionToOtherPane()
                }
                iconButton("arrow.right.doc.on.clipboard", help: L("Move to Other Pane")) {
                    model.moveSelectionToOtherPane()
                }
                iconButton("trash", help: L("Move to Trash")) { model.trashSelection() }
            }

            Spacer(minLength: 12)

            // 프리뷰 토글
            iconButton(model.showPreview ? "sidebar.right" : "sidebar.right",
                       help: L("Toggle Preview"),
                       active: model.showPreview) { model.showPreview.toggle() }

            // 검색창
            HStack(spacing: 4) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                TextField(L("Search"), text: $searchText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .frame(width: 150)
                    .onSubmit {
                        let q = searchText.trimmingCharacters(in: .whitespaces)
                        if !q.isEmpty { model.runSearch(query: q) }
                    }
                if !searchText.isEmpty {
                    Button {
                        searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(.tertiary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Color(nsColor: .textBackgroundColor),
                        in: RoundedRectangle(cornerRadius: 7))
            .overlay(
                RoundedRectangle(cornerRadius: 7)
                    .stroke(Color(nsColor: .separatorColor), lineWidth: 0.5)
            )
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    @ViewBuilder
    private func group<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        HStack(spacing: 2) { content() }
    }

    private func iconButton(_ symbol: String, help: String,
                            disabled: Bool = false, active: Bool = false,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13))
                .frame(width: 26, height: 24)
                .background(active ? Color.accentColor.opacity(0.18) : Color.clear,
                            in: RoundedRectangle(cornerRadius: 6))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(disabled ? AnyShapeStyle(.tertiary) : AnyShapeStyle(.primary))
        .disabled(disabled)
        .help(help)
    }
}
