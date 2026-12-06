import SwiftUI
import SweepSpaceCore

struct DuplicatesView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        if let report = model.report {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    ScreenHeader(
                        title: "Duplicates",
                        subtitle: subtitle(for: report),
                        symbol: "doc.on.doc"
                    )

                    ScanBanner()
                    CleanupSummary()

                    if report.duplicates.isEmpty {
                        Placeholder(
                            symbol: "checkmark.circle",
                            title: "No duplicates found",
                            message: "SweepSpace compared file contents by SHA-256. Apart from the files it skipped as too small, nothing is stored twice."
                        )
                        .frame(height: 260)
                    } else {
                        ForEach(report.duplicates) { group in
                            DuplicateGroupCard(group: group)
                        }
                    }
                }
                .padding(24)
                .frame(maxWidth: 1_060, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
        } else {
            Placeholder(
                symbol: "doc.on.doc",
                title: "Scan first",
                message: "Duplicate detection hashes file contents during a scan, so start one and come back here."
            )
        }
    }

    private func subtitle(for report: ScanReport) -> String {
        guard !report.duplicates.isEmpty else {
            return "Identical files, compared by content"
        }
        return "\(SizeFormat.string(report.duplicateWastedBytes)) held in redundant copies"
    }
}

struct DuplicateGroupCard: View {
    @EnvironmentObject private var model: AppModel
    let group: DuplicateGroup

    @State private var pending: [FileItem] = []
    @State private var confirming = false

    var body: some View {
        Card(
            title: "\(SizeFormat.count(group.files.count)) identical copies",
            symbol: "doc.on.doc",
            subtitle: SizeFormat.string(group.sizePerFile) + " each"
        ) {
            VStack(spacing: 9) {
                HStack(spacing: 8) {
                    Text("\(SizeFormat.string(group.wastedBytes)) recoverable")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(Theme.warning)
                        .monospacedDigit()

                    Spacer(minLength: 8)

                    Button {
                        let keeper = group.suggestedKeeper
                        pending = group.files.filter { $0.id != keeper?.id }
                        confirming = true
                    } label: {
                        Text("Keep one, trash the rest")
                            .font(.system(size: 11))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(model.isBusy)
                }

                ForEach(group.files) { file in
                    HStack(spacing: 8) {
                        Image(systemName: file.id == group.suggestedKeeper?.id ? "star.fill" : "doc")
                            .font(.system(size: 10))
                            .foregroundStyle(file.id == group.suggestedKeeper?.id ? Theme.accent : Theme.textTertiary)
                            .frame(width: 14)

                        VStack(alignment: .leading, spacing: 1) {
                            Text(file.name)
                                .font(.system(size: 11))
                                .foregroundStyle(Theme.textPrimary)
                                .lineLimit(1)
                            Text(file.folder)
                                .font(.system(size: 10))
                                .foregroundStyle(Theme.textTertiary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }

                        if let modified = file.modified {
                            Text(modified, format: .dateTime.day().month().year())
                                .font(.system(size: 10))
                                .foregroundStyle(Theme.textTertiary)
                        }

                        Spacer(minLength: 6)

                        Text(file.formattedSize)
                            .font(.system(size: 10, weight: .medium, design: .rounded))
                            .foregroundStyle(Theme.textSecondary)
                            .monospacedDigit()

                        Button {
                            pending = [file]
                            confirming = true
                        } label: {
                            Image(systemName: "trash")
                                .font(.system(size: 10))
                        }
                        .buttonStyle(.borderless)
                        .disabled(model.isBusy)
                        .help("Move this copy to the Trash")
                    }
                }
            }
        }
        .confirmationDialog(
            "Move \(pending.count) copies to the Trash?",
            isPresented: $confirming,
            titleVisibility: .visible
        ) {
            Button("Move to the Trash") { model.trash(pending) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("SweepSpace keeps the most recently modified copy. The others go to the Trash, where you can still restore them.")
        }
    }
}
