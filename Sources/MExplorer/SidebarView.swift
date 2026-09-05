import SwiftUI
import MExplorerCore

struct SidebarView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 2) {
                sectionHeader(L("Drives"))
                ForEach(model.volumes) { volume in
                    row(volume.name,
                        systemImage: volume.isRemovable ? "externaldrive" : "internaldrive",
                        detail: volume.availableText.map { L("%@ free", $0) }) {
                        model.openInActivePane(volume.url)
                    }
                }

                sectionHeader(L("Favorites"))
                ForEach(model.favorites, id: \.self) { url in
                    row(displayName(url), systemImage: "star") {
                        model.openInActivePane(url)
                    }
                    .contextMenu {
                        Button(L("Remove from Favorites")) { model.removeFavorite(url) }
                    }
                }

                sectionHeader(L("Recent"))
                ForEach(model.recents, id: \.self) { url in
                    row(displayName(url), systemImage: "clock") {
                        model.openInActivePane(url)
                    }
                }
                if !model.recents.isEmpty {
                    row(L("Clear History"), systemImage: "xmark.circle") {
                        model.clearRecents()
                    }
                    .foregroundStyle(.secondary)
                }

                sectionHeader(L("Tags"))
                ForEach(model.tags) { tag in
                    Button {
                        model.selectTag(tag)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "circle.fill")
                                .font(.system(size: 9))
                                .foregroundStyle(tagColor(tag.colorName))
                            Text(tag.name)
                                .lineLimit(1)
                            Spacer(minLength: 0)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(SidebarRowButtonStyle())
                }
            }
            .padding(8)
        }
        .frame(maxHeight: .infinity)
        .background(Color(nsColor: .windowBackgroundColor))
        .onAppear { model.refreshVolumes() }
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 6)
            .padding(.top, 12)
            .padding(.bottom, 2)
    }

    private func row(_ title: String, systemImage: String,
                     detail: String? = nil,
                     action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: systemImage)
                    .frame(width: 16)
                    .foregroundStyle(Color.accentColor)
                Text(title)
                    .lineLimit(1)
                Spacer(minLength: 0)
                if let detail {
                    Text(detail)
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(SidebarRowButtonStyle())
    }

    private func displayName(_ url: URL) -> String {
        if url.path == FileManager.default.homeDirectoryForCurrentUser.path {
            return L("Home")
        }
        if let volumeName = VolumeService.volumeName(forRoot: url) {
            return volumeName
        }
        return url.lastPathComponent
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

private struct SidebarRowButtonStyle: ButtonStyle {
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13))
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 5)
                    .fill(configuration.isPressed
                          ? Color.accentColor.opacity(0.25)
                          : hovering ? Color.primary.opacity(0.07) : .clear)
            )
            .onHover { hovering = $0 }
    }
}
