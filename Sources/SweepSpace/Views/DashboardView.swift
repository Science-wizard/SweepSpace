import SwiftUI
import SweepSpaceCore

struct DashboardView: View {
    @EnvironmentObject private var model: AppModel
    @Binding var selection: Destination?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                ScreenHeader(
                    title: "Overview",
                    subtitle: "Understand your storage. Find the clutter. Reclaim your space.",
                    symbol: "sparkles"
                )

                if let error = model.errorMessage {
                    Text(error)
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.danger)
                }

                if let report = model.report {
                    ScanBanner()
                    CleanupSummary()
                    overview(for: report)
                    breakdown(for: report)
                    recommendations(for: report)
                } else {
                    welcome
                    ScanBanner()
                }
            }
            .padding(24)
            .frame(maxWidth: 1_060, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
    }

    // MARK: - Overview

    private func overview(for report: ScanReport) -> some View {
        HStack(alignment: .top, spacing: 16) {
            Card {
                VStack(spacing: 14) {
                    StorageRing(
                        usedFraction: report.snapshot.usedFraction,
                        recoverableFraction: recoverableFraction(for: report),
                        usedBytes: report.snapshot.usedBytes,
                        freeBytes: report.snapshot.freeBytes
                    )
                    HStack(spacing: 12) {
                        legendDot(Theme.accent, "In use")
                        legendDot(Theme.warning, "Reclaimable")
                        legendDot(Theme.ringTrack, "Free")
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .frame(width: 286)

            LazyVGrid(
                columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)],
                spacing: 12
            ) {
                StatTile(
                    title: "Junk",
                    value: SizeFormat.string(report.junkBytes),
                    caption: "\(SizeFormat.count(report.junkItemCount)) files in caches, logs and leftovers",
                    symbol: "trash",
                    tint: Theme.warning
                )
                StatTile(
                    title: "Duplicates",
                    value: SizeFormat.string(report.duplicateWastedBytes),
                    caption: "\(SizeFormat.count(report.duplicates.count)) groups of identical files",
                    symbol: "doc.on.doc",
                    tint: Theme.accent
                )
                StatTile(
                    title: "Large files",
                    value: SizeFormat.string(report.largeFileBytes),
                    caption: "\(SizeFormat.count(report.largeFiles.count)) files over \(model.minLargeFileSizeMB) MB",
                    symbol: "externaldrive",
                    tint: Color(hex: 0x60A5FA)
                )
                StatTile(
                    title: "Scanned",
                    value: SizeFormat.count(report.filesScanned),
                    caption: "files · \(SizeFormat.string(report.bytesScanned)) walked",
                    symbol: "magnifyingglass",
                    tint: Theme.accentAlt
                )
            }
        }
    }

    private func recoverableFraction(for report: ScanReport) -> Double {
        guard report.snapshot.totalBytes > 0 else { return 0 }
        let free = 1 - report.snapshot.usedFraction
        let reclaimable = Double(report.recoverableBytes) / Double(report.snapshot.totalBytes)
        return min(free, reclaimable)
    }

    private func legendDot(_ color: Color, _ title: String) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(title)
                .font(.system(size: 10))
                .foregroundStyle(Theme.textSecondary)
        }
    }

    // MARK: - Breakdown

    private func breakdown(for report: ScanReport) -> some View {
        HStack(alignment: .top, spacing: 16) {
            Card(title: "Biggest folders", symbol: "folder") {
                if report.directories.isEmpty {
                    Text("Nothing measured.")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.textSecondary)
                } else {
                    VStack(spacing: 10) {
                        let maximum = report.directories.first?.bytes ?? 0
                        ForEach(report.directories.prefix(7)) { directory in
                            BarRow(
                                title: directory.name,
                                value: directory.bytes,
                                maximum: maximum,
                                tint: Theme.accent
                            )
                        }
                    }
                }
            }

            Card(title: "What can be reclaimed", symbol: "arrow.down.circle") {
                if report.junkBuckets.isEmpty {
                    Text("No junk found — your caches look tidy.")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.textSecondary)
                } else {
                    VStack(spacing: 10) {
                        let maximum = report.junkBuckets.first?.totalBytes ?? 0
                        ForEach(report.junkBuckets) { bucket in
                            BarRow(
                                title: bucket.category.title,
                                value: bucket.totalBytes,
                                maximum: maximum,
                                tint: Color(hex: bucket.category.tintHex)
                            )
                        }
                    }
                }
            }
        }
    }

    // MARK: - Recommendations

    private func recommendations(for report: ScanReport) -> some View {
        Card(title: "Smart cleanup", symbol: "brain", subtitle: "why these are suggested") {
            if report.recommendations.isEmpty {
                Text("Nothing worth clearing right now.")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.textSecondary)
            } else {
                VStack(spacing: 12) {
                    ForEach(report.recommendations) { recommendation in
                        recommendationRow(recommendation)
                    }
                }
            }
        }
    }

    private func recommendationRow(_ recommendation: Recommendation) -> some View {
        HStack(spacing: 12) {
            Image(systemName: recommendation.symbol)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Color(hex: recommendation.tintHex))
                .frame(width: 30, height: 30)
                .background(
                    Color(hex: recommendation.tintHex).opacity(0.13),
                    in: RoundedRectangle(cornerRadius: 9, style: .continuous)
                )

            VStack(alignment: .leading, spacing: 2) {
                Text(recommendation.title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.textPrimary)
                Text(recommendation.detail)
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 8)

            Text(SizeFormat.string(recommendation.bytes))
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(Theme.textPrimary)
                .monospacedDigit()

            if let target = destination(for: recommendation.kind) {
                Button("Review") {
                    selection = target
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }
    }

    private func destination(for kind: Recommendation.Kind) -> Destination? {
        switch kind {
        case .junk: return .junk
        case .duplicates: return .duplicates
        case .staleFiles: return .largeFiles
        case .trash: return nil
        }
    }

    // MARK: - Welcome

    private var welcome: some View {
        Card {
            VStack(alignment: .leading, spacing: 16) {
                Text("Scan your Mac")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                Text("SweepSpace reads your disks locally, finds caches, temporary files, large files and duplicate copies, and shows you what is worth clearing.")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 10) {
                    Button {
                        model.startScan()
                    } label: {
                        Label("Start scanning", systemImage: "arrow.clockwise")
                            .font(.system(size: 12, weight: .medium))
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Theme.accent)
                    .disabled(model.isBusy)

                    Button("Choose what to scan") {
                        selection = .settings
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.regular)
                }

                HStack(spacing: 18) {
                    bullet("lock.fill", "Everything stays on this Mac")
                    bullet("trash", "Files go to the Trash, never deleted")
                    bullet("checkmark.shield", "System folders are protected")
                }
                .padding(.top, 4)
            }
        }
    }

    private func bullet(_ symbol: String, _ text: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: 10))
                .foregroundStyle(Theme.accentAlt)
            Text(text)
                .font(.system(size: 11))
                .foregroundStyle(Theme.textSecondary)
        }
    }
}
