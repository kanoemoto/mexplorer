import SwiftUI

/// ForkLift식 복사/이동 진행 표시 패널.
struct TransferProgressView: View {
    let transfer: TransferProgress
    let onCancel: () -> Void
    /// 대기 중인 작업 하나 빼기
    let onRemoveQueued: (UUID) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            current
            if !transfer.queued.isEmpty {
                Divider()
                queuedList
            }
        }
        .padding(14)
        .frame(width: 420)
        .glassPanel(cornerRadius: 14)
        .shadow(radius: 10, y: 3)
    }

    /// 대기 중인 작업들. 한 줄씩, ×로 뺀다.
    private var queuedList: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(L("Waiting (%d)", transfer.queued.count))
                .font(.caption.bold())
                .foregroundStyle(.secondary)
            ForEach(transfer.queued) { job in
                HStack(spacing: 6) {
                    Image(systemName: job.isMove ? "arrow.right.doc.on.clipboard" : "doc.on.doc")
                        .foregroundStyle(.secondary)
                    Text(job.isMove ? L("Move %1$d items → %2$@", job.count, job.destinationName)
                                    : L("Copy %1$d items → %2$@", job.count, job.destinationName))
                        .font(.caption)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer()
                    Button { onRemoveQueued(job.id) } label: {
                        Image(systemName: "xmark.circle.fill")
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .help(L("Remove from Queue"))
                }
            }
        }
    }

    private var current: some View {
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

                Text(transfer.currentName.isEmpty ? "→ \(transfer.destinationName)"
                                                  : "\(transfer.currentName) → \(transfer.destinationName)")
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
    }

    private var byteText: String {
        let copied = ByteCountFormatter.string(fromByteCount: transfer.copiedBytes, countStyle: .file)
        let total = ByteCountFormatter.string(fromByteCount: transfer.totalBytes, countStyle: .file)
        return "\(copied) / \(total)"
    }
}
