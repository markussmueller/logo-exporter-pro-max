import AppKit
import QuickLookThumbnailing
import SwiftUI
import SVGView

struct SVGThumbnailView: View {
    let url: URL

    @State private var thumbnailImage: NSImage?
    @State private var didAttemptLoad = false

    var body: some View {
        Group {
            if let thumbnailImage {
                Image(nsImage: thumbnailImage)
                    .resizable()
                    .scaledToFit()
            } else if didAttemptLoad {
                SVGView(contentsOf: url)
                    .scaledToFit()
            } else {
                ProgressView()
                    .controlSize(.small)
                    .tint(.secondary)
            }
        }
        .task(id: url) {
            await loadThumbnail()
        }
    }

    @MainActor
    private func loadThumbnail() async {
        thumbnailImage = await Self.generateThumbnail(for: url)
        didAttemptLoad = true
    }

    private static func generateThumbnail(for url: URL) async -> NSImage? {
        await withCheckedContinuation { continuation in
            let request = QLThumbnailGenerator.Request(
                fileAt: url,
                size: CGSize(width: 900, height: 420),
                scale: 2,
                representationTypes: .all
            )

            QLThumbnailGenerator.shared.generateBestRepresentation(for: request) { representation, _ in
                continuation.resume(returning: representation?.nsImage)
            }
        }
    }
}
