import SwiftUI
import MExplorerCore

struct ContentView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        HStack(spacing: 0) {
            SidebarView()
                .frame(width: 210)
            Divider()
            PaneView(side: .left)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider()
            PaneView(side: .right)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            if model.showPreview {
                Divider()
                PreviewPane()
                    .frame(width: 300)
            }
        }
        .toolbar { toolbarContent }
        .sheet(item: $model.sheet) { kind in
            InputSheet(kind: kind)
        }
        .alert("오류", isPresented: Binding(
            get: { model.alertMessage != nil },
            set: { if !$0 { model.alertMessage = nil } }
        )) {
            Button("확인", role: .cancel) {}
        } message: {
            Text(model.alertMessage ?? "")
        }
        .overlay(alignment: .bottomTrailing) {
            if model.isBusy {
                ProgressView()
                    .controlSize(.small)
                    .padding(12)
            }
        }
        .frame(minWidth: 900, minHeight: 500)
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItemGroup {
            Button {
                model.copySelectionToOtherPane()
            } label: {
                Label("반대 패인으로 복사", systemImage: "doc.on.doc")
            }
            .help("선택 항목을 반대 패인으로 복사 (F5)")

            Button {
                model.moveSelectionToOtherPane()
            } label: {
                Label("반대 패인으로 이동", systemImage: "arrow.right.doc.on.clipboard")
            }
            .help("선택 항목을 반대 패인으로 이동 (F6)")

            Divider()

            Button {
                model.sheet = .newFolder
            } label: {
                Label("새 폴더", systemImage: "folder.badge.plus")
            }
            .help("새 폴더 (⇧⌘N)")

            Button {
                model.sheet = .newFile
            } label: {
                Label("새 파일", systemImage: "doc.badge.plus")
            }
            .help("새 파일 (⌃⌘N)")

            Button {
                model.trashSelection()
            } label: {
                Label("휴지통", systemImage: "trash")
            }
            .help("휴지통으로 이동 (⌘⌫)")

            Divider()

            Button {
                model.sheet = .goTo
            } label: {
                Label("이동", systemImage: "arrow.turn.down.right")
            }
            .help("폴더 경로로 이동 (⇧⌘G)")

            Button {
                model.showPreview.toggle()
            } label: {
                Label("프리뷰", systemImage: "sidebar.right")
            }
            .help("프리뷰 패널 토글 (⌥⌘P)")
        }
    }
}
