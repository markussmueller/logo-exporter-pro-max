import Foundation

struct ExportPlanner {
    struct Job: Sendable, Equatable {
        let svg: SourceSVG
        let variant: Variant
        let exportRoot: URL
        let format: ExportFormat
        let resolution: ExportResolution?
        let clearSpaceRatio: Double
    }
    
    enum Step: Sendable, Equatable {
        case export(Job)
        case exportWeb(WebExportJob)
        case skipped(String)
    }
    
    struct Plan: Sendable, Equatable {
        let steps: [Step]
        
        var jobs: [Job] {
            steps.compactMap {
                if case .export(let job) = $0 {
                    return job
                }
                
                return nil
            }
        }

        var webJobs: [WebExportJob] {
            steps.compactMap {
                if case .exportWeb(let job) = $0 {
                    return job
                }

                return nil
            }
        }
        
        var jobCount: Int {
            jobs.count + webJobs.count
        }
        
        var skippedMessages: [String] {
            steps.compactMap {
                if case .skipped(let message) = $0 {
                    return message
                }
                
                return nil
            }
        }
    }

    private enum WebPackPurpose {
        case favicon
        case applicationIcon
        case profile
        case openGraph
    }

    static func estimatedFileCount(
        sourceSVGs: [SourceSVG],
        colorVariants: [ColorVariant],
        exportOptions: ExportOptions,
        paddingRatio: Double
    ) -> Int {
        let placeholderRoot = FileManager.default.temporaryDirectory

        return buildPlan(
            sourceSVGs: sourceSVGs,
            colorVariants: colorVariants,
            exportOptions: exportOptions,
            paddingRatio: paddingRatio,
            exportRoot: placeholderRoot
        ).jobCount
    }
    
    static func estimatedFileCount(
        sourceSVGCount: Int,
        colorVariants: [ColorVariant],
        exportOptions: ExportOptions,
        paddingRatio: Double
    ) -> Int {
        let placeholderRoot = FileManager.default.temporaryDirectory
        
        let sourceSVGs = (0..<sourceSVGCount).map { index in
            SourceSVG(
                url: placeholderRoot.appendingPathComponent("estimated-\(index).svg"),
                assetRole: .icon
            )
        }
        
        return buildPlan(
            sourceSVGs: sourceSVGs,
            colorVariants: colorVariants,
            exportOptions: exportOptions,
            paddingRatio: paddingRatio,
            exportRoot: placeholderRoot
        ).jobCount
    }
    
    static func buildPlan(
        sourceSVGs: [SourceSVG],
        colorVariants: [ColorVariant],
        exportOptions: ExportOptions,
        paddingRatio: Double,
        exportRoot: URL
    ) -> Plan {
        let primarySourceSVGs = sourceSVGs.filter(\.assetRole.isPrimaryBrandAsset)
        let variants = buildVariants(for: primarySourceSVGs, colorVariants: colorVariants)
        let orderedFormats = ExportFormat.allCases.filter(exportOptions.selectedFormats.contains)
        let orderedResolutions = ExportResolution.allCases.filter(exportOptions.selectedResolutions.contains)
        var steps: [Step] = []
        
        for svg in primarySourceSVGs {
            for variant in variants where variant.svgID == svg.id {
                for clearSpaceRatio in clearSpaceRatios(for: paddingRatio) {
                    for format in orderedFormats {
                        if let skipMessage = skipMessage(
                            for: format,
                            variant: variant,
                            clearSpaceRatio: clearSpaceRatio
                        ) {
                            steps.append(.skipped(skipMessage))
                            continue
                        }
                        
                        switch format {
                        case .png, .jpg:
                            for resolution in orderedResolutions {
                                steps.append(
                                    .export(
                                        Job(
                                            svg: svg,
                                            variant: variant,
                                            exportRoot: exportRoot,
                                            format: format,
                                            resolution: resolution,
                                            clearSpaceRatio: clearSpaceRatio
                                        )
                                    )
                                )
                            }
                        case .pdf, .svg:
                            steps.append(
                                .export(
                                    Job(
                                        svg: svg,
                                        variant: variant,
                                        exportRoot: exportRoot,
                                        format: format,
                                        resolution: nil,
                                        clearSpaceRatio: clearSpaceRatio
                                    )
                                )
                            )
                        }
                    }
                }
            }
        }

        if exportOptions.includeWebAndSocialAssets {
            steps.append(
                contentsOf: buildWebAssetSteps(
                    sourceSVGs: sourceSVGs,
                    variants: variants,
                    colorVariants: colorVariants,
                    exportRoot: exportRoot
                )
            )
        }
        
        return Plan(steps: steps)
    }
    
    static func buildVariants(for sourceSVGs: [SourceSVG], colorVariants: [ColorVariant]) -> [Variant] {
        let allColorVariants = expandedColorVariants(from: colorVariants)
        
        return sourceSVGs.flatMap { svg in
            var plannedVariants: [Variant] = []
            
            for colorVariant in allColorVariants where shouldExportSolidVariant(colorVariant) {
                plannedVariants.append(
                    Variant(
                        svgID: svg.id,
                        foregroundColor: .init(
                            hex: colorVariant.foregroundColor,
                            name: colorVariant.foregroundColorName ?? colorVariant.name
                        ),
                        backgroundColor: .init(
                            hex: colorVariant.backgroundColor,
                            name: backgroundName(for: colorVariant)
                        ),
                        backgroundIsTransparent: false
                    )
                )
            }
            
            var seenForegroundColors: Set<String> = []
            for colorVariant in allColorVariants {
                let foregroundHex = normalizedHex(colorVariant.foregroundColor)
                guard seenForegroundColors.insert(foregroundHex).inserted else {
                    continue
                }
                
                plannedVariants.append(
                    Variant(
                        svgID: svg.id,
                        foregroundColor: .init(
                            hex: foregroundHex,
                            name: colorVariant.foregroundColorName ?? colorVariant.name
                        ),
                        backgroundColor: nil,
                        backgroundIsTransparent: true
                    )
                )
            }
            
            return plannedVariants
        }
    }
    
    static func expandedColorVariants(from colorVariants: [ColorVariant]) -> [ColorVariant] {
        var allColorVariants = colorVariants
        
        if !colorVariants.contains(where: { isBlack($0.foregroundColor) }) {
            allColorVariants.append(
                ColorVariant(
                    name: "Black auf White",
                    foregroundColor: "#000000",
                    backgroundColor: "#FFFFFF",
                    backgroundIsTransparent: false,
                    foregroundColorName: "Black"
                )
            )
        }
        
        if !colorVariants.contains(where: { isWhite($0.foregroundColor) }) {
            allColorVariants.append(
                ColorVariant(
                    name: "White auf Black",
                    foregroundColor: "#FFFFFF",
                    backgroundColor: "#000000",
                    backgroundIsTransparent: false,
                    foregroundColorName: "White"
                )
            )
        }
        
        return allColorVariants
    }
    
    static func shouldExportSolidVariant(_ colorVariant: ColorVariant) -> Bool {
        guard !colorVariant.backgroundIsTransparent else {
            return false
        }
        
        let fgColor = normalizedHex(colorVariant.foregroundColor)
        let bgColor = normalizedHex(colorVariant.backgroundColor)
        
        if isWhite(fgColor) && isWhite(bgColor) {
            return false
        }
        
        if isBlack(fgColor) && isBlack(bgColor) {
            return false
        }
        
        return true
    }
    
    static func backgroundName(for colorVariant: ColorVariant) -> String? {
        for separator in [" auf ", " on "] {
            let parts = colorVariant.name.components(separatedBy: separator)
            if parts.count > 1 {
                return parts.dropFirst().joined(separator: separator)
            }
        }

        return nil
    }
    
    static func normalizedHex(_ hex: String) -> String {
        hex.lowercased()
    }
    
    static func isBlack(_ hex: String) -> Bool {
        let normalized = normalizedHex(hex)
        return normalized == "#000000" || normalized == "#000"
    }
    
    static func isWhite(_ hex: String) -> Bool {
        let normalized = normalizedHex(hex)
        return normalized == "#ffffff" || normalized == "#fff"
    }
    
    static func clearSpaceRatios(for paddingRatio: Double) -> [Double] {
        paddingRatio == 0 ? [0] : [paddingRatio, 0]
    }
    
    static func skipMessage(for format: ExportFormat, variant: Variant, clearSpaceRatio: Double) -> String? {
        guard variant.backgroundIsTransparent,
              format == .jpg || format == .pdf else {
            return nil
        }
        
        let clearSpaceLabel = clearSpaceRatio > 0 ? "With Clear Space" : "No Clear Space"
        return "⏭️ Skipped \(format.rawValue) for transparent version: \(variant.foregroundColor.name ?? "color") (\(clearSpaceLabel)) - \(format.rawValue) format only supports solid backgrounds"
    }

    private static func buildWebAssetSteps(
        sourceSVGs: [SourceSVG],
        variants: [Variant],
        colorVariants: [ColorVariant],
        exportRoot: URL
    ) -> [Step] {
        var steps: [Step] = []
        let variantsBySVGID = Dictionary(grouping: variants, by: \.svgID)

        if let faviconSVG = preferredSourceSVG(for: .favicon, in: sourceSVGs) {
            let faviconVariants = variantsBySVGID[faviconSVG.id] ?? []
            let lightModeFaviconVariant = preferredSolidVariant(
                for: .lightMode,
                in: faviconVariants
            )
            let darkModeFaviconVariant = preferredSolidVariant(
                for: .darkMode,
                in: faviconVariants
            )

            if let adaptiveVariant = lightModeFaviconVariant ?? darkModeFaviconVariant {
                steps.append(
                    .exportWeb(
                        WebExportJob(
                            svg: faviconSVG,
                            variant: adaptiveVariant,
                            exportRoot: exportRoot,
                            kind: .faviconAdaptiveSVG,
                            lightModeVariant: lightModeFaviconVariant,
                            darkModeVariant: darkModeFaviconVariant
                        )
                    )
                )
            } else {
                steps.append(.skipped("⏭️ Skipped adaptive favicon.svg - no solid color treatment was available."))
            }

            for appearance in WebExportAppearance.allCases {
                let variant: Variant?
                switch appearance {
                case .lightMode:
                    variant = lightModeFaviconVariant
                case .darkMode:
                    variant = darkModeFaviconVariant
                }

                guard let variant else {
                    steps.append(
                        .skipped(
                            "⏭️ Skipped favicon set for \(appearance.displayName) - no solid color treatment was available."
                        )
                    )
                    continue
                }

                steps.append(
                    .exportWeb(
                        WebExportJob(
                            svg: faviconSVG,
                            variant: variant,
                            exportRoot: exportRoot,
                            kind: .faviconSVG(appearance),
                            lightModeVariant: lightModeFaviconVariant,
                            darkModeVariant: darkModeFaviconVariant
                        )
                    )
                )
                steps.append(
                    .exportWeb(
                        WebExportJob(
                            svg: faviconSVG,
                            variant: variant,
                            exportRoot: exportRoot,
                            kind: .faviconPNG(appearance, size: 32),
                            lightModeVariant: lightModeFaviconVariant,
                            darkModeVariant: darkModeFaviconVariant
                        )
                    )
                )
                steps.append(
                    .exportWeb(
                        WebExportJob(
                            svg: faviconSVG,
                            variant: variant,
                            exportRoot: exportRoot,
                            kind: .faviconPNG(appearance, size: 16),
                            lightModeVariant: lightModeFaviconVariant,
                            darkModeVariant: darkModeFaviconVariant
                        )
                    )
                )
            }

            if let icoVariant = darkModeFaviconVariant ?? lightModeFaviconVariant {
                steps.append(
                    .exportWeb(
                        WebExportJob(
                            svg: faviconSVG,
                            variant: icoVariant,
                            exportRoot: exportRoot,
                            kind: .faviconICO,
                            lightModeVariant: lightModeFaviconVariant,
                            darkModeVariant: darkModeFaviconVariant
                        )
                    )
                )
            } else {
                steps.append(.skipped("⏭️ Skipped favicon.ico fallback - no solid color treatment was available."))
            }

            if let pinnedTabVariant = lightModeFaviconVariant ?? darkModeFaviconVariant {
                steps.append(
                    .exportWeb(
                        WebExportJob(
                            svg: faviconSVG,
                            variant: pinnedTabVariant,
                            exportRoot: exportRoot,
                            kind: .safariPinnedTabSVG,
                            lightModeVariant: lightModeFaviconVariant,
                            darkModeVariant: darkModeFaviconVariant
                        )
                    )
                )
            } else {
                steps.append(.skipped("⏭️ Skipped Safari pinned-tab icon - no solid color treatment was available."))
            }
        } else {
            steps.append(.skipped("⏭️ Skipped top-level favicon exports - upload a Logo or Icon SVG to generate them."))
        }

        if let applicationIconSVG = preferredSourceSVG(for: .applicationIcon, in: sourceSVGs) {
            let applicationVariants = variantsBySVGID[applicationIconSVG.id] ?? []
            let lightModeApplicationVariant = preferredSolidVariant(
                for: .lightMode,
                in: applicationVariants
            )
            let darkModeApplicationVariant = preferredSolidVariant(
                for: .darkMode,
                in: applicationVariants
            )

            if let applicationIconVariant = preferredAppIconVariant(in: applicationVariants) {
                for size in [180, 167, 152] {
                    steps.append(
                        .exportWeb(
                            WebExportJob(
                                svg: applicationIconSVG,
                                variant: applicationIconVariant,
                                exportRoot: exportRoot,
                                kind: .appleTouchIcon(size: size),
                                lightModeVariant: lightModeApplicationVariant,
                                darkModeVariant: darkModeApplicationVariant
                            )
                        )
                    )
                }
                steps.append(
                    .exportWeb(
                        WebExportJob(
                            svg: applicationIconSVG,
                            variant: applicationIconVariant,
                            exportRoot: exportRoot,
                            kind: .webclip(size: 256),
                            lightModeVariant: lightModeApplicationVariant,
                            darkModeVariant: darkModeApplicationVariant
                        )
                    )
                )
                steps.append(
                    .exportWeb(
                        WebExportJob(
                            svg: applicationIconSVG,
                            variant: applicationIconVariant,
                            exportRoot: exportRoot,
                            kind: .manifestIcon(size: 192, maskable: false),
                            lightModeVariant: lightModeApplicationVariant,
                            darkModeVariant: darkModeApplicationVariant
                        )
                    )
                )
                steps.append(
                    .exportWeb(
                        WebExportJob(
                            svg: applicationIconSVG,
                            variant: applicationIconVariant,
                            exportRoot: exportRoot,
                            kind: .manifestIcon(size: 512, maskable: false),
                            lightModeVariant: lightModeApplicationVariant,
                            darkModeVariant: darkModeApplicationVariant
                        )
                    )
                )
                steps.append(
                    .exportWeb(
                        WebExportJob(
                            svg: applicationIconSVG,
                            variant: applicationIconVariant,
                            exportRoot: exportRoot,
                            kind: .manifestIcon(size: 512, maskable: true),
                            lightModeVariant: lightModeApplicationVariant,
                            darkModeVariant: darkModeApplicationVariant
                        )
                    )
                )
                steps.append(
                    .exportWeb(
                        WebExportJob(
                            svg: applicationIconSVG,
                            variant: applicationIconVariant,
                            exportRoot: exportRoot,
                            kind: .manifestIcon(size: 1024, maskable: true),
                            lightModeVariant: lightModeApplicationVariant,
                            darkModeVariant: darkModeApplicationVariant
                        )
                    )
                )
                steps.append(
                    .exportWeb(
                        WebExportJob(
                            svg: applicationIconSVG,
                            variant: applicationIconVariant,
                            exportRoot: exportRoot,
                            kind: .websiteManifest,
                            lightModeVariant: lightModeApplicationVariant,
                            darkModeVariant: darkModeApplicationVariant
                        )
                    )
                )
                steps.append(
                    .exportWeb(
                        WebExportJob(
                            svg: applicationIconSVG,
                            variant: applicationIconVariant,
                            exportRoot: exportRoot,
                            kind: .websiteHeadSnippet,
                            lightModeVariant: lightModeApplicationVariant,
                            darkModeVariant: darkModeApplicationVariant
                        )
                    )
                )
            } else {
                steps.append(.skipped("⏭️ Skipped app icons and website snippet - no solid square-friendly variant was available."))
            }
        } else {
            steps.append(.skipped("⏭️ Skipped app icons and website snippet - upload an Icon, Vertical, or Horizontal SVG to generate them."))
        }

        if let profileSVG = preferredSourceSVG(for: .profile, in: sourceSVGs) {
            let profileVariants = variantsBySVGID[profileSVG.id] ?? []
            let lightModeProfileVariant = preferredSolidVariant(
                for: .lightMode,
                in: profileVariants
            )
            let darkModeProfileVariant = preferredSolidVariant(
                for: .darkMode,
                in: profileVariants
            )

            for appearance in WebExportAppearance.allCases {
                let variant: Variant?
                switch appearance {
                case .lightMode:
                    variant = lightModeProfileVariant
                case .darkMode:
                    variant = darkModeProfileVariant
                }

                guard let variant else {
                    steps.append(
                        .skipped(
                            "⏭️ Skipped social profile export for \(appearance.displayName) - no solid color treatment was available."
                        )
                    )
                    continue
                }

                steps.append(
                    .exportWeb(
                        WebExportJob(
                            svg: profileSVG,
                            variant: variant,
                            exportRoot: exportRoot,
                            kind: .socialProfile(appearance),
                            lightModeVariant: lightModeProfileVariant,
                            darkModeVariant: darkModeProfileVariant
                        )
                    )
                )
            }
        }

        if let openGraphSVG = preferredSourceSVG(for: .openGraph, in: sourceSVGs) {
            let openGraphVariants = variantsBySVGID[openGraphSVG.id] ?? []
            let lightModeOpenGraphVariant = preferredSolidVariant(
                for: .lightMode,
                in: openGraphVariants
            )
            let darkModeOpenGraphVariant = preferredSolidVariant(
                for: .darkMode,
                in: openGraphVariants
            )

            for appearance in WebExportAppearance.allCases {
                let variant: Variant?
                switch appearance {
                case .lightMode:
                    variant = lightModeOpenGraphVariant
                case .darkMode:
                    variant = darkModeOpenGraphVariant
                }

                guard let variant else {
                    steps.append(
                        .skipped(
                            "⏭️ Skipped OG image export for \(appearance.displayName) - no solid color treatment was available."
                        )
                    )
                    continue
                }

                steps.append(
                    .exportWeb(
                        WebExportJob(
                            svg: openGraphSVG,
                            variant: variant,
                            exportRoot: exportRoot,
                            kind: .openGraph(appearance),
                            lightModeVariant: lightModeOpenGraphVariant,
                            darkModeVariant: darkModeOpenGraphVariant
                        )
                    )
                )
            }
        }

        let patternSVGs = sourceSVGs
            .filter(\.assetRole.isPatternAsset)
            .sorted { $0.assetRole.rawValue < $1.assetRole.rawValue }

        if !patternSVGs.isEmpty {
            guard let coverBackgroundVariant = preferredCoverBackgroundVariant(
                in: variants,
                colorVariants: colorVariants,
                fallbackSVGID: patternSVGs[0].id
            ) else {
                steps.append(
                    .skipped(
                        "⏭️ Skipped Facebook and LinkedIn cover exports - add at least one solid background color treatment to generate them."
                    )
                )
                return steps
            }

            let leadPattern = patternSVGs[0]
            for resolution in [WebCoverResolution.upload, .master4x] {
                steps.append(
                    .exportWeb(
                        WebExportJob(
                            svg: leadPattern,
                            variant: coverBackgroundVariant,
                            exportRoot: exportRoot,
                            kind: .facebookCover(resolution),
                            supportingSVGs: patternSVGs
                        )
                    )
                )
            }

            for resolution in [WebCoverResolution.upload, .master2x] {
                steps.append(
                    .exportWeb(
                        WebExportJob(
                            svg: leadPattern,
                            variant: coverBackgroundVariant,
                            exportRoot: exportRoot,
                            kind: .linkedInProfileCover(resolution),
                            supportingSVGs: patternSVGs
                        )
                    )
                )
                steps.append(
                    .exportWeb(
                        WebExportJob(
                            svg: leadPattern,
                            variant: coverBackgroundVariant,
                            exportRoot: exportRoot,
                            kind: .linkedInPageCover(resolution),
                            supportingSVGs: patternSVGs
                        )
                    )
                )
            }
        }

        return steps
    }

    private static func preferredSourceSVG(
        for purpose: WebPackPurpose,
        in sourceSVGs: [SourceSVG]
    ) -> SourceSVG? {
        switch purpose {
        case .favicon:
            return sourceSVGs.first { $0.assetRole == .icon }
                ?? sourceSVGs.first { $0.assetRole == .vertical }
                ?? sourceSVGs.first { $0.assetRole == .horizontal }
        case .applicationIcon:
            return sourceSVGs.first { $0.assetRole == .icon }
                ?? sourceSVGs.first { $0.assetRole == .vertical }
                ?? sourceSVGs.first { $0.assetRole == .horizontal }
        case .profile:
            return sourceSVGs.first { $0.assetRole == .icon }
                ?? sourceSVGs.first { $0.assetRole == .vertical }
                ?? sourceSVGs.first { $0.assetRole == .horizontal }
        case .openGraph:
            return sourceSVGs.first { $0.assetRole == .horizontal }
                ?? sourceSVGs.first { $0.assetRole == .vertical }
                ?? sourceSVGs.first { $0.assetRole == .icon }
        }
    }

    private static func preferredSolidVariant(
        for appearance: WebExportAppearance,
        in variants: [Variant]
    ) -> Variant? {
        let solidVariants = variants.filter { !$0.backgroundIsTransparent }

        switch appearance {
        case .lightMode:
            return solidVariants.first(where: usesLightBackground)
                ?? solidVariants.first
        case .darkMode:
            return solidVariants.first(where: usesDarkBackground)
                ?? solidVariants.first
        }
    }

    private static func preferredAppIconVariant(in variants: [Variant]) -> Variant? {
        let solidVariants = variants.filter { !$0.backgroundIsTransparent }

        return solidVariants.first(where: usesDarkBackground)
            ?? solidVariants.first(where: usesLightBackground)
            ?? solidVariants.first
    }

    private static func preferredCoverBackgroundVariant(
        in variants: [Variant],
        colorVariants: [ColorVariant],
        fallbackSVGID: UUID
    ) -> Variant? {
        let solidVariants = variants.filter { !$0.backgroundIsTransparent }

        if let preferredVariant = solidVariants.first(where: usesLightBackground) ?? solidVariants.first {
            return preferredVariant
        }

        let fallbackColorVariants = expandedColorVariants(from: colorVariants)
            .filter { !$0.backgroundIsTransparent && shouldExportSolidVariant($0) }

        guard let colorVariant = fallbackColorVariants.first(where: {
            isLightColor($0.backgroundColor)
        }) ?? fallbackColorVariants.first else {
            return nil
        }

        return Variant(
            svgID: fallbackSVGID,
            foregroundColor: .init(
                hex: normalizedHex(colorVariant.foregroundColor),
                name: colorVariant.foregroundColorName ?? colorVariant.name
            ),
            backgroundColor: .init(
                hex: normalizedHex(colorVariant.backgroundColor),
                name: backgroundName(for: colorVariant)
            ),
            backgroundIsTransparent: false
        )
    }

    private static func usesLightBackground(_ variant: Variant) -> Bool {
        guard let backgroundHex = variant.backgroundColor?.hex else {
            return false
        }

        return isLightColor(backgroundHex)
    }

    private static func usesDarkBackground(_ variant: Variant) -> Bool {
        guard let backgroundHex = variant.backgroundColor?.hex else {
            return false
        }

        return !isLightColor(backgroundHex)
    }

    private static func isLightColor(_ hex: String) -> Bool {
        relativeLuminance(for: hex) >= 0.6
    }

    private static func relativeLuminance(for hex: String) -> Double {
        guard let components = rgbComponents(for: hex) else {
            return 0
        }

        return (0.2126 * components.red) + (0.7152 * components.green) + (0.0722 * components.blue)
    }

    private static func rgbComponents(for hex: String) -> (red: Double, green: Double, blue: Double)? {
        let cleaned = hex
            .trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
            .lowercased()

        let expandedHex: String
        switch cleaned.count {
        case 3:
            expandedHex = cleaned.map { "\($0)\($0)" }.joined()
        case 6:
            expandedHex = cleaned
        default:
            return nil
        }

        guard let rawValue = Int(expandedHex, radix: 16) else {
            return nil
        }

        return (
            red: Double((rawValue >> 16) & 0xFF) / 255,
            green: Double((rawValue >> 8) & 0xFF) / 255,
            blue: Double(rawValue & 0xFF) / 255
        )
    }
}
