import SwiftUI
import SweepSpaceCore

struct JunkView: View {
    @EnvironmentObject private var model: AppModel
    @State private var confirming = false

    var body: some View {
        VStack(spacing: 0) {
            if let report = model.report {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        ScreenHeader(
                            title: "Junk",
                            subtitle: "Caches, temporary files, logs and build leftovers",
                            symbol: "trash"
                        )

                        ScanBanner()
                        CleanupSummary()

                        if report.junkBuckets.isEmpty {
                            Placeholder(
                                symbol: "checkmark.seal",
                                title: "No junk found",
                                message: "SweepSpace looked in application caches, logs, temporary folders and build products and found nothing worth clearing."
                            )
                            .frame(height: 260)
                        } else {
                            grid(report)
                            largest(report)
                        }
                    }
                    .padding(24)
                    .frame(maxWidth: 1_060, alignment: .leading)
                    .frame(maxWidth: .infinity)
                }
                .scrollIndicators(.hidden)

                footer
            } else {
                Placeholder(
                    symbol: "trash",
                    title: "Scan first",
                    message: "Junk detection runs as part of a scan. Start one with Scan in the toolbar, then come back here."
                )
            }
        }
        .confirmationDialog(
            "Move \(SizeFormat.count(model.selectedJunkItemCount)) files to the Trash?",
            isPresented: $confirming,
            titleVisibility: .visible
        ) {
            Button("Move \(SizeFormat.string(model.selectedJunkBytes)) to the Trash") {
                model.cleanSelectedJunk()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("They go to the Trash with their paths intact, so you can put anything back until you empty it.")
        }
    }

    private func grid(_ report: ScanReport) -> some View {
        LazyVGrid(
            columns: [GridItem(.adaptive(minimum: 250), spacing: 14)],
            spacing: 14
        ) {
            ForEach(report.junkBuckets) { bucket in
                JunkCategoryCard(
                    bucket: bucket,
                    selected: model.selectedJunkCategories.contains(bucket.category)
                ) {
                    model.toggle(bucket.category)
                }
            }
        }
    }

    private func largest(_ report: ScanReport) -> some View {
        let items = report.junkBuckets
            .filter { model.selectedJunkCategories.contains($0.category) }
            .flatMap(\.items)
            .sorted { $0.size > $1.size }
            .prefix(12)

        return Card(title: "Largest junk files", symbol: "doc.text.magnifyingglass") {
            if items.isEmpty {
                Text("Nothing selected.")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.textSecondary)
            } else {
                VStack(spacing: 8) {
                    ForEach(Array(items)) { item in
                        HStack(spacing: 10) {
                            Text(item.formattedSize)
                                .font(.system(size: 11, weight: .semibold, design: .rounded))
                                .foregroundStyle(Theme.textPrimary)
                                .monospacedDigit()
                                .frame(width: 68, alignment: .leading)

                            VStack(alignment: .leading, spacing: 1) {
                                Text(item.name)
                                    .font(.system(size: 11))
                                    .foregroundStyle(Theme.textPrimary)
                                    .lineLimit(1)
                                Text(item.folder)
                                    .font(.system(size: 10))
                                    .foregroundStyle(Theme.textTertiary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }

                            Spacer(minLength: 6)

                            Button {
                                model.reveal(item.url)
                            } label: {
                                Image(systemName: "magnifyingglass")
                                    .font(.system(size: 10))
                            }
                            .buttonStyle(.borderless)
                            .help("Show in Finder")
                        }
                    }
                }
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 12) {
            Text("\(SizeFormat.count(model.selectedJunkItemCount)) files selected · \(SizeFormat.string(model.selectedJunkBytes))")
                .font(.system(size: 12))
                .foregroundStyle(Theme.textSecondary)
                .monospacedDigit()

            Spacer(minLength: 8)

            Button {
                confirming = true
            } label: {
                Text("Move to Trash")
                    .font(.system(size: 12, weight: .medium))
            }
            .buttonStyle(.borderedProminent)
            .tint(Theme.danger)
            .disabled(model.selectedJunkItemCount == 0 || model.isBusy)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 14)
        .background(Color.white.opacity(0.03))
        .overlay(alignment: .top) {
            Divider().opacity(0.3)
        }
    }
}

struct JunkCategoryCard: View {
    let bucket: JunkBucket
    let selected: Bool
    let action: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: bucket.category.symbol)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Color(hex: bucket.category.tintHex))
                    .frame(width: 30, height: 30)
                    .background(
                        Color(hex: bucket.category.tintHex).opacity(0.14),
                        in: RoundedRectangle(cornerRadius: 9, style: .continuous)
                    )
                Spacer(minLength: 6)
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 15))
                    .foregroundStyle(selected ? Theme.accent : Theme.textTertiary)
            }

            Text(bucket.category.title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.textSecondary)

            Text(SizeFormat.string(bucket.totalBytes))
                .font(.system(size: 21, weight: .semibold, design: .rounded))
                .foregroundStyle(Theme.textPrimary)
                .monospacedDigit()

            Text("\(SizeFormat.count(bucket.itemCount)) files")
                .font(.system(size: 10))
                .foregroundStyle(Theme.textTertiary)

            Text(bucket.category.explanation)
                .font(.system(size: 11))
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(15)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(selected ? Theme.accent.opacity(0.08) : Theme.cardFill)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(selected ? Theme.accent.opacity(0.45) : Theme.cardStroke)
        )
        .contentShape(Rectangle())
        .onTapGesture(perform: action)
    }
}
