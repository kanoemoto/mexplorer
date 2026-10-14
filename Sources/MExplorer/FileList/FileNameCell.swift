import AppKit
import MExplorerCore

/// 이름 열 셀: 아이콘 + 이름. 편집 가능 여부는 컨트롤러가 편집을 열 때만 켠다.
final class FileNameCell: NSTableCellView {
    static let reuseID = NSUserInterfaceItemIdentifier("FileNameCell")

    /// 비동기 썸네일이 도착했을 때 셀이 아직 같은 파일을 보여주는지 확인하는 용도(셀 재사용)
    private(set) var representedURL: URL?

    private let badge = NSImageView()

    init() {
        super.init(frame: .zero)
        identifier = Self.reuseID
        let icon = NSImageView()
        icon.translatesAutoresizingMaskIntoConstraints = false
        icon.imageScaling = .scaleProportionallyDown
        let label = NSTextField(labelWithString: "")
        label.translatesAutoresizingMaskIntoConstraints = false
        label.lineBreakMode = .byTruncatingMiddle
        label.cell?.truncatesLastVisibleLine = true
        label.isEditable = false
        label.isSelectable = false
        label.isBordered = false
        label.drawsBackground = false
        addSubview(icon)
        addSubview(label)
        badge.translatesAutoresizingMaskIntoConstraints = false
        // 썸네일 위에서도 보이도록 검정 화살표 + 흰 원 팔레트(예전 SwiftUI 배지와 같다).
        let badgeConfig = NSImage.SymbolConfiguration(pointSize: 8, weight: .bold)
            .applying(.init(paletteColors: [.black, .white]))
        badge.image = NSImage(systemSymbolName: "arrow.up.forward.circle.fill", accessibilityDescription: nil)?
            .withSymbolConfiguration(badgeConfig)
        badge.isHidden = true
        addSubview(badge)
        imageView = icon
        textField = label
        NSLayoutConstraint.activate([
            icon.leadingAnchor.constraint(equalTo: leadingAnchor,
                                          constant: FileRowView.contentLeadingInset),
            icon.centerYAnchor.constraint(equalTo: centerYAnchor),
            icon.widthAnchor.constraint(equalToConstant: 16),
            icon.heightAnchor.constraint(equalToConstant: 16),
            label.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 6),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -2),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
            badge.leadingAnchor.constraint(equalTo: icon.leadingAnchor, constant: -2),
            badge.bottomAnchor.constraint(equalTo: icon.bottomAnchor, constant: 2),
            badge.widthAnchor.constraint(equalToConstant: 10),
            badge.heightAnchor.constraint(equalToConstant: 10),
        ])
    }

    required init?(coder: NSCoder) { fatalError("코드로만 만든다") }

    func configure(item: FileItem, settings: SettingsStore) {
        setEditing(false, delegate: nil)   // 재사용된 셀이 편집 가능 상태로 남지 않게
        representedURL = item.url
        textField?.stringValue = item.name
        imageView?.image = PaneView.icon(for: item.url)
        textField?.textColor = item.isHidden ? .secondaryLabelColor : .labelColor
        textField?.font = settings.showFoldersInBold && item.isDirectory
            ? .boldSystemFont(ofSize: NSFont.systemFontSize)
            : .systemFont(ofSize: NSFont.systemFontSize)
        badge.isHidden = !(settings.showAliasBadges && (item.isAlias || item.isSymlink))
        loadThumbnail(for: item, enabled: settings.useThumbnails)
    }

    /// 셀은 재사용되므로, 결과가 도착했을 때 아직 같은 파일을 보여줄 때만 적용한다.
    private func loadThumbnail(for item: FileItem, enabled: Bool) {
        guard enabled, !item.isDirectory else { return }
        let url = item.url
        if let cached = ThumbnailCache.shared.cached(url) {
            imageView?.image = cached
            return
        }
        Task { [weak self] in
            guard let image = await ThumbnailCache.shared.thumbnail(for: url, points: 16) else { return }
            await MainActor.run {
                guard let self, self.representedURL == url else { return }
                self.imageView?.image = image
            }
        }
    }

    /// 편집 중 클릭이 글자 끝보다 오른쪽이면 필드가 아니라 행을 누른 것으로 친다.
    /// 입력 칸은 이름 열 끝까지 걸쳐 있어 이름 뒤 빈 곳을 눌러도 커서만 옮겨지고 편집이 끝나지
    /// 않았다(실측). Finder처럼 글자 바깥 클릭은 편집을 끝낸다 — 셀이 받으면 다음 응답자인 목록의
    /// `mouseDown`으로 가고, 거기서 포커스를 되찾아 이름을 확정한다(`FileOutlineView`).
    override func hitTest(_ point: NSPoint) -> NSView? {
        let hit = super.hitTest(point)
        guard let field = textField, field.isEditable, let hit,
              hit === field || hit.isDescendant(of: field) else { return hit }
        let text = field.currentEditor()?.string ?? field.stringValue
        let font = field.font ?? .systemFont(ofSize: NSFont.systemFontSize)
        let textEnd = field.frame.minX + (text as NSString).size(withAttributes: [.font: font]).width
        let local = convert(point, from: superview)
        // 커서가 끝에 놓이기 쉽도록 글자 끝 뒤로 조금은 필드로 둔다.
        return local.x > textEnd + 8 ? self : hit
    }

    /// 편집 가능 여부. 평소엔 꺼 둔다 — 켜 두면 선택된 행의 글자를 누르기만 해도 편집이
    /// 시작돼 더블클릭·드래그와 부딪힌다. 컨트롤러가 편집을 열 때만 켠다.
    func setEditing(_ editing: Bool, delegate: NSTextFieldDelegate?) {
        textField?.isEditable = editing
        textField?.isSelectable = editing
        textField?.delegate = editing ? delegate : nil
    }
}
