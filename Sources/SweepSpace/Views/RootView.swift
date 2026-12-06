import SwiftUI
import SweepSpaceCore

enum Destination: String, CaseIterable, Identifiable {
    case dashboard
    case junk
    case largeFiles
    case duplicates
    case settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .dashboard: return "Overview"
        case .junk: return "Junk"
        case .largeFiles: return "Large Files"
        case .duplicates: return "Duplicates"
        case .settings: return "Settings"
        }
    }

    var symbol: String {
        switch self {
        case .dashboard: return "square.grid.2x2"
        case .junk: return "trash"
        case .largeFiles: return "externaldrive"
        case .duplicates: return "doc.on.doc"
        case .settings: return "slider.horizontal.3"
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var model: AppModel
    @State private var selection: Destination? = .dashboard

    var body: some View {
        NavigationSplitView {
            Sidebar(selection: $selection)
                .navigationSplitViewColumnWidth(min: 200, ideal: 224, max: 270)
        } detail: {
            ZStack {
                Theme.background.ignoresSafeArea()
                content
            }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    ScanControl()
                }
                ToolbarItem(placement: .automatic) {
                    if let report = model.report {
                        Text("\(SizeFormat.string(report.recoverableBytes)) recoverable")
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                            .foregroundStyle(Theme.textSecondary)
                            .monospacedDigit()
                    }
                }
            }
        }
        .navigationSplitViewStyle(.balanced)
    }

    @ViewBuilder private var content: some View {
        switch selection ?? .dashboard {
        case .dashboard:
            DashboardView(selection: $selection)
        case .junk:
            JunkView()
        case .largeFiles:
            LargeFilesView()
        case .duplicates:
            DuplicatesView()
        case .settings:
            SettingsView()
        }
    }
}

struct Sidebar: View {
    @EnvironmentObject private var model: AppModel
    @Binding var selection: Destination?

    var body: some View {
        VStack(spacing: 0) {
            brand
            List(selection: $selection) {
                Section("Space") {
                    ForEach(Destination.allCases) { destination in
                        Label(destination.title, systemImage: destination.symbol)
                            .tag(destination)
                    }
                }
            }
            .listStyle(.sidebar)
            .scrollContentBackground(.hidden)
            footer
        }
        .background(
            LinearGradient(
                colors: [Color(hex: 0x0E0E1A), Color(hex: 0x0B0B14)],
                startPoint: .top,
                endPoint: .bottom
            )
        )
    }

    private var brand: some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Theme.accent, Theme.accentAlt],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 28, height: 28)
                Image(systemName: "wind")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text("SweepSpace")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                Text("reclaim your space")
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.textTertiary)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.top, 18)
        .padding(.bottom, 12)
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 6) {
            Divider().opacity(0.25)
            if let report = model.report {
                row("arrow.down.circle", "Free", SizeFormat.string(report.snapshot.freeBytes))
                row("internaldrive", "In use", SizeFormat.string(report.snapshot.usedBytes))
                row("doc", "Scanned", "\(SizeFormat.count(report.filesScanned)) files")
            } else {
                Text("Nothing scanned yet")
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.textTertiary)
            }
            Text("Stays on this Mac")
                .font(.system(size: 10))
                .foregroundStyle(Theme.textTertiary)
                .padding(.top, 2)
        }
        .padding(16)
    }

    private func row(_ symbol: String, _ title: String, _ value: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: 9))
                .foregroundStyle(Theme.textTertiary)
                .frame(width: 12)
            Text(title)
                .font(.system(size: 10))
                .foregroundStyle(Theme.textSecondary)
            Spacer(minLength: 4)
            Text(value)
                .font(.system(size: 10, weight: .medium, design: .rounded))
                .foregroundStyle(Theme.textPrimary)
                .monospacedDigit()
        }
    }
}
