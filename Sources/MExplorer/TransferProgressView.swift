import SwiftUI

/// ForkLift식 복사/이동 진행 표시 패널.
struct TransferProgressView: View {
    let transfer: TransferProgress
    let onCancel: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: transfer.isMove
                  ? "arrow.right.doc.on.clipboard" : "doc.on.doc")
                .font(.title2)
                .foregroundStyle(Color.accentColor)

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(transfer.isMove ? L("Moving…") : L("Copying…"))
                        .font(.callout.bold())
                    Spacer()
                    Text(L("%1$d of %2$d items", transfer.index, transfer.count))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }

                Text(transfer.currentName)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)

                ProgressView(value: transfer.fraction)
                    .progressViewStyle(.linear)

                HStack {
                    Text(byteText)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .monospacedDigit()
                    Spacer()
                }
            }

            Button(L("Cancel"), action: onCancel)
                .controlSize(.small)
        }
        .padding(14)
        .frame(width: 420)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
        .shadow(radius: 8, y: 2)
    }

    private var byteText: String {
        let copied = ByteCountFormatter.string(fromByteCount: transfer.copiedBytes, countStyle: .file)
        let total = ByteCountFormatter.string(fromByteCount: transfer.totalBytes, countStyle: .file)
        return "\(copied) / \(total)"
    }
}
