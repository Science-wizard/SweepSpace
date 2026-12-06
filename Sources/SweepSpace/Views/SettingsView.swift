import AppKit
import SwiftUI
import SweepSpaceCore

struct SettingsView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                ScreenHeader(
                    title: "Settings",
                    subtitle: "What SweepSpace looks at, and what it refuses to touch",
                    symbol: "slider.horizontal.3"
                )

                Card(title: "Scanning", symbol: "magnifyingglass") {
                    VStack(alignment: .leading, spacing: 14) {
                        Stepper(value: $model.minLargeFileSizeMB, in: 50...5_000, step: 50) {
                            HStack {
                                Text("List files larger than")
                                    .font(.system(size: 12))
                                    .foregroundStyle(Theme.textPrimary)
                                Spacer(minLength: 8)
                                Text("\(model.minLargeFileSizeMB) MB")
                                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                                    .foregroundStyle(Theme.textPrimary)
                                    .monospacedDigit()
                            }
                        }

                        Toggle("Look for duplicate files (SHA-256)", isOn: $model.findDuplicates)
                            .font(.system(size: 12))

                        Toggle("Include system caches and temporary folders", isOn: $model.includeSystemJunk)
                            .font(.system(size: 12))

                        Text("Changes apply the next time you scan.")
                            .font(.system(size: 10))
                            .foregroundStyle(Theme.textTertiary)
                    }
                }

                Card(title: "Where it looks", symbol: "folder") {
                    VStack(alignment: .leading, spacing: 8) {
                        location("house", "Your home folder", "large files, duplicates and folder sizes", Theme.accent)
                        location("shippingbox", "~/Library/Caches", "application caches", Theme.warning)
                        location("doc.text", "~/Library/Logs", "logs and crash reports", Theme.warning)
                        location("hammer", "~/Library/Developer", "Xcode build products and simulator caches", Color(hex: 0x60A5FA))
                        location("opticaldisc", "~/Downloads", "installers older than a week (.dmg, .pkg, .xip)", Color(hex: 0xE879F9))
                        location("internaldrive", "/Library/Caches and /Library/Logs", "system-wide caches", Theme.textSecondary)
                        location("clock", "/private/tmp and /private/var/tmp", "temporary files older than a day", Theme.textSecondary)

                        HStack(spacing: 8) {
                            Button("Show caches in Finder") {
                                let caches = FileManager.default.homeDirectoryForCurrentUser
                                    .appendingPathComponent("Library/Caches", isDirectory: true)
                                NSWorkspace.shared.activateFileViewerSelecting([caches])
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)

                            Button("Open the Trash") {
                                model.openTrash()
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                        .padding(.top, 4)
                    }
                }

                Card(title: "Never touched", symbol: "checkmark.shield") {
                    VStack(alignment: .leading, spacing: 7) {
                        location("lock.shield", "System folders", "/System, /usr, /private, /Applications", Theme.danger)
                        location("key", "Keychains, Mail, Messages, Safari data", "personal data stays put", Theme.danger)
                        location("icloud", "iCloud Drive and CloudStorage", "synced folders are read-only here", Theme.danger)
                        location("photo.on.rectangle", "Photos libraries", "your originals are never offered", Theme.danger)
                        location("terminal", ".ssh, .gnupg, .aws", "credentials are off limits", Theme.danger)
                        location("app", "Inside application bundles", "uninstall from Finder instead", Theme.danger)
                        location("folder.badge.questionmark", "Your home folder itself", "SweepSpace only clears what is inside", Theme.danger)
                    }
                }

                Card(title: "Privacy", symbol: "lock") {
                    Text("SweepSpace works entirely on this Mac. It reads file names and sizes, hashes duplicates locally, and never uploads a path, a name or any content. Nothing is deleted: approved files are moved to the Trash, and everything that is protected is refused before it is touched.")
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Card(title: "Command line", symbol: "terminal") {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("The same scan, without the window:")
                            .font(.system(size: 11))
                            .foregroundStyle(Theme.textSecondary)
                        Text("swift run SweepSpace --scan ~/Projects --json")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(Theme.textPrimary)
                            .padding(8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Theme.chipFill, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .textSelection(.enabled)
                        Text("SweepSpace 0.1 · Phase 1–6 · local-first")
                            .font(.system(size: 10))
                            .foregroundStyle(Theme.textTertiary)
                    }
                }
            }
            .padding(24)
            .frame(maxWidth: 1_060, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
    }

    private func location(_ symbol: String, _ title: String, _ detail: String, _ tint: Color) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 9) {
            Image(systemName: symbol)
                .font(.system(size: 10))
                .foregroundStyle(tint)
                .frame(width: 14)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Theme.textPrimary)
                Text(detail)
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.textTertiary)
            }
            Spacer(minLength: 0)
        }
    }
}
