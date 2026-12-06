import SwiftUI
import SweepSpaceCore

// MARK: - Card

struct Card<Content: View>: View {
    var title: String?
    var symbol: String?
    var subtitle: String?
    @ViewBuilder var content: () -> Content

    init(
        title: String? = nil,
        symbol: String? = nil,
        subtitle: String? = nil,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.title = title
        self.symbol = symbol
        self.subtitle = subtitle
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let title {
                HStack(spacing: 8) {
                    if let symbol {
                        Image(systemName: symbol)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Theme.textSecondary)
                    }
                    Text(title.uppercased())
                        .font(.system(size: 11, weight: .semibold))
                        .tracking(1.1)
                        .foregroundStyle(Theme.textSecondary)
                    Spacer(minLength: 0)
                    if let subtitle {
                        Text(subtitle)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(Theme.textTertiary)
                    }
                }
            }
            content()
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
    }
}

// MARK: - Stat tile

struct StatTile: View {
    let title: String
    let value: String
    var caption: String?
    let symbol: String
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 7) {
                Image(systemName: symbol)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(tint)
                Text(title.uppercased())
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(1)
                    .foregroundStyle(Theme.textSecondary)
            }
            Text(value)
                .font(.system(size: 22, weight: .semibold, design: .rounded))
                .foregroundStyle(Theme.textPrimary)
                .monospacedDigit()
            if let caption {
                Text(caption)
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.textTertiary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .cardSurface(cornerRadius: 14)
    }
}

// MARK: - Bars

struct BarRow: View {
    let title: String
    let value: Int64
    let maximum: Int64
    var tint: Color = Theme.accent

    private var fraction: Double {
        maximum > 0 ? min(1, Double(value) / Double(maximum)) : 0
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text(title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Text(SizeFormat.string(value))
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(Theme.textSecondary)
                    .monospacedDigit()
            }
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.ringTrack)
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [tint, tint.opacity(0.55)],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: max(3, proxy.size.width * fraction))
                }
            }
            .frame(height: 6)
        }
    }
}

// MARK: - Storage ring

struct StorageRing: View {
    let usedFraction: Double
    let recoverableFraction: Double
    let usedBytes: Int64
    let freeBytes: Int64

    var body: some View {
        ZStack {
            Circle()
                .stroke(Theme.ringTrack, lineWidth: 20)

            Circle()
                .trim(from: 0, to: min(1, max(0, usedFraction)))
                .stroke(
                    AngularGradient(
                        colors: [Theme.accent, Theme.accentAlt, Theme.accent],
                        center: .center
                    ),
                    style: StrokeStyle(lineWidth: 20, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))

            Circle()
                .trim(
                    from: min(1, max(0, usedFraction)),
                    to: min(1, max(0, usedFraction + recoverableFraction))
                )
                .stroke(
                    Theme.warning,
                    style: StrokeStyle(lineWidth: 20, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .shadow(color: Theme.warning.opacity(0.4), radius: 6)

            VStack(spacing: 4) {
                Text(SizeFormat.string(freeBytes))
                    .font(.system(size: 26, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.textPrimary)
                    .monospacedDigit()
                Text("free")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Theme.textSecondary)
                Text("\(SizeFormat.string(usedBytes)) in use")
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.textTertiary)
                    .padding(.top, 2)
            }
        }
        .frame(width: 190, height: 190)
        .animation(.easeInOut(duration: 0.6), value: usedFraction)
        .animation(.easeInOut(duration: 0.6), value: recoverableFraction)
    }
}

// MARK: - Placeholder

struct Placeholder: View {
    let symbol: String
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 40, weight: .light))
                .foregroundStyle(Theme.textTertiary)
            Text(title)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
            Text(message)
                .font(.system(size: 12))
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 380)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(40)
    }
}

// MARK: - Scan control

struct ScanControl: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        switch model.phase {
        case .scanning:
            HStack(spacing: 10) {
                ProgressView().controlSize(.small)
                Text(model.progress?.phaseTitle ?? "Scanning")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.textSecondary)
                Button("Cancel") { model.cancelScan() }
                    .buttonStyle(.borderless)
                    .font(.system(size: 12))
            }
        case .cleaning:
            HStack(spacing: 10) {
                ProgressView().controlSize(.small)
                Text("Moving to the Trash…")
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.textSecondary)
            }
        case .idle, .ready:
            Button {
                model.startScan()
            } label: {
                Label(model.report == nil ? "Scan" : "Scan Again", systemImage: "arrow.clockwise")
                    .font(.system(size: 12, weight: .medium))
            }
            .buttonStyle(.borderedProminent)
            .tint(Theme.accent)
            .help("Scan your Mac (⌘R)")
        }
    }
}

// MARK: - Scanning banner

struct ScanBanner: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        if let progress = model.progress {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    ProgressView()
                        .controlSize(.small)
                    Text(progress.phaseTitle)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                    Spacer(minLength: 8)
                    Text("\(SizeFormat.count(progress.filesScanned)) files")
                        .font(.system(size: 11, design: .rounded))
                        .foregroundStyle(Theme.textSecondary)
                        .monospacedDigit()
                    Text(SizeFormat.string(progress.bytesScanned))
                        .font(.system(size: 11, design: .rounded))
                        .foregroundStyle(Theme.textTertiary)
                        .monospacedDigit()
                }

                if let fraction = progress.fraction {
                    ProgressView(value: min(1, max(0, fraction)))
                        .progressViewStyle(.linear)
                        .tint(Theme.accentAlt)
                }

                if !progress.currentPath.isEmpty {
                    Text(progress.currentPath)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(Theme.textTertiary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            .padding(14)
            .cardSurface(cornerRadius: 14)
        }
    }
}

// MARK: - Cleanup summary

struct CleanupSummary: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        if let cleanup = model.lastCleanup {
            HStack(spacing: 10) {
                Image(systemName: cleanup.trashedCount > 0 ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                    .foregroundStyle(cleanup.trashedCount > 0 ? Theme.positive : Theme.warning)
                VStack(alignment: .leading, spacing: 2) {
                    Text(cleanup.summary)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Theme.textPrimary)
                    if let failure = cleanup.failures.first {
                        Text(failure.reason + " — " + failure.path)
                            .font(.system(size: 10))
                            .foregroundStyle(Theme.textTertiary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }
                Spacer(minLength: 8)
                Button("Dismiss") { model.dismissCleanupSummary() }
                    .buttonStyle(.borderless)
                    .font(.system(size: 11))
            }
            .padding(14)
            .cardSurface(cornerRadius: 14)
        }
    }
}

// MARK: - Section header

struct ScreenHeader: View {
    let title: String
    let subtitle: String
    var symbol: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(Theme.accent)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                Text(subtitle)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.textSecondary)
            }
            Spacer(minLength: 0)
        }
    }
}
