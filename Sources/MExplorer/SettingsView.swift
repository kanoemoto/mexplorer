import SwiftUI

/// 앱 설정 (⌘,)
struct SettingsView: View {
    @AppStorage("showAliasBadges") private var showAliasBadges = true

    var body: some View {
        Form {
            Section(L("Display")) {
                Toggle(L("Show aliases as aliases"), isOn: $showAliasBadges)
                Text(L("Aliases and symbolic links are shown in italics with an arrow badge."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 420)
        .fixedSize(horizontal: false, vertical: true)
    }
}
