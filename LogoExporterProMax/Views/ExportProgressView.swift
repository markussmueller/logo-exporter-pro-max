import AppKit
import SwiftUI

struct ExportProgressView: View {
    @Binding var isExporting: Bool
    @Binding var exportProgress: Double
    @Binding var exportLog: [String]
    let totalFiles: Int

    @State private var didCopyLog = false
    @State private var isHoveringCopyLog = false
    
    var body: some View {
        ZStack {
            AppGlassBackground()

            VStack(spacing: 18) {
                VStack(spacing: 10) {
                    Text("Exporting Logo Package")
                        .font(.title2.weight(.bold))
                        .foregroundStyle(AppGlassPalette.ink)

                    Text("\(Int(exportProgress)) of \(totalFiles) files")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("wizard.exportProgressCount")
                }

                ProgressView(value: exportProgress, total: Double(totalFiles))
                    .tint(AppGlassPalette.primary)
                    .frame(width: 320)

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Export Log")
                            .font(.headline)
                            .foregroundStyle(AppGlassPalette.ink)
                        Spacer()
                        Button {
                            copyLogToPasteboard()
                        } label: {
                            Label(didCopyLog ? "Copied" : "Copy Log", systemImage: didCopyLog ? "checkmark" : "doc.on.doc")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(copyLogForegroundStyle)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 10)
                                .background(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .fill(copyLogBackgroundStyle)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                                .strokeBorder(copyLogBorderStyle, lineWidth: 1)
                                        )
                                )
                        }
                        .buttonStyle(.plain)
                        .disabled(exportLog.isEmpty)
                        .accessibilityIdentifier("wizard.copyLog")
                        .scaleEffect(isHoveringCopyLog ? 1.02 : 1)
                        .animation(.easeOut(duration: 0.16), value: isHoveringCopyLog)
                        .animation(.easeOut(duration: 0.16), value: didCopyLog)
                        .onHover { isHoveringCopyLog = $0 }
                        .help(didCopyLog ? "Export log copied" : "Copy export log")
                    }

                    ScrollView {
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(Array(exportLog.enumerated()), id: \.offset) { _, line in
                                Text(line)
                                    .font(.caption2)
                                    .foregroundStyle(AppGlassPalette.ink.opacity(0.72))
                                    .textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 8)
                                    .background(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .fill(Color.white.opacity(0.72))
                                    )
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(height: 150)
                }
                .padding(18)
                .glassCard(tint: AppGlassPalette.sky.opacity(0.12), cornerRadius: 24)

                Button("Close") {
                    isExporting = false
                }
                .buttonStyle(PrimaryGlassButtonStyle())
                .disabled(exportProgress < Double(totalFiles))
                .accessibilityIdentifier("wizard.closeExportButton")
            }
            .padding(28)
            .glassCard(tint: AppGlassPalette.sky.opacity(0.14), cornerRadius: 30)
            .padding(22)
        }
        .frame(width: 500, height: 420)
        .accessibilityIdentifier("wizard.exportProgressView")
    }

    private var copyLogBackgroundStyle: Color {
        if exportLog.isEmpty {
            return AppGlassPalette.surface.opacity(0.7)
        }

        if didCopyLog {
            return AppGlassPalette.mint.opacity(0.2)
        }

        if isHoveringCopyLog {
            return AppGlassPalette.sky.opacity(0.2)
        }

        return AppGlassPalette.surfaceStrong
    }

    private var copyLogBorderStyle: Color {
        if exportLog.isEmpty {
            return AppGlassPalette.border.opacity(0.35)
        }

        if didCopyLog {
            return AppGlassPalette.mint.opacity(0.45)
        }

        if isHoveringCopyLog {
            return AppGlassPalette.primary.opacity(0.35)
        }

        return AppGlassPalette.border.opacity(0.9)
    }

    private var copyLogForegroundStyle: Color {
        if exportLog.isEmpty {
            return .secondary
        }

        if didCopyLog {
            return AppGlassPalette.mint
        }

        if isHoveringCopyLog {
            return AppGlassPalette.primary
        }

        return AppGlassPalette.ink
    }

    private func copyLogToPasteboard() {
        let logText = exportLog.joined(separator: "\n")
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(logText, forType: .string)
        didCopyLog = true

        Task {
            try? await Task.sleep(for: .seconds(1.4))
            await MainActor.run {
                didCopyLog = false
            }
        }
    }
}
