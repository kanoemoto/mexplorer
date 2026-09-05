import SwiftUI
import MExplorerCore

struct ContentView: View {
    @Environment(AppModel.self) private var model
    @State private var settings = SettingsStore.shared

    var body: some View {
        @Bindable var model = model
        @Bindable var settings = settings
        VStack(spacing: 0) {
            TopToolbar()
            Divider()
            GeometryReader { geo in
                let dividerW: CGFloat = 8
                let previewW = model.showPreview ? CGFloat(settings.previewWidth) : 0
                let dividerCount: CGFloat = model.showPreview ? 3 : 2
                let panesTotal = max(320, geo.size.width - CGFloat(settings.sidebarWidth)
                                     - previewW - dividerW * dividerCount)
                let leftW = panesTotal * settings.centerFraction
                let rightW = panesTotal - leftW

                HStack(spacing: 0) {
                    SidebarView()
                        .frame(width: CGFloat(settings.sidebarWidth))
                    ResizeDivider { dx in
                        settings.sidebarWidth = min(360, max(150, settings.sidebarWidth + dx))
                    }
                    PaneView(side: .left)
                        .frame(width: leftW)
                    ResizeDivider(onDrag: { dx in
                        let fraction = settings.centerFraction + dx / panesTotal
                        settings.centerFraction = min(0.8, max(0.2, fraction))
                    }, onEnded: {
                        // 센터 마그넷: 놓을 때 중앙 근처면 정확히 반으로 스냅
                        if abs(settings.centerFraction - 0.5) < 0.06 {
                            settings.centerFraction = 0.5
                        }
                    })
                    PaneView(side: .right)
                        .frame(width: rightW)
                    if model.showPreview {
                        ResizeDivider { dx in
                            settings.previewWidth = min(520, max(220, settings.previewWidth - dx))
                        }
                        PreviewPane()
                            .frame(width: previewW)
                    }
                }
            }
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
            L("Copy %d items here?", model.pendingDrop?.sources.count ?? 0),
            isPresented: Binding(
                get: { model.pendingDrop != nil },
                set: { if !$0 { model.cancelPendingDrop() } }
            ),
            titleVisibility: .visible
        ) {
            Button(L("Copy")) { model.confirmPendingDrop() }
            Button(L("Cancel"), role: .cancel) { model.cancelPendingDrop() }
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
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
                .padding(12)
            }
        }
        .overlay(alignment: .bottom) {
            if let transfer = model.transfer {
                TransferProgressView(transfer: transfer) { model.cancelTransfer() }
                    .padding(.bottom, 28)
            }
        }
        .frame(minWidth: 960, minHeight: 520)
        .onAppear { MenuBarController.shared.apply() }
    }
}
