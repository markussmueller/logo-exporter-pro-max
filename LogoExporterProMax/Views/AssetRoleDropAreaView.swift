import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// A reusable drop target that accepts one or more SVG files and associates them with the given asset role.
struct AssetRoleDropAreaView: View {
    let assetRole: AssetRole

    /// Bound list of SVGs the parent view owns.
    @Binding var items: [SourceSVG]

    @State private var isTargeted: Bool = false
    @State private var importFeedback: String?

    private var currentSVG: SourceSVG? { items.first(where: { $0.assetRole == assetRole }) }
    private static let supportedDropTypes: [UTType] = {
        var types: [UTType] = [.fileURL, .svg]
        if let filenameType = UTType(filenameExtension: "svg"),
           !types.contains(filenameType) {
            types.append(filenameType)
        }
        return types
    }()

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 12) {
                thumbnail

                VStack(alignment: .leading, spacing: 1) {
                    Text(assetRole.displayName)
                        .fontWeight(.medium)
                    Text(currentSVG.map { $0.url.deletingPathExtension().lastPathComponent } ?? "Drop an SVG here")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }

                Spacer(minLength: 8)

                if currentSVG != nil {
                    Menu {
                        Button("Choose replacement SVG…", systemImage: "folder.badge.plus") {
                            selectSVGFile()
                        }

                        Divider()

                        Button("Remove \(assetRole.displayName)", systemImage: "trash", role: .destructive) {
                            removeCurrentSVG()
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .foregroundStyle(.secondary)
                            .frame(width: 24, height: 24)
                            .contentShape(Rectangle())
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .help("\(assetRole.displayName) actions")
                    .accessibilityLabel("\(assetRole.displayName) actions")
                    .accessibilityIdentifier("wizard.\(assetRole.rawValue).actions")
                } else {
                    Button("Choose…") {
                        selectSVGFile()
                    }
                    .buttonStyle(SecondaryGlassButtonStyle())
                    .accessibilityIdentifier("wizard.\(assetRole.rawValue).choose")
                }
            }
            .padding(8)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(isTargeted ? AppGlassPalette.fillStrong : Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(
                        isTargeted ? Color.accentColor : AppGlassPalette.hairline,
                        style: StrokeStyle(lineWidth: 1, dash: currentSVG == nil || isTargeted ? [4, 3] : [])
                    )
            )

            if let importFeedback {
                Text(importFeedback)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 8)
            }
        }
        .contentShape(Rectangle())
        .onDrop(of: Self.supportedDropTypes, isTargeted: $isTargeted) { providers in
            handleDrop(providers: providers)
        }
    }

    @ViewBuilder
    private var thumbnail: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(AppGlassPalette.fill)
            if let currentSVG {
                SVGThumbnailView(url: currentSVG.url)
                    .padding(6)
            } else {
                Image(systemName: iconName)
                    .foregroundStyle(.tertiary)
            }
        }
        .frame(width: 64, height: 44)
    }

    // MARK: - Helpers

    private func containsMatchingSVG(data: Data) -> Bool {
        Self.containsMatchingSVG(items, data: data, assetRole: assetRole)
    }

    static func containsMatchingSVG(_ items: [SourceSVG], fileURL: URL, assetRole: AssetRole) -> Bool {
        items.contains {
            $0.assetRole == assetRole &&
            $0.url.standardizedFileURL == fileURL.standardizedFileURL
        }
    }
    
    static func containsMatchingSVG(_ items: [SourceSVG], data: Data, assetRole: AssetRole) -> Bool {
        items.contains { item in
            guard item.assetRole == assetRole,
                  let existingData = try? Data(contentsOf: item.url) else {
                return false
            }
            
            return existingData == data
        }
    }

    static func resolveFileURL(from item: NSSecureCoding?) -> URL? {
        switch item {
        case let url as URL:
            return url
        case let url as NSURL:
            return url as URL
        case let data as Data:
            return URL(dataRepresentation: data, relativeTo: nil)
        case let string as NSString:
            return URL(string: string as String)
        case let string as String:
            return URL(string: string)
        default:
            return nil
        }
    }

    static func looksLikeSVGData(_ data: Data) -> Bool {
        let snippet = String(decoding: data.prefix(2048), as: UTF8.self).lowercased()
        return snippet.contains("<svg")
    }

    private var iconName: String {
        switch assetRole {
        case .icon:
            return "seal"
        case .horizontal:
            return "rectangle.split.3x1"
        case .vertical:
            return "rectangle.split.1x2"
        case .pattern1:
            return "square.grid.2x2"
        case .pattern2:
            return "square.grid.2x2.fill"
        case .pattern3:
            return "circle.grid.2x2"
        case .pattern4:
            return "diamond"
        }
    }

    @discardableResult
    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        guard let provider = providers.first(where: { provider in
            provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier)
                || provider.registeredTypeIdentifiers.contains(where: { identifier in
                    identifier == UTType.svg.identifier || identifier.localizedCaseInsensitiveContains("svg")
                })
        }) else {
            importFeedback = "Drop an SVG file here, or choose one from Finder."
            return false
        }

        importFeedback = nil

        if let svgTypeIdentifier = provider.registeredTypeIdentifiers.first(where: {
            $0 == UTType.svg.identifier || $0.localizedCaseInsensitiveContains("svg")
        }) {
            importSVGData(from: provider, typeIdentifier: svgTypeIdentifier)
            return true
        }

        if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            importFileURL(from: provider)
            return true
        }

        importFeedback = "Drop an SVG file here, or choose one from Finder."
        return false
    }

    private func importSVGData(from provider: NSItemProvider, typeIdentifier: String) {
        provider.loadFileRepresentation(forTypeIdentifier: typeIdentifier) { fileURL, _ in
            if let fileURL {
                Task { @MainActor in
                    importFile(at: fileURL, preferredName: provider.suggestedName ?? fileURL.lastPathComponent)
                }
                return
            }

            provider.loadDataRepresentation(forTypeIdentifier: typeIdentifier) { data, _ in
                Task { @MainActor in
                    guard let data else {
                        return
                    }

                    importData(data, preferredName: provider.suggestedName ?? defaultFilename)
                }
            }
        }
    }

    private func importFileURL(from provider: NSItemProvider) {
        provider.loadDataRepresentation(forTypeIdentifier: UTType.fileURL.identifier) { data, _ in
            if let data,
               let fileURL = Self.resolveFileURL(from: data as NSData) {
                Task { @MainActor in
                    importFile(at: fileURL, preferredName: fileURL.lastPathComponent)
                }
                return
            }

            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                Task { @MainActor in
                    guard let fileURL = Self.resolveFileURL(from: item) else {
                        importFeedback = "Couldn't read the dropped file. Try \"Choose SVG\" instead."
                        return
                    }

                    importFile(at: fileURL, preferredName: fileURL.lastPathComponent)
                }
            }
        }
    }

    @MainActor
    private func importFile(at fileURL: URL, preferredName: String) {
        let didAccessSecurityScope = fileURL.startAccessingSecurityScopedResource()
        defer {
            if didAccessSecurityScope {
                fileURL.stopAccessingSecurityScopedResource()
            }
        }

        guard let fileData = try? Data(contentsOf: fileURL) else {
            importFeedback = "Couldn't open the selected SVG."
            return
        }

        let looksLikeSVGFilename = fileURL.pathExtension.lowercased() == "svg"
            || preferredName.lowercased().hasSuffix(".svg")

        guard looksLikeSVGFilename || Self.looksLikeSVGData(fileData) else {
            importFeedback = "That file doesn't look like an SVG."
            return
        }

        guard !containsMatchingSVG(data: fileData) else {
            importFeedback = "That SVG is already assigned to \(assetRole.displayName.lowercased())."
            return
        }

        do {
            let cachedURL = try ImportedSVGStore.persistImportedData(
                fileData,
                preferredName: preferredName
            )
            let importedSVG = replaceCurrentSVG(with: cachedURL)
            importFeedback = feedbackMessage(for: importedSVG, preferredName: preferredName)
        } catch {
            importFeedback = "Couldn't import the selected SVG."
            return
        }
    }

    @MainActor
    private func importData(_ data: Data, preferredName: String) {
        guard Self.looksLikeSVGData(data) || preferredName.lowercased().hasSuffix(".svg") else {
            importFeedback = "That dropped item doesn't look like an SVG."
            return
        }

        guard !containsMatchingSVG(data: data) else {
            importFeedback = "That SVG is already assigned to \(assetRole.displayName.lowercased())."
            return
        }

        do {
            let cachedURL = try ImportedSVGStore.persistImportedData(
                data,
                preferredName: preferredName
            )
            let importedSVG = replaceCurrentSVG(with: cachedURL)
            importFeedback = feedbackMessage(for: importedSVG, preferredName: preferredName)
        } catch {
            importFeedback = "Couldn't import the selected SVG."
            return
        }
    }

    @MainActor
    private func replaceCurrentSVG(with url: URL) -> SourceSVG {
        removeCurrentSVG()
        let sourceSVG = SourceSVG(url: url, assetRole: assetRole)
        items.append(sourceSVG)
        return sourceSVG
    }

    @MainActor
    private func removeCurrentSVG() {
        let matchingURLs = items
            .filter { $0.assetRole == assetRole }
            .map(\.url)

        items.removeAll { $0.assetRole == assetRole }
        matchingURLs.forEach { ImportedSVGStore.removeCachedFileIfNeeded(at: $0) }
        importFeedback = nil
    }

    private var defaultFilename: String {
        "\(assetRole.rawValue).svg"
    }

    @MainActor
    private func selectSVGFile() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = Self.supportedDropTypes.filter { $0 != .fileURL }
        panel.title = "Choose \(assetRole.displayName) SVG"
        panel.message = "Select the SVG you want to use for the \(assetRole.displayName.lowercased()) role."

        guard panel.runModal() == .OK, let url = panel.url else {
            return
        }

        importFile(at: url, preferredName: url.lastPathComponent)
    }

    private func feedbackMessage(for sourceSVG: SourceSVG, preferredName: String) -> String {
        let baseMessage = "\(assetRole.displayName) loaded from \(preferredName)."
        guard sourceSVG.containsLiveText else {
            return baseMessage
        }

        return "\(baseMessage) Contains live text; outlined text is safer for Illustrator-ready PDFs."
    }
}

#Preview {
    AssetRoleDropAreaView(assetRole: .icon, items: .constant([]))
        .frame(width: 300)
}
