import SwiftUI
import MExplorerCore

struct ContentView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    @State private var settings = SettingsStore.shared
    @State private var searchText = ""

    var body: some View {
        @Bindable var model = model
        @Bindable var settings = settings
        NavigationSplitView {
            SidebarView()
                .navigationSplitViewColumnWidth(min: 170, ideal: 210, max: 360)
        } detail: {
            detailPanes
                .toolbar { toolbarContent }
                .navigationTitle("")
        }
        .searchable(text: $searchText, placement: .toolbar, prompt: L("Search"))
        .onSubmit(of: .search) {
            let query = searchText.trimmingCharacters(in: .whitespaces)
            if !query.isEmpty { model.runSearch(query: query) }
        }
        .sheet(item: $model.sheet) { kind in
            switch kind {
            case .info(let url): InfoSheet(url: url)
            case .search: SearchSheet()
            case .batchRename: BatchRenameSheet()
            default: InputSheet(kind: kind)
            }
        }
        .sheet(isPresented: $model.showPermissionSetup,
               onDismiss: { model.permissionSetupDismissed() }) {
            PermissionsView()
        }
        .alert(L("Error"), isPresented: Binding(
            get: { model.alertMessage != nil },
            set: { if !$0 { model.alertMessage = nil } }
        )) {
            Button(L("OK"), role: .cancel) {}
        } message: {
            Text(model.alertMessage ?? "")
        }
        .confirmationDialog(
            model.pendingDrop?.move == true
                ? L("Move %d items here?", model.pendingDrop?.sources.count ?? 0)
                : L("Copy %d items here?", model.pendingDrop?.sources.count ?? 0),
            isPresented: Binding(
                get: { model.pendingDrop != nil },
                set: { if !$0 { model.cancelPendingDrop() } }
            ),
            titleVisibility: .visible
        ) {
            Button(model.pendingDrop?.move == true ? L("Move") : L("Copy")) { model.confirmPendingDrop() }
            Button(L("Cancel"), role: .cancel) { model.cancelPendingDrop() }
        }
        .confirmationDialog(
            L("%d items with the same name already exist.",
              model.pendingTransfer?.conflicts.count ?? 0),
            isPresented: Binding(
                get: { model.pendingTransfer != nil },
                set: { if !$0 { model.cancelPendingTransfer() } }
            ),
            titleVisibility: .visible
        ) {
            Button(L("Keep Both")) { model.resolvePendingTransfer(.keepBoth) }
            Button(L("Replace"), role: .destructive) { model.resolvePendingTransfer(.replace) }
            Button(L("Skip")) { model.resolvePendingTransfer(.skip) }
            Button(L("Cancel"), role: .cancel) { model.cancelPendingTransfer() }
        } message: {
            Text(L("Replaced items are moved to the Trash."))
        }
        .overlay(alignment: .bottomTrailing) {
            if model.isBusy || model.isSearching {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    if model.isSearching {
                        Text(L("Searching…")).font(.caption)
                        Button(L("Cancel")) { model.cancelSearch() }
                            .controlSize(.small)
                    }
                }
                .padding(10)
                .glassPanel(cornerRadius: 10)
                .padding(12)
            }
        }
        .overlay(alignment: .bottom) {
            if let transfer = model.transfer {
                TransferProgressView(transfer: transfer,
                                     onCancel: { model.cancelTransfer() },
                                     onRemoveQueued: { model.cancelQueuedTransfer(id: $0) })
                    .padding(.bottom, 28)
            }
        }
        .frame(minWidth: 960, minHeight: 520)
        .onAppear {
            MenuBarController.shared.apply()
            // 창을 닫으면 NSWindow가 사라져 AppKit 쪽에서 되살릴 방법이 없다.
            // 뷰가 살아 있는 동안 여는 수단을 넘겨 둔다.
            MainWindowPresenter.shared.openMainWindow = { openWindow(id: MainWindow.id) }
        }
        .onReceive(NotificationCenter.default.publisher(
            for: NSApplication.didBecomeActiveNotification)) { _ in
            model.refreshVolumes()
        }
    }

    /// 듀얼 패인 + 프리뷰 (센터/프리뷰 경계는 드래그 리사이즈)
    private var detailPanes: some View {
        @Bindable var settings = settings
        return GeometryReader { geo in
            let previewW = model.showPreview ? CGFloat(settings.previewWidth) : 0
            let panesArea = max(320, geo.size.width - previewW)
            let leftW = panesArea * settings.centerFraction
            let rightW = panesArea - leftW
            let b2 = leftW
            let b3 = leftW + rightW

            ZStack(alignment: .topLeading) {
                HStack(spacing: 0) {
                    PaneView(side: .left).frame(width: leftW)
                    Divider()
                    PaneView(side: .right).frame(width: rightW)
                    if model.showPreview {
                        Divider()
                        PreviewPane().frame(width: previewW)
                    }
                }
                handle(at: b2, base: Double(leftW),
                       range: Double(panesArea) * 0.2...Double(panesArea) * 0.8,
                       onChange: { settings.centerFraction = $0 / Double(panesArea) },
                       onEnded: {
                           var f = $0 / Double(panesArea)
                           if abs(f - 0.5) < 0.06 { f = 0.5 } // 센터 마그넷
                           settings.centerFraction = f
                       })
                if model.showPreview {
                    handle(at: b3, base: settings.previewWidth, range: 220...520,
                           invert: true) { settings.previewWidth = $0 }
                }
            }
        }
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItemGroup(placement: .navigation) {
            Button { model.activePane.goBack() } label: {
                Image(systemName: "chevron.left")
            }
            .disabled(!model.activePane.history.canGoBack)
            Button { model.activePane.goForward() } label: {
                Image(systemName: "chevron.right")
            }
            .disabled(!model.activePane.history.canGoForward)
            Button { model.activePane.goUp() } label: {
                Image(systemName: "chevron.up")
            }
            .disabled(model.activePane.url.path == "/" || model.activePane.virtualTitle != nil)
        }
        // 지금 보고 있는(활성 패인의) 폴더 이름. 창 제목(`navigationTitle`)이 아니라
        // 툴바 항목이다 — 네이티브 크롬 전환 때 창 제목을 비운 것을 되돌리지 않으려는 것이고,
        // 제목으로 넣으면 Dock·창 메뉴에 뜨는 창 이름까지 같이 바뀐다.
        // macOS 26은 같은 자리(.navigation)의 항목을 유리 캡슐 하나로 묶는다 — 이름이 버튼 캡슐 안에
        // 들어가 한쪽으로 쏠려 보였다. 이름에는 공유 배경을 끄고 버튼 캡슐 밖에 따로 둔다.
        if #available(macOS 26, *) {
            ToolbarItem(placement: .navigation) { activeFolderTitle }
                .sharedBackgroundVisibility(.hidden)
        } else {
            ToolbarItem(placement: .navigation) { activeFolderTitle }
        }
        ToolbarItemGroup {
            Button { model.activePane.refresh() } label: {
                Image(systemName: "arrow.clockwise")
            }.help(L("Refresh"))
            Button { model.sheet = .newFolder } label: {
                Image(systemName: "folder.badge.plus")
            }.help(L("New Folder"))
            Button { model.sheet = .newFile } label: {
                Image(systemName: "doc.badge.plus")
            }.help(L("New File"))

            Divider()

            Button { model.copySelectionToOtherPane() } label: {
                Image(systemName: "doc.on.doc")
            }.help(L("Copy to Other Pane"))
            Button { model.moveSelectionToOtherPane() } label: {
                Image(systemName: "arrow.right.doc.on.clipboard")
            }.help(L("Move to Other Pane"))
            Button { model.trashSelection() } label: {
                Image(systemName: "trash")
            }.help(L("Move to Trash"))

            Divider()

            Button { model.showPreview.toggle() } label: {
                Image(systemName: "sidebar.right")
            }.help(L("Toggle Preview"))
        }
    }

    private var activeFolderTitle: some View {
        Text(activeFolderName)
            .font(.headline)
            .lineLimit(1)
            .truncationMode(.middle)
            .foregroundStyle(.primary)
            .padding(.leading, 4)
            .help(activeFolderName)
    }

    /// 툴바에 띄울 이름. 검색·태그 결과면 실제 디렉토리가 아니므로 그 제목을 쓰고,
    /// 볼륨 루트는 `/`라 `lastPathComponent`가 비어 볼륨 이름으로 떨어진다(PathBar와 같은 규칙).
    private var activeFolderName: String {
        let pane = model.activePane
        if let virtual = pane.virtualTitle { return virtual }
        return VolumeService.volumeName(forRoot: pane.url) ?? pane.url.lastPathComponent
    }

    /// 듀얼 패인 내 경계 리사이즈 핸들 오버레이
    private func handle(at x: CGFloat, base: Double, range: ClosedRange<Double>,
                        invert: Bool = false,
                        onChange: @escaping (Double) -> Void,
                        onEnded: ((Double) -> Void)? = nil) -> some View {
        ResizeDivider(base: base, range: range, invert: invert,
                      onChange: onChange, onEnded: onEnded)
            .frame(maxHeight: .infinity)
            .offset(x: x - 4)
    }
}
