import SwiftUI
import MExplorerCore

struct SidebarView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        List {
            Section("드라이브") {
                ForEach(model.volumes) { volume in
                    Button {
                        model.openInActivePane(volume.url)
                    } label: {
                        Label(volume.name,
                              systemImage: volume.isRemovable ? "externaldrive" : "internaldrive")
                    }
                }
            }

            Section("즐겨찾기") {
                ForEach(model.favorites, id: \.self) { url in
                    Button {
                        model.openInActivePane(url)
                    } label: {
                        Label(displayName(url), systemImage: "star")
                    }
                    .contextMenu {
                        Button("즐겨찾기에서 제거") { model.removeFavorite(url) }
                    }
                }
            }

            Section("최근") {
                ForEach(model.recents, id: \.self) { url in
                    Button {
                        model.openInActivePane(url)
                    } label: {
                        Label(displayName(url), systemImage: "clock")
                    }
                }
                if !model.recents.isEmpty {
                    Button("이력 지우기") { model.clearRecents() }
                        .foregroundStyle(.secondary)
                }
            }

            Section("태그") {
                ForEach(model.tags) { tag in
                    Button {
                        model.selectTag(tag)
                    } label: {
                        Label {
                            Text(tag.name)
                        } icon: {
                            Image(systemName: "circle.fill")
                                .foregroundStyle(tagColor(tag.colorName))
                        }
                    }
                }
            }
        }
        .buttonStyle(.plain)
        .listStyle(.sidebar)
        .navigationSplitViewColumnWidth(min: 170, ideal: 200)
        .onAppear { model.refreshVolumes() }
    }

    private func displayName(_ url: URL) -> String {
        url.path == FileManager.default.homeDirectoryForCurrentUser.path
            ? "홈" : url.lastPathComponent
    }

    private func tagColor(_ name: String) -> Color {
        switch name {
        case "red": .red
        case "orange": .orange
        case "yellow": .yellow
        case "green": .green
        case "blue": .blue
        case "purple": .purple
        default: .gray
        }
    }
}
