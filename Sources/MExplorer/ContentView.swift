import SwiftUI
import MExplorerCore

struct ContentView: View {
    @Environment(AppModel.self) private var model
    @State private var settings = SettingsStore.shared

    var body: some View {
        @Bindable var model = model
        @Bindable var settings = settings
        HStack(spacing: 0) {
            // 사이드바: 왼쪽에서 전체 높이를 차지하는 독립 영역
            SidebarView()
                .frame(width: CGFloat(settings.sidebarWidth))
            Divider()
            // 툴바 + 패인 영역
            VStack(spacing: 0) {
                TopToolbar()
                Divider()
                GeometryReader { geo in
                    let previewW = model.showPreview ? CGFloat(settings.previewWidth) : 0
                    let panesArea = max(320, geo.size.width - previewW)
                    let leftW = panesArea * settings.centerFraction
                    let rightW = panesArea - leftW
                    let b2 = leftW                 // 좌패인 | 우패인 (센터)
                    let b3 = leftW + rightW        // 우패인 | 프리뷰

                    ZStack(alignment: .topLeading) {
                        HStack(spacing: 0) {
                            PaneView(side: .left).frame(width: leftW)
                            PaneView(side: .right).frame(width: rightW)
                            if model.showPreview {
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
        }
        .overlay(alignment: .topLeading) {
            // 사이드바 리사이즈 핸들(전체 높이)
            handle(at: CGFloat(settings.sidebarWidth), base: settings.sidebarWidth,
                   range: 150...360) { settings.sidebarWidth = $0 }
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
                .glassPanel(cornerRadius: 10)
                .padding(12)
            }
        }
        .overlay(alignment: .bottom) {
            if let transfer = model.transfer {
                TransferProgressView(transfer: transfer) { model.cancelTransfer() }
                    .padding(.bottom, 28)
            }
        }
        .background(WindowConfigurator(glass: settings.liquidGlass))
        .frame(minWidth: 960, minHeight: 520)
        .onAppear { MenuBarController.shared.apply() }
        .onReceive(NotificationCenter.default.publisher(
            for: NSApplication.didBecomeActiveNotification)) { _ in
            model.refreshVolumes()
        }
    }

    /// 경계 x 위에 배치되는 리사이즈 핸들 오버레이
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
