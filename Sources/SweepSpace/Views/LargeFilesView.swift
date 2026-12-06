import SwiftUI
import SweepSpaceCore

enum LargeFileSort: String, CaseIterable, Identifiable {
    case largest
    case newest
    case name

    var id: String { rawValue }

    var title: String {
        switch self {
        case .largest: return "Size"
        case .newest: return "Newest"
        case .name: return "Name"
        }
    }
}

struct LargeFilesView: View {
    @EnvironmentObject private var model: AppModel
    @State private var sort: LargeFileSort = .largest
    @State private var confirming = false

    var body: some View {
        VStack(spacing: 0) {
            if let report = model.report {
                header

                ScanBanner()
                    .padding(.horizontal, 24)
                    .padding(.top, 12)

                CleanupSummary()
                    .padding(.horizontal, 24)
                    .padding(.top, 12)

                list(report)
                footer(report)
            } else {
                Placeholder(
                    symbol: "externaldrive",
                    title: "Nothing scanned yet",
                    message: "Start a scan and SweepSpace will list every file above your size threshold, largest first."
                )
            }
        }
        .confirmationDialog(
            "Move \(model.selectedItemPaths.count) files to the Trash?",
            isPresented: $confirming,
            titleVisibility: .visible
        ) {
            Button("Move to the Trash") { model.trash(selectedItems()) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("They go to the Trash, so you can restore anything you still need until you empty it.")
        }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            ScreenHeader(
                title: "Large Files",
                subtitle: "Files above \(model.minLargeFileSizeMB) MB — the ones that quietly fill a disk",
                symbol: "externaldrive"
            )

            Spacer(minLength: 8)

            Picker("Sort", selection: $sort) {
                ForEach(LargeFileSort.allCases) { option in
                    Text(option.title).tag(option)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 220)
        }
        .padding(.horizontal, 24)
        .padding(.top, 24)
    }

    private func sorted(_ items: [FileItem]) -> [FileItem] {
        let sorted: [FileItem]
        switch sort {
        case .largest: sorted = items.sorted { $0.size > $1.size }
        case .newest: sorted = items.sorted { ($0.modified ?? .distantPast) > ($1.modified ?? .distantPast) }
        case .name: sorted = items.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        }
        return Array(sorted.prefix(1_000))
    }

    private func list(_ report: ScanReport) -> some View {
        List(selection: $model.selectedItemPaths) {
            ForEach(sorted(report.largeFiles)) { item in
                HStack(spacing: 10) {
                    Image(systemName: "doc")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.textTertiary)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.name)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Theme.textPrimary)
                            .lineLimit(1)
                        Text(item.folder)
                            .font(.system(size: 10))
                            .foregroundStyle(Theme.textTertiary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }

                    Spacer(minLength: 8)

                    if let modified = item.modified {
                        Text(modified, format: .dateTime.day().month().year())
                            .font(.system(size: 10))
                            .foregroundStyle(Theme.textTertiary)
                    }

                    Text(item.formattedSize)
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(Theme.textPrimary)
                        .monospacedDigit()
                        .frame(width: 72, alignment: .trailing)
                }
                .padding(.vertical, 3)
                .tag(item.url.path)
                .contextMenu {
                    Button("Show in Finder") { model.reveal(item.url) }
                    Button("Move to Trash") { model.trash([item]) }
                }
            }

            if report.largeFiles.isEmpty {
                Text("No files above \(model.minLargeFileSizeMB) MB were found.")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.textSecondary)
                    .padding(.vertical, 8)
            }
        }
        .listStyle(.inset)
        .scrollContentBackground(.hidden)
    }

    private func selectedItems() -> [FileItem] {
        (model.report?.largeFiles ?? []).filter { model.selectedItemPaths.contains($0.url.path) }
    }

    private func footer(_ report: ScanReport) -> some View {
        let selected = selectedItems()
        let bytes = selected.reduce(Int64(0)) { $0 + $1.size }

        return HStack(spacing: 12) {
            Text("\(SizeFormat.count(report.largeFiles.count)) files · \(SizeFormat.string(report.largeFileBytes))")
                .font(.system(size: 12))
                .foregroundStyle(Theme.textSecondary)
                .monospacedDigit()

            Spacer(minLength: 8)

            if !selected.isEmpty {
                Text("\(SizeFormat.count(selected.count)) selected · \(SizeFormat.string(bytes))")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(Theme.textPrimary)
                    .monospacedDigit()
            }

            Button("Show in Finder") {
                model.reveal(selected.first?.url ?? FileManager.default.homeDirectoryForCurrentUser)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .disabled(selected.count != 1)

            Button {
                confirming = true
            } label: {
                Text("Move to Trash")
                    .font(.system(size: 12, weight: .medium))
            }
            .buttonStyle(.borderedProminent)
            .tint(Theme.danger)
            .disabled(selected.isEmpty || model.isBusy)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 14)
        .background(Color.white.opacity(0.03))
        .overlay(alignment: .top) {
            Divider().opacity(0.3)
        }
    }
}
