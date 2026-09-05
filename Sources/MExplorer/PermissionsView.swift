import SwiftUI
import AppKit
import MExplorerCore

/// 최초 실행 시(또는 메뉴에서) 표시되는 접근 권한 설정 시트.
struct PermissionsView: View {
    @Environment(\.dismiss) private var dismiss

    @State private var folderResults: [PermissionService.FolderResult] = []
    @State private var requesting = false
    @State private var fullDiskGranted = PermissionService.hasFullDiskAccess()

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label(L("Permissions Setup"), systemImage: "lock.shield")
                .font(.title2.bold())
            Text(L("MExplorer needs permission to access your files, folders, and disks."))
                .foregroundStyle(.secondary)

            GroupBox {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(L("Folder Access")).bold()
                        Text(L("Access to Desktop, Documents, and Downloads. macOS will ask once per folder."))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        if !folderResults.isEmpty {
                            HStack(spacing: 12) {
                                ForEach(folderResults) { result in
                                    HStack(spacing: 3) {
                                        Image(systemName: result.granted
                                              ? "checkmark.circle.fill" : "xmark.circle.fill")
                                            .foregroundStyle(result.granted ? .green : .red)
                                        Text(result.name).font(.caption)
                                    }
                                }
                            }
                            .padding(.top, 4)
                        }
                    }
                    Spacer()
                    Button(requesting ? L("Requesting…") : L("Request Access")) {
                        requestFolders()
                    }
                    .disabled(requesting)
                }
                .padding(6)
            }

            GroupBox {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 5) {
                            Text(L("Full Disk Access")).bold()
                            Image(systemName: fullDiskGranted
                                  ? "checkmark.circle.fill" : "xmark.circle.fill")
                                .foregroundStyle(fullDiskGranted ? .green : .red)
                            Text(fullDiskGranted ? L("Granted") : L("Not granted"))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Text(L("Needed to browse the entire disk, including system and library folders."))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 6) {
                        Button(L("Open System Settings")) {
                            openFullDiskAccessSettings()
                        }
                        Button(L("Check Again")) {
                            fullDiskGranted = PermissionService.hasFullDiskAccess()
                        }
                    }
                }
                .padding(6)
            }

            HStack {
                Spacer()
                Button(L("Continue")) { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 540)
    }

    private func requestFolders() {
        requesting = true
        Task.detached(priority: .userInitiated) {
            let results = PermissionService.requestFolderAccess()
            await MainActor.run {
                folderResults = results
                requesting = false
            }
        }
    }

    private func openFullDiskAccessSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") {
            NSWorkspace.shared.open(url)
        }
    }
}
