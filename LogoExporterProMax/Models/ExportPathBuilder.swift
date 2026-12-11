import Foundation

struct ExportPathBuilder {
    static func webPath(for job: WebExportJob) -> (folder: URL, filename: String) {
        let folder = job.kind.folderComponents.reduce(job.exportRoot) { partialResult, component in
            partialResult.appendingPathComponent(component)
        }

        return (folder, job.kind.filename)
    }

    static func pngPath(
        for svg: SourceSVG,
        variant: Variant,
        root: URL,
        clientName: String,
        resolution: ExportResolution,
        clearSpaceRatio: Double,
        language: ExportLanguage = .german,
        singleLogoPackage: Bool = false,
        wordmarkNamingStyle: WordmarkNamingStyle = .specific
    ) -> (folder: URL, filename: String) {
        buildPath(
            for: svg,
            variant: variant,
            root: root,
            clientName: clientName,
            formatFolder: "02 PNG",
            colorSpaceFolder: "01 Digital (RGB)",
            backgroundAware: true,
            clearSpaceRatio: clearSpaceRatio,
            filenameSuffix: "\(resolution.rawValue)_rgb.png",
            language: language,
            singleLogoPackage: singleLogoPackage,
            wordmarkNamingStyle: wordmarkNamingStyle
        )
    }
    
    static func jpgPath(
        for svg: SourceSVG,
        variant: Variant,
        root: URL,
        clientName: String,
        resolution: ExportResolution,
        clearSpaceRatio: Double,
        language: ExportLanguage = .german,
        singleLogoPackage: Bool = false,
        wordmarkNamingStyle: WordmarkNamingStyle = .specific
    ) -> (folder: URL, filename: String) {
        buildPath(
            for: svg,
            variant: variant,
            root: root,
            clientName: clientName,
            formatFolder: "01 JPG",
            colorSpaceFolder: "01 Digital (RGB)",
            backgroundAware: false,
            clearSpaceRatio: clearSpaceRatio,
            filenameSuffix: "\(resolution.rawValue)_rgb.jpg",
            language: language,
            singleLogoPackage: singleLogoPackage,
            wordmarkNamingStyle: wordmarkNamingStyle
        )
    }
    
    static func svgPath(
        for svg: SourceSVG,
        variant: Variant,
        root: URL,
        clientName: String,
        clearSpaceRatio: Double,
        language: ExportLanguage = .german,
        singleLogoPackage: Bool = false,
        wordmarkNamingStyle: WordmarkNamingStyle = .specific
    ) -> (folder: URL, filename: String) {
        buildPath(
            for: svg,
            variant: variant,
            root: root,
            clientName: clientName,
            formatFolder: "03 SVG",
            colorSpaceFolder: "01 Digital (RGB)",
            backgroundAware: true,
            clearSpaceRatio: clearSpaceRatio,
            filenameSuffix: "rgb.svg",
            language: language,
            singleLogoPackage: singleLogoPackage,
            wordmarkNamingStyle: wordmarkNamingStyle
        )
    }
    
    static func pdfPath(
        for svg: SourceSVG,
        variant: Variant,
        root: URL,
        clientName: String,
        clearSpaceRatio: Double,
        language: ExportLanguage = .german,
        singleLogoPackage: Bool = false,
        wordmarkNamingStyle: WordmarkNamingStyle = .specific
    ) -> (folder: URL, filename: String) {
        buildPath(
            for: svg,
            variant: variant,
            root: root,
            clientName: clientName,
            formatFolder: "01 PDF",
            colorSpaceFolder: language == .english ? "02 Print (CMYK)" : "02 Druck (CMYK)",
            backgroundAware: false,
            clearSpaceRatio: clearSpaceRatio,
            filenameSuffix: "cmyk.pdf",
            language: language,
            singleLogoPackage: singleLogoPackage,
            wordmarkNamingStyle: wordmarkNamingStyle
        )
    }
    
    static func cleanNameForFilename(_ name: String) -> String {
        name
            .lowercased()
            .replacingOccurrences(of: " ", with: "_")
            .replacingOccurrences(of: "-", with: "_")
            .components(separatedBy: CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "_")).inverted)
            .joined()
            .replacingOccurrences(of: "__+", with: "_", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: "_"))
    }
    
    private static func buildPath(
        for svg: SourceSVG,
        variant: Variant,
        root: URL,
        clientName: String,
        formatFolder: String,
        colorSpaceFolder: String,
        backgroundAware: Bool,
        clearSpaceRatio: Double,
        filenameSuffix: String,
        language: ExportLanguage,
        singleLogoPackage: Bool,
        wordmarkNamingStyle: WordmarkNamingStyle
    ) -> (folder: URL, filename: String) {
        let folderComponents = svg.assetRole.folderComponents(
            wordmarkNamingStyle: wordmarkNamingStyle,
            singleLogoPackage: singleLogoPackage
        )
            + [colorSpaceFolder, formatFolder, clearSpaceFolderName(for: clearSpaceRatio, language: language)]
            + backgroundFolderComponents(
                for: variant,
                backgroundAware: backgroundAware,
                language: language
            )
        let folder = folderComponents.reduce(root) { partialResult, component in
            partialResult.appendingPathComponent(component)
        }
        
        let filename = [
            cleanNameForFilename(clientName),
            svg.assetRole.filenameComponent(wordmarkNamingStyle: wordmarkNamingStyle),
            colorVariantFilenameComponent(for: variant, language: language),
            clearSpaceFilenameComponent(for: clearSpaceRatio),
            filenameSuffix
        ].joined(separator: "_")
        
        return (folder, filename)
    }
    
    private static func clearSpaceFolderName(
        for clearSpaceRatio: Double,
        language: ExportLanguage
    ) -> String {
        switch (language, clearSpaceRatio > 0) {
        case (.english, true):
            "01 With Minimum Clear Space"
        case (.english, false):
            "02 Without Clear Space"
        case (.german, true):
            "01 Mit Mindestfreiraum"
        case (.german, false):
            "02 Ohne Freiraum"
        }
    }
    
    private static func clearSpaceFilenameComponent(for clearSpaceRatio: Double) -> String {
        clearSpaceRatio > 0 ? "clearspace" : "no_clearspace"
    }
    
    private static func backgroundFolderComponents(
        for variant: Variant,
        backgroundAware: Bool,
        language: ExportLanguage
    ) -> [String] {
        guard backgroundAware else {
            return []
        }
        
        switch (language, variant.backgroundIsTransparent) {
        case (.english, true):
            return ["01 Transparent Background"]
        case (.english, false):
            return ["02 With Background"]
        case (.german, true):
            return ["01 Transparenter Hintergrund"]
        case (.german, false):
            return ["02 Mit Hintergrund"]
        }
    }
    
    private static func colorVariantFilenameComponent(
        for variant: Variant,
        language: ExportLanguage
    ) -> String {
        let connector = language == .english ? "on" : "auf"

        if variant.backgroundIsTransparent {
            let foregroundName = cleanNameForFilename(variant.foregroundColor.name ?? "color")
            return "\(foregroundName)_\(connector)_transparent"
        }
        
        if let backgroundColor = variant.backgroundColor,
           let foregroundName = variant.foregroundColor.name,
           let backgroundName = backgroundColor.name,
           !backgroundName.isEmpty {
            return "\(cleanNameForFilename(foregroundName))_\(connector)_\(cleanNameForFilename(backgroundName))"
        }
        
        return cleanNameForFilename(variant.foregroundColor.name ?? "color")
    }
}
