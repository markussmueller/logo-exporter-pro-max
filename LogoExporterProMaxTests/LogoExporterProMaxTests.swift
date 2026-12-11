import Foundation
import Testing
import SwiftUI
@testable import LogoExporterProMax

struct LogoExporterProMaxTests {

    @Test func hexColorValidationRequiresCompleteTriplets() {
        #expect(String.isValidHexColor("#000"))
        #expect(String.isValidHexColor("#A1B2C3"))
        #expect(!String.isValidHexColor("#1"))
        #expect(!String.isValidHexColor("#12AB"))
        #expect(!String.isValidHexColor("A1B2C3"))
    }

    @Test func exportOptionsPreserveGermanForLegacyDataAndRoundTripEnglish() throws {
        let legacyPayload = """
        {
          "selectedFormats": ["SVG"],
          "selectedResolutions": ["4000px"]
        }
        """
        let legacyOptions = try JSONDecoder().decode(
            ExportOptions.self,
            from: Data(legacyPayload.utf8)
        )
        #expect(legacyOptions.exportLanguage == .german)
        #expect(legacyOptions.selectedFormats == [.svg])
        #expect(legacyOptions.selectedResolutions == [.res4000])

        let englishOptions = ExportOptions(exportLanguage: .english)
        let decodedEnglishOptions = try JSONDecoder().decode(
            ExportOptions.self,
            from: JSONEncoder().encode(englishOptions)
        )
        #expect(decodedEnglishOptions.exportLanguage == .english)
    }
    
    @Test func transparentEnhancedSVGDoesNotInjectSentinelBackground() throws {
        let sourceURL = try temporarySVGURL(
            named: "transparent-source",
            contents: """
            <svg viewBox="0 0 10 10" xmlns="http://www.w3.org/2000/svg">
              <rect width="10" height="10" fill="#000000"/>
            </svg>
            """
        )
        defer { try? FileManager.default.removeItem(at: sourceURL) }
        
        let variant = Variant(
            svgID: UUID(),
            foregroundColor: .init(hex: "#000000", name: "Black"),
            backgroundColor: nil,
            backgroundIsTransparent: true
        )
        let outputURL = SVGColorProcessor(lockForegroundColors: false).createEnhancedSVG(
            from: sourceURL,
            variant: variant,
            logoSize: CGSize(width: 10, height: 10),
            padding: 2
        ).url
        defer { try? FileManager.default.removeItem(at: outputURL) }
        
        let output = try String(contentsOf: outputURL, encoding: .utf8).lowercased()
        #expect(!output.contains("#010101"))
    }
    
    @Test func complexTransparentCSSMapsSecondaryToPrimaryInsteadOfWhite() throws {
        let sourceURL = try temporarySVGURL(
            named: "complex-style",
            contents: """
            <svg viewBox="0 0 10 10" xmlns="http://www.w3.org/2000/svg">
              <style>
                .a { fill: #112233; }
                .b { fill: #445566; }
              </style>
              <rect class="a" width="5" height="10"/>
              <rect class="b" x="5" width="5" height="10"/>
            </svg>
            """
        )
        defer { try? FileManager.default.removeItem(at: sourceURL) }
        
        let variant = Variant(
            svgID: UUID(),
            foregroundColor: .init(hex: "#ABCDEF", name: "Brand"),
            backgroundColor: nil,
            backgroundIsTransparent: true
        )
        let outputURL = SVGColorProcessor(lockForegroundColors: false).createEnhancedSVG(
            from: sourceURL,
            variant: variant,
            logoSize: CGSize(width: 10, height: 10),
            padding: 0
        ).url
        defer { try? FileManager.default.removeItem(at: outputURL) }
        
        let output = try String(contentsOf: outputURL, encoding: .utf8).lowercased()
        let primaryOccurrences = output.components(separatedBy: "#abcdef").count - 1
        
        #expect(primaryOccurrences >= 2)
        #expect(!output.contains("#ffffff"))
    }

    @Test func cssStyleBlockWithoutExplicitColorsStillAppliesForegroundOverride() throws {
        let sourceURL = try temporarySVGURL(
            named: "style-without-colors",
            contents: """
            <svg viewBox="0 0 10 10" xmlns="http://www.w3.org/2000/svg">
              <style>
                .wordmark { font-family: HelveticaNeue, 'Helvetica Neue'; font-size: 8px; }
                .mark { stroke-width: 0px; }
              </style>
              <path class="mark" d="M0 0h4v4H0z"/>
              <text class="wordmark" x="5" y="8">FS</text>
            </svg>
            """
        )
        defer { try? FileManager.default.removeItem(at: sourceURL) }

        let variant = Variant(
            svgID: UUID(),
            foregroundColor: .init(hex: "#F2EFE6", name: "Cream"),
            backgroundColor: .init(hex: "#1B1B1F", name: "Ink"),
            backgroundIsTransparent: false
        )

        let outputURL = SVGColorProcessor(lockForegroundColors: false).createEnhancedSVG(
            from: sourceURL,
            variant: variant,
            logoSize: CGSize(width: 10, height: 10),
            padding: 0
        ).url
        defer { try? FileManager.default.removeItem(at: outputURL) }

        let output = try String(contentsOf: outputURL, encoding: .utf8)

        #expect(output.localizedCaseInsensitiveContains("fill=\"#F2EFE6\""))
        #expect(output.contains("font-family: HelveticaNeue"))
    }

    @Test func assetExporterSVGOutputAppliesForegroundToClassOnlySourceArtwork() throws {
        let sourceURL = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString)-horizontal.svg")
        try """
        <svg viewBox="0 0 20 10" xmlns="http://www.w3.org/2000/svg">
          <defs>
            <style>
              .wordmark { font-family: HelveticaNeue, 'Helvetica Neue'; font-size: 6px; }
              .mark { stroke-width: 0px; }
            </style>
          </defs>
          <path class="mark" d="M0 0h6v6H0z"/>
          <text class="wordmark" x="8" y="7">Sample Studio</text>
        </svg>
        """.write(to: sourceURL, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: sourceURL) }

        let svg = SourceSVG(url: sourceURL, assetRole: .horizontal)
        let variant = Variant(
            svgID: svg.id,
            foregroundColor: .init(hex: "#F2EFE6", name: "Cream"),
            backgroundColor: .init(hex: "#1B1B1F", name: "Ink"),
            backgroundIsTransparent: false
        )

        let output = try AssetExporter(
            clientName: "Sample Studio",
            lockForegroundColors: false
        ).svgOutputString(
            svg: svg,
            variant: variant,
            clearSpaceRatio: 0.1
        )

        #expect(output.localizedCaseInsensitiveContains("fill=\"#F2EFE6\""))
        #expect(output.localizedCaseInsensitiveContains("fill=\"#1B1B1F\""))
    }

    @Test func enhancedSVGRemovesSourceCanvasBackgroundAndRecolorsImplicitArtwork() throws {
        let sourceURL = try temporarySVGURL(
            named: "background-rect-implicit-black",
            contents: """
            <svg viewBox="0 0 20 10" xmlns="http://www.w3.org/2000/svg">
              <defs>
                <style>
                  .bg { fill: #fff; }
                </style>
              </defs>
              <rect class="bg" width="20" height="10"/>
              <path d="M2 2h16v6H2z"/>
            </svg>
            """
        )
        defer { try? FileManager.default.removeItem(at: sourceURL) }

        let variant = Variant(
            svgID: UUID(),
            foregroundColor: .init(hex: "#124759", name: "Deep Teal"),
            backgroundColor: .init(hex: "#EDFEFF", name: "Ice Blue"),
            backgroundIsTransparent: false
        )

        let outputURL = SVGColorProcessor(lockForegroundColors: false).createEnhancedSVG(
            from: sourceURL,
            variant: variant,
            logoSize: CGSize(width: 20, height: 10),
            padding: 0
        ).url
        defer { try? FileManager.default.removeItem(at: outputURL) }

        let output = try String(contentsOf: outputURL, encoding: .utf8)

        #expect(output.localizedCaseInsensitiveContains("fill=\"#EDFEFF\""))
        #expect(output.localizedCaseInsensitiveContains("fill=\"#124759\""))
        #expect(!output.contains("<rect class=\"bg\""))
    }

    @Test func assetExporterSVGOutputRemovesSourceCanvasBackgroundAndPreservesRequestedBackground() throws {
        let sourceURL = try temporarySVGURL(
            named: "asset-exporter-background-rect",
            contents: """
            <svg viewBox="0 0 20 10" xmlns="http://www.w3.org/2000/svg">
              <defs>
                <style>
                  .bg { fill: #fff; }
                </style>
              </defs>
              <rect class="bg" width="20" height="10"/>
              <path d="M2 2h16v6H2z"/>
            </svg>
            """
        )
        defer { try? FileManager.default.removeItem(at: sourceURL) }

        let svg = SourceSVG(url: sourceURL, assetRole: .horizontal)
        let variant = Variant(
            svgID: svg.id,
            foregroundColor: .init(hex: "#124759", name: "Deep Teal"),
            backgroundColor: .init(hex: "#EDFEFF", name: "Ice Blue"),
            backgroundIsTransparent: false
        )

        let output = try AssetExporter(
            clientName: "North Studio",
            lockForegroundColors: false
        ).svgOutputString(
            svg: svg,
            variant: variant,
            clearSpaceRatio: 0
        )

        #expect(output.localizedCaseInsensitiveContains("fill=\"#EDFEFF\""))
        #expect(output.localizedCaseInsensitiveContains("fill=\"#124759\""))
        #expect(!output.contains("<rect class=\"bg\""))
    }
    
    @Test func duplicateFileDropDetectionRequiresSameOrientationAndURL() throws {
        let sourceURL = try temporarySVGURL(
            named: "duplicate-url",
            contents: """
            <svg viewBox="0 0 10 10" xmlns="http://www.w3.org/2000/svg">
              <circle cx="5" cy="5" r="4" fill="#000000"/>
            </svg>
            """
        )
        defer { try? FileManager.default.removeItem(at: sourceURL) }
        
        let items = [SourceSVG(url: sourceURL, assetRole: .icon)]
        
        #expect(AssetRoleDropAreaView.containsMatchingSVG(items, fileURL: sourceURL, assetRole: .icon))
        #expect(!AssetRoleDropAreaView.containsMatchingSVG(items, fileURL: sourceURL, assetRole: .horizontal))
    }
    
    @Test func duplicateDataDropDetectionMatchesEquivalentSVGContents() throws {
        let svgData = Data("""
        <svg viewBox="0 0 10 10" xmlns="http://www.w3.org/2000/svg">
          <path d="M0 0h10v10H0z" fill="#123456"/>
        </svg>
        """.utf8)
        let sourceURL = try temporarySVGURL(named: "duplicate-data", data: svgData)
        defer { try? FileManager.default.removeItem(at: sourceURL) }
        
        let items = [SourceSVG(url: sourceURL, assetRole: .vertical)]
        let nonMatchingData = Data("""
        <svg viewBox="0 0 10 10" xmlns="http://www.w3.org/2000/svg">
          <path d="M0 0h10v10H0z" fill="#654321"/>
        </svg>
        """.utf8)
        
        #expect(AssetRoleDropAreaView.containsMatchingSVG(items, data: svgData, assetRole: .vertical))
        #expect(!AssetRoleDropAreaView.containsMatchingSVG(items, data: nonMatchingData, assetRole: .vertical))
    }

    @Test func dropHelperResolvesFileURLFromURLDataRepresentation() {
        let url = URL(fileURLWithPath: "/tmp/sample-studio.svg")
        let data = url.dataRepresentation as NSData

        let resolvedURL = AssetRoleDropAreaView.resolveFileURL(from: data)

        #expect(resolvedURL == url)
    }

    @Test func dropHelperAcceptsSVGMarkupWithoutSVGFilename() {
        let unnamedSVGData = Data("""
        <?xml version="1.0" encoding="UTF-8"?>
        <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 10 10">
          <rect width="10" height="10" fill="#000000"/>
        </svg>
        """.utf8)
        let nonSVGData = Data("not actually svg".utf8)

        #expect(AssetRoleDropAreaView.looksLikeSVGData(unnamedSVGData))
        #expect(!AssetRoleDropAreaView.looksLikeSVGData(nonSVGData))
    }
    
    @Test func exportPlannerAddsFallbackBlackAndWhiteAndDeduplicatesTransparentVariants() {
        let sourceSVG = SourceSVG(
            url: FileManager.default.temporaryDirectory.appendingPathComponent("planner-source.svg"),
            assetRole: .icon
        )
        let colorVariants = [
            ColorVariant(
                name: "Brand auf White",
                foregroundColor: "#123456",
                backgroundColor: "#FFFFFF",
                backgroundIsTransparent: false,
                foregroundColorName: "Brand"
            ),
            ColorVariant(
                name: "Brand Transparent",
                foregroundColor: "#123456",
                backgroundColor: "#FFFFFF",
                backgroundIsTransparent: true,
                foregroundColorName: "Brand"
            )
        ]
        
        let variants = ExportPlanner.buildVariants(for: [sourceSVG], colorVariants: colorVariants)
        let transparentVariants = variants.filter(\.backgroundIsTransparent)
        let solidVariants = variants.filter { !$0.backgroundIsTransparent }
        
        #expect(transparentVariants.count == 3)
        #expect(solidVariants.count == 3)
        #expect(transparentVariants.contains { $0.foregroundColor.hex == "#123456" })
        #expect(transparentVariants.contains { $0.foregroundColor.hex == "#000000" })
        #expect(transparentVariants.contains { $0.foregroundColor.hex == "#ffffff" })
    }

    @Test func exportPlannerReadsGermanAndEnglishBackgroundNames() {
        let germanVariant = ColorVariant(
            name: "Dark Teal auf Light Blue",
            foregroundColor: "#16708C",
            backgroundColor: "#CCEAF1",
            backgroundIsTransparent: false,
            foregroundColorName: "Dark Teal"
        )
        let englishVariant = ColorVariant(
            name: "Dark Teal on Light Blue",
            foregroundColor: "#16708C",
            backgroundColor: "#CCEAF1",
            backgroundIsTransparent: false,
            foregroundColorName: "Dark Teal"
        )

        #expect(ExportPlanner.backgroundName(for: germanVariant) == "Light Blue")
        #expect(ExportPlanner.backgroundName(for: englishVariant) == "Light Blue")
    }
    
    @Test func exportPlannerSkipsDuplicateClearSpaceCountsWhenPaddingIsZero() {
        let colorVariants = [
            ColorVariant(
                name: "Brand auf White",
                foregroundColor: "#123456",
                backgroundColor: "#FFFFFF",
                backgroundIsTransparent: false,
                foregroundColorName: "Brand"
            )
        ]
        var exportOptions = ExportOptions()
        exportOptions.selectedFormats = [.png, .pdf, .svg]
        exportOptions.selectedResolutions = [.res1000]
        exportOptions.includeWebAndSocialAssets = false
        
        let noPaddingCount = ExportPlanner.estimatedFileCount(
            sourceSVGCount: 1,
            colorVariants: colorVariants,
            exportOptions: exportOptions,
            paddingRatio: 0
        )
        let paddedCount = ExportPlanner.estimatedFileCount(
            sourceSVGCount: 1,
            colorVariants: colorVariants,
            exportOptions: exportOptions,
            paddingRatio: 0.25
        )
        
        #expect(noPaddingCount == 15)
        #expect(paddedCount == 30)
    }

    @Test func exportPlannerAddsTopLevelWebAndSocialJobsWhenEnabled() {
        let root = FileManager.default.temporaryDirectory
        let icon = SourceSVG(
            url: root.appendingPathComponent("web-pack-icon.svg"),
            assetRole: .icon
        )
        let horizontal = SourceSVG(
            url: root.appendingPathComponent("web-pack-horizontal.svg"),
            assetRole: .horizontal
        )
        let colorVariants = [
            ColorVariant(
                name: "Brand auf White",
                foregroundColor: "#123456",
                backgroundColor: "#FFFFFF",
                backgroundIsTransparent: false,
                foregroundColorName: "Brand"
            ),
            ColorVariant(
                name: "White auf Brand Night",
                foregroundColor: "#FFFFFF",
                backgroundColor: "#111827",
                backgroundIsTransparent: false,
                foregroundColorName: "White"
            )
        ]
        var exportOptions = ExportOptions()
        exportOptions.selectedFormats = [.svg]
        exportOptions.selectedResolutions = [.res1000]
        exportOptions.includeWebAndSocialAssets = true

        let plan = ExportPlanner.buildPlan(
            sourceSVGs: [icon, horizontal],
            colorVariants: colorVariants,
            exportOptions: exportOptions,
            paddingRatio: 0,
            exportRoot: root
        )

        let faviconJobs = plan.webJobs.filter {
            if case .faviconAdaptiveSVG = $0.kind {
                return true
            }
            if case .faviconSVG = $0.kind {
                return true
            }
            if case .faviconPNG = $0.kind {
                return true
            }
            if case .faviconICO = $0.kind {
                return true
            }
            if case .safariPinnedTabSVG = $0.kind {
                return true
            }
            return false
        }
        let appIconJobs = plan.webJobs.filter {
            if case .appleTouchIcon = $0.kind {
                return true
            }
            if case .webclip = $0.kind {
                return true
            }
            if case .manifestIcon = $0.kind {
                return true
            }
            if case .websiteManifest = $0.kind {
                return true
            }
            if case .websiteHeadSnippet = $0.kind {
                return true
            }
            return false
        }
        let profileJobs = plan.webJobs.filter {
            if case .socialProfile = $0.kind {
                return true
            }
            return false
        }
        let openGraphJobs = plan.webJobs.filter {
            if case .openGraph = $0.kind {
                return true
            }
            return false
        }

        #expect(plan.webJobs.count == 23)
        #expect(faviconJobs.count == 9)
        #expect(appIconJobs.count == 10)
        #expect(profileJobs.count == 2)
        #expect(openGraphJobs.count == 2)
        let adaptiveFaviconJob = faviconJobs.first {
            if case .faviconAdaptiveSVG = $0.kind {
                return true
            }
            return false
        }
        #expect(adaptiveFaviconJob?.lightModeVariant?.foregroundColor.hex == "#123456")
        #expect(
            ExportPlanner.normalizedHex(
                adaptiveFaviconJob?.darkModeVariant?.foregroundColor.hex ?? ""
            ) == "#ffffff"
        )
        #expect(adaptiveFaviconJob?.lightModeVariant?.backgroundColor?.hex == "#FFFFFF")
        #expect(adaptiveFaviconJob?.darkModeVariant?.backgroundColor?.hex == "#111827")
        #expect(faviconJobs.allSatisfy { !$0.variant.backgroundIsTransparent })
        #expect(appIconJobs.filter {
            if case .appleTouchIcon = $0.kind {
                return true
            }
            if case .webclip = $0.kind {
                return true
            }
            if case .manifestIcon = $0.kind {
                return true
            }
            return false
        }.allSatisfy { $0.svg.assetRole == .icon })
        #expect(appIconJobs.contains {
            if case .webclip(size: 256) = $0.kind {
                return true
            }
            return false
        })
        #expect(appIconJobs.contains {
            if case .manifestIcon(size: 1024, maskable: true) = $0.kind {
                return true
            }
            return false
        })
        #expect(profileJobs.allSatisfy { $0.svg.assetRole == .icon })
        #expect(openGraphJobs.allSatisfy { $0.svg.assetRole == .horizontal })
    }

    @Test func exportPlannerUsesHorizontalLogoForCompleteFaviconSetWhenIconIsMissing() {
        let root = FileManager.default.temporaryDirectory
        let horizontal = SourceSVG(
            url: root.appendingPathComponent("horizontal-only-brand.svg"),
            assetRole: .horizontal
        )
        let colorVariants = [
            ColorVariant(
                name: "Dark Teal auf Light Blue",
                foregroundColor: "#16708C",
                backgroundColor: "#CCEAF1",
                backgroundIsTransparent: false,
                foregroundColorName: "Dark Teal"
            ),
            ColorVariant(
                name: "Light Blue auf Dark Teal",
                foregroundColor: "#CCEAF1",
                backgroundColor: "#16708C",
                backgroundIsTransparent: false,
                foregroundColorName: "Light Blue"
            )
        ]
        let exportOptions = ExportOptions(
            selectedFormats: [],
            selectedResolutions: [],
            includeWebAndSocialAssets: true
        )

        let plan = ExportPlanner.buildPlan(
            sourceSVGs: [horizontal],
            colorVariants: colorVariants,
            exportOptions: exportOptions,
            paddingRatio: 0,
            exportRoot: root
        )
        let faviconJobs = plan.webJobs.filter {
            switch $0.kind {
            case .faviconAdaptiveSVG, .faviconSVG, .faviconPNG, .faviconICO, .safariPinnedTabSVG:
                true
            default:
                false
            }
        }

        #expect(plan.webJobs.count == 23)
        #expect(faviconJobs.count == 9)
        #expect(faviconJobs.allSatisfy { $0.svg.assetRole == .horizontal })
        #expect(faviconJobs.allSatisfy { !$0.variant.backgroundIsTransparent })
        #expect(!plan.skippedMessages.contains { $0.localizedCaseInsensitiveContains("favicon") })
    }

    @Test func exportPlannerAddsPatternCoverJobsWithoutCreatingStandardPatternExports() {
        let root = FileManager.default.temporaryDirectory
        let icon = SourceSVG(
            url: root.appendingPathComponent("cover-pack-icon.svg"),
            assetRole: .icon
        )
        let patterns = [
            SourceSVG(url: root.appendingPathComponent("pattern-1.svg"), assetRole: .pattern1),
            SourceSVG(url: root.appendingPathComponent("pattern-2.svg"), assetRole: .pattern2),
            SourceSVG(url: root.appendingPathComponent("pattern-3.svg"), assetRole: .pattern3),
            SourceSVG(url: root.appendingPathComponent("pattern-4.svg"), assetRole: .pattern4)
        ]
        let colorVariants = [
            ColorVariant(
                name: "Brand auf Primrose Sand",
                foregroundColor: "#0F1A1B",
                backgroundColor: "#FFF2D0",
                backgroundIsTransparent: false,
                foregroundColorName: "Carbon Deep"
            )
        ]
        var exportOptions = ExportOptions()
        exportOptions.selectedFormats = [.svg]
        exportOptions.selectedResolutions = [.res1000]
        exportOptions.includeWebAndSocialAssets = true

        let plan = ExportPlanner.buildPlan(
            sourceSVGs: [icon] + patterns,
            colorVariants: colorVariants,
            exportOptions: exportOptions,
            paddingRatio: 0,
            exportRoot: root
        )

        let coverJobs = plan.webJobs.filter {
            switch $0.kind {
            case .facebookCover, .linkedInProfileCover, .linkedInPageCover:
                true
            default:
                false
            }
        }

        #expect(plan.jobs.allSatisfy { $0.svg.assetRole.isPrimaryBrandAsset })
        #expect(coverJobs.count == 6)
        #expect(coverJobs.allSatisfy { $0.supportingSVGs.count == 4 })
        #expect(coverJobs.allSatisfy { $0.variant.backgroundColor?.hex == "#FFF2D0" })
    }
    
    @Test func exportPlanSeparatesSkippedTransparentPDFAndJPGSteps() {
        let root = FileManager.default.temporaryDirectory
        let svg = SourceSVG(
            url: root.appendingPathComponent("plan-source.svg"),
            assetRole: .icon
        )
        let colorVariants = [
            ColorVariant(
                name: "Brand Transparent",
                foregroundColor: "#123456",
                backgroundColor: "#FFFFFF",
                backgroundIsTransparent: true,
                foregroundColorName: "Brand"
            )
        ]
        var exportOptions = ExportOptions()
        exportOptions.selectedFormats = [.png, .jpg, .svg, .pdf]
        exportOptions.selectedResolutions = [.res1000]
        
        let plan = ExportPlanner.buildPlan(
            sourceSVGs: [svg],
            colorVariants: colorVariants,
            exportOptions: exportOptions,
            paddingRatio: 0,
            exportRoot: root
        )
        
        #expect(plan.jobCount == ExportPlanner.estimatedFileCount(
            sourceSVGCount: 1,
            colorVariants: colorVariants,
            exportOptions: exportOptions,
            paddingRatio: 0
        ))
        #expect(plan.skippedMessages.count == 6)
        #expect(plan.skippedMessages.allSatisfy { $0.contains("transparent version") })
    }
    
    @Test func exportSessionCompletionMessageMentionsAutoGeneratedFallbacks() {
        let variants = [
            ColorVariant(
                name: "Brand auf White",
                foregroundColor: "#123456",
                backgroundColor: "#FFFFFF",
                backgroundIsTransparent: false,
                foregroundColorName: "Brand"
            )
        ]
        
        let message = ExportSessionRunner.completionMessage(
            processedCount: 42,
            userColorVariants: variants
        )
        
        #expect(message.contains("Processed 42 files"))
        #expect(message.contains("auto-generated black and white variants"))
    }
    
    @Test func appPreferencesStoreRoundTripsSavedValues() {
        let suiteName = "LogoExporterProMaxTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        let store = AppPreferencesStore(defaults: defaults)
        let colorVariants = [
            ColorVariant(
                name: "Brand auf White",
                foregroundColor: "#123456",
                backgroundColor: "#FFFFFF",
                backgroundIsTransparent: false,
                foregroundColorName: "Brand"
            )
        ]
        let brandColors = [
            BrandColor(name: "Brand", hex: "#123456")
        ]
        let exportFolder = FileManager.default.temporaryDirectory.appendingPathComponent("prefs-export")
        
        store.saveColorVariants(colorVariants)
        store.saveBrandColors(brandColors)
        store.saveSelectedExportFolder(exportFolder)
        store.saveLockSVGForegroundColors(true)
        
        #expect(store.loadColorVariants() == colorVariants)
        #expect(store.loadBrandColors() == brandColors)
        #expect(store.loadSelectedExportFolder() == exportFolder)
        #expect(store.loadLockSVGForegroundColors())
        
        defaults.removePersistentDomain(forName: suiteName)
    }
    
    @Test func exportPathBuilderAddsTransparentSubfoldersAndSanitizedPNGFilename() {
        let root = FileManager.default.temporaryDirectory
        let svg = SourceSVG(
            url: root.appendingPathComponent("path-builder.svg"),
            assetRole: .horizontal
        )
        let variant = Variant(
            svgID: svg.id,
            foregroundColor: .init(hex: "#123456", name: "Dark Blue"),
            backgroundColor: nil,
            backgroundIsTransparent: true
        )
        
        let path = ExportPathBuilder.pngPath(
            for: svg,
            variant: variant,
            root: root,
            clientName: "ACME Studio",
            resolution: .res2000,
            clearSpaceRatio: 0.2
        )
        
        #expect(path.folder.path.hasSuffix("01 Logo & Icon/01 Logo/01 Horizontal/01 Digital (RGB)/02 PNG/01 Mit Mindestfreiraum/01 Transparenter Hintergrund"))
        #expect(path.filename == "acme_studio_horizontal_logo_dark_blue_auf_transparent_clearspace_2000px_rgb.png")
    }

    @Test func exportPathBuilderPlacesWebAssetsInTopLevelFolder() {
        let root = FileManager.default.temporaryDirectory
        let svg = SourceSVG(
            url: root.appendingPathComponent("web-path-builder.svg"),
            assetRole: .icon
        )
        let variant = Variant(
            svgID: svg.id,
            foregroundColor: .init(hex: "#FFFFFF", name: "White"),
            backgroundColor: .init(hex: "#111827", name: "Night"),
            backgroundIsTransparent: false
        )
        let job = WebExportJob(
            svg: svg,
            variant: variant,
            exportRoot: root,
            kind: .faviconSVG(.darkMode)
        )

        let path = ExportPathBuilder.webPath(for: job)

        #expect(path.folder.path.hasSuffix("02 Web & Social/01 Favicons"))
        #expect(path.filename == "favicon-dark-mode.svg")
    }

    @Test func exportPathBuilderPlacesWebclipInAppIconsFolder() {
        let root = FileManager.default.temporaryDirectory
        let svg = SourceSVG(
            url: root.appendingPathComponent("webclip-path-builder.svg"),
            assetRole: .icon
        )
        let variant = Variant(
            svgID: svg.id,
            foregroundColor: .init(hex: "#FFF2D0", name: "Primrose Sand"),
            backgroundColor: .init(hex: "#0F1A1B", name: "Carbon Deep"),
            backgroundIsTransparent: false
        )
        let job = WebExportJob(
            svg: svg,
            variant: variant,
            exportRoot: root,
            kind: .webclip(size: 256)
        )

        let path = ExportPathBuilder.webPath(for: job)

        #expect(path.folder.path.hasSuffix("02 Web & Social/02 App Icons"))
        #expect(path.filename == "webclip-256x256.png")
    }

    @Test func exportPathBuilderCreatesFullyEnglishPackageNames() {
        let root = FileManager.default.temporaryDirectory
        let svg = SourceSVG(
            url: root.appendingPathComponent("path-builder-english.svg"),
            assetRole: .horizontal
        )
        let transparentVariant = Variant(
            svgID: svg.id,
            foregroundColor: .init(hex: "#16708C", name: "Dark Teal"),
            backgroundColor: nil,
            backgroundIsTransparent: true
        )
        let solidVariant = Variant(
            svgID: svg.id,
            foregroundColor: .init(hex: "#16708C", name: "Dark Teal"),
            backgroundColor: .init(hex: "#CCEAF1", name: "Light Blue"),
            backgroundIsTransparent: false
        )

        let pngPath = ExportPathBuilder.pngPath(
            for: svg,
            variant: transparentVariant,
            root: root,
            clientName: "Acme",
            resolution: .res2000,
            clearSpaceRatio: 0.2,
            language: .english
        )
        let pdfPath = ExportPathBuilder.pdfPath(
            for: svg,
            variant: solidVariant,
            root: root,
            clientName: "Acme",
            clearSpaceRatio: 0,
            language: .english
        )

        #expect(pngPath.folder.path.hasSuffix("01 Logo & Icon/01 Logo/01 Horizontal/01 Digital (RGB)/02 PNG/01 With Minimum Clear Space/01 Transparent Background"))
        #expect(pngPath.filename == "acme_horizontal_logo_dark_teal_on_transparent_clearspace_2000px_rgb.png")
        #expect(pdfPath.folder.path.hasSuffix("01 Logo & Icon/01 Logo/01 Horizontal/02 Print (CMYK)/01 PDF/02 Without Clear Space"))
        #expect(pdfPath.filename == "acme_horizontal_logo_dark_teal_on_light_blue_no_clearspace_cmyk.pdf")
    }

    @Test func exportPathBuilderUsesGenericLogoFilenameWhenOnlyOneWordmarkRoleExists() {
        let root = FileManager.default.temporaryDirectory
        let svg = SourceSVG(
            url: root.appendingPathComponent("path-builder-single-wordmark.svg"),
            assetRole: .horizontal
        )
        let variant = Variant(
            svgID: svg.id,
            foregroundColor: .init(hex: "#123456", name: "Dark Blue"),
            backgroundColor: .init(hex: "#FFFFFF", name: "White"),
            backgroundIsTransparent: false
        )

        let path = ExportPathBuilder.jpgPath(
            for: svg,
            variant: variant,
            root: root,
            clientName: "ACME Studio",
            resolution: .res1000,
            clearSpaceRatio: 0,
            wordmarkNamingStyle: .generic
        )

        #expect(path.folder.path.hasSuffix("01 Logo & Icon/01 Logo/01 Digital (RGB)/01 JPG/02 Ohne Freiraum"))
        #expect(path.filename == "acme_studio_logo_dark_blue_auf_white_no_clearspace_1000px_rgb.jpg")
    }

    @Test func singleLogoPackageUsesLogoAsRootWithoutCombinedFolder() {
        let root = FileManager.default.temporaryDirectory
        let svg = SourceSVG(
            url: root.appendingPathComponent("single-logo.svg"),
            assetRole: .horizontal
        )
        let variant = Variant(
            svgID: svg.id,
            foregroundColor: .init(hex: "#16708C", name: "Dark Teal"),
            backgroundColor: .init(hex: "#CCEAF1", name: "Light Blue"),
            backgroundIsTransparent: false
        )

        let path = ExportPathBuilder.svgPath(
            for: svg,
            variant: variant,
            root: root,
            clientName: "Acme",
            clearSpaceRatio: 0.5,
            language: .english,
            singleLogoPackage: true
        )

        #expect(path.folder.path.hasSuffix("01 Logo/01 Horizontal/01 Digital (RGB)/03 SVG/01 With Minimum Clear Space/02 With Background"))
        #expect(!path.folder.path.contains("01 Logo & Icon"))
    }
    
    @Test func exportPathBuilderKeepsSolidPDFsOutOfBackgroundSubfolders() {
        let root = FileManager.default.temporaryDirectory
        let svg = SourceSVG(
            url: root.appendingPathComponent("path-builder.pdf.svg"),
            assetRole: .vertical
        )
        let variant = Variant(
            svgID: svg.id,
            foregroundColor: .init(hex: "#FFFFFF", name: "White"),
            backgroundColor: .init(hex: "#000000", name: "Rich Black"),
            backgroundIsTransparent: false
        )
        
        let path = ExportPathBuilder.pdfPath(
            for: svg,
            variant: variant,
            root: root,
            clientName: "Kim & Co.",
            clearSpaceRatio: 0
        )
        
        #expect(path.folder.path.hasSuffix("01 Logo & Icon/01 Logo/02 Vertical/02 Druck (CMYK)/01 PDF/02 Ohne Freiraum"))
        #expect(!path.folder.path.contains("Mit Hintergrund"))
        #expect(path.filename == "kim_co_vertical_logo_white_auf_rich_black_no_clearspace_cmyk.pdf")
    }

    @Test func genericWordmarkFolderStructureOmitsOrientationSubfolder() {
        let root = FileManager.default.temporaryDirectory
        let svg = SourceSVG(
            url: root.appendingPathComponent("path-builder-generic-folder.pdf.svg"),
            assetRole: .vertical
        )
        let variant = Variant(
            svgID: svg.id,
            foregroundColor: .init(hex: "#FFFFFF", name: "White"),
            backgroundColor: .init(hex: "#000000", name: "Rich Black"),
            backgroundIsTransparent: false
        )

        let path = ExportPathBuilder.pdfPath(
            for: svg,
            variant: variant,
            root: root,
            clientName: "Kim & Co.",
            clearSpaceRatio: 0.5,
            wordmarkNamingStyle: .generic
        )

        #expect(path.folder.path.hasSuffix("01 Logo & Icon/01 Logo/02 Druck (CMYK)/01 PDF/01 Mit Mindestfreiraum"))
        #expect(!path.folder.path.contains("Vertical"))
        #expect(path.filename == "kim_co_logo_white_auf_rich_black_clearspace_cmyk.pdf")
    }
    
    @Test func exportCanvasLayoutPutsWideLogoOnWholePixelsWithLongestSideAtTarget() {
        let layout = ExportCanvasLayout.make(
            svgDimensions: CGSize(width: 200, height: 100),
            targetResolution: 1000,
            clearSpaceRatio: 0.1
        )

        // Exact: logo height 454.55, clear space 45.45 → snapped to 45 and 910 × 455.
        #expect(layout.clearSpace == 45)
        #expect(layout.logoSize == CGSize(width: 910, height: 455))
        #expect(layout.canvasSize == CGSize(width: 1000, height: 545))
    }

    @Test func exportCanvasLayoutPutsTallLogoOnWholePixelsWithLongestSideAtTarget() {
        let layout = ExportCanvasLayout.make(
            svgDimensions: CGSize(width: 100, height: 200),
            targetResolution: 1000,
            clearSpaceRatio: 0.25
        )

        // Exact: logo height 666.67, clear space 166.67 → snapped to 167 and 333 × 666.
        #expect(layout.clearSpace == 167)
        #expect(layout.logoSize == CGSize(width: 333, height: 666))
        #expect(layout.canvasSize == CGSize(width: 667, height: 1000))
    }

    @Test func exportCanvasLayoutIsAlwaysWholePixelsAndSymmetric() {
        for (width, height) in [(588.3, 526.33), (3112.7, 500.0), (120.0, 977.0), (64.0, 64.0)] {
            for ratio in [0.0, 0.1, 0.25, 0.5] {
                for target in [1000.0, 2000.0, 4000.0] {
                    let layout = ExportCanvasLayout.make(
                        svgDimensions: CGSize(width: width, height: height),
                        targetResolution: target,
                        clearSpaceRatio: ratio
                    )
                    let values = [
                        layout.logoSize.width, layout.logoSize.height,
                        layout.canvasSize.width, layout.canvasSize.height, layout.clearSpace
                    ]
                    #expect(values.allSatisfy { $0 == $0.rounded() })
                    // Compare as Double: the canvas is CGFloat, and a mixed comparison inside
                    // #expect does not treat equal values of the two types as equal.
                    #expect(Double(max(layout.canvasSize.width, layout.canvasSize.height)) == target)
                    #expect(layout.canvasSize.width == layout.logoSize.width + (2 * layout.clearSpace))
                    #expect(layout.canvasSize.height == layout.logoSize.height + (2 * layout.clearSpace))
                    // Snapping moves the clear space by about one pixel at most.
                    #expect(abs(layout.clearSpace - (layout.logoSize.height * ratio)) <= 1.5)
                }
            }
        }
    }

    @Test func exportCanvasLayoutKeepsExactProportionsForVectorOutput() {
        let layout = ExportCanvasLayout.make(
            svgDimensions: CGSize(width: 200, height: 100),
            targetResolution: 2000,
            clearSpaceRatio: 0.25,
            snapToWholePixels: false
        )

        #expect(abs(layout.clearSpace - (layout.logoSize.height * 0.25)) < 0.000001)
        #expect(abs(layout.canvasSize.width - 2000) < 0.000001)
        #expect(abs((layout.logoSize.width / layout.logoSize.height) - 2) < 0.000001)
    }

    @Test func printColorMapperWritesBrandCMYKAndKOnlyBlack() {
        let eps = """
        %!PS-Adobe-3.0 EPSF-3.0
        %%BoundingBox: 0 0 639 593
        /rg { setrgbcolor } bind def
        0.909804 0.34902 0.0470588 rg
        0 0 638.598 592.121 re f
        0.560784 0.705882 0.690196 RG
        0 g
        1 g
        0.2 0.4 0.6 rg
        """
        let result = PrintColorMapper.rewrite(
            eps: eps,
            brandCMYKByHex: [
                "#e8590c": CMYKColor(c: 0, m: 72, y: 95, k: 0),
                "#8FB4B0": CMYKColor(c: 16, m: 0, y: 1, k: 27)
            ],
            hiResBoundingBox: CGSize(width: 638.598, height: 592.121)
        )

        #expect(result.eps.contains("\n0 0.72 0.95 0 setcmykcolor\n"))
        #expect(result.eps.contains("\n0.16 0 0.01 0.27 setcmykcolor\n"))
        // Pure black is black ink only; pure white is no ink.
        #expect(result.eps.contains("\n0 0 0 1 setcmykcolor\n"))
        #expect(result.eps.contains("\n0 0 0 0 setcmykcolor\n"))
        // A colour without a brand value stays as it was and is reported.
        #expect(result.eps.contains("0.2 0.4 0.6 rg"))
        #expect(result.unmappedHexes == ["#336699"])
        #expect(result.mappedHexes.sorted() == ["#000000", "#8FB4B0", "#E8590C", "#FFFFFF"])
        // The prolog definition and the artwork are untouched; the page keeps its exact size.
        #expect(result.eps.contains("/rg { setrgbcolor } bind def"))
        #expect(result.eps.contains("0 0 638.598 592.121 re f"))
        #expect(result.eps.contains("%%BoundingBox: 0 0 639 593\n%%HiResBoundingBox: 0 0 638.59800 592.12100"))
    }

    private static let brandFileJSON = """
    {"result":{"schemaVersion":1,
      "system":{"key":"primary","name":"Example Studio"},
      "tokens":[
        {"key":"space.logo-clear-space-ratio","type":"number","label":"Logo Clear Space Ratio","value":0.5,"displayOrder":9},
        {"key":"color.white","type":"color","label":"White","value":{"hex":"#ffffff"},"displayOrder":2},
        {"key":"color.sea-grey","type":"color","label":"Sea Grey","displayOrder":0,
         "value":{"hex":"#8FB4B0","cmyk":{"c":16,"k":27,"m":0,"y":1},"pantone":"5513 C"}},
        {"key":"color.sky","type":"color","label":"Sky","value":{"hex":"#3BA0D9"},"displayOrder":1},
        {"key":"color.broken","type":"color","label":"Broken","value":{"hex":"not-a-colour"},"displayOrder":3},
        {"key":"size.logo-minimum-digital-width","type":"dimension","label":"Min","value":{"unit":"px","value":80}}
      ],
      "assets":[
        {"key":"wordmark-dark","type":"logo","variant":"dark","displayName":"Wordmark dark","mediaType":"image/svg+xml"},
        {"key":"some-photo","type":"image","displayName":"Photo"}
      ]}}
    """

    @Test func brandFileImportReadsColoursPrintValuesClearSpaceAndLogos() throws {
        let brandFile = try BrandFileImport.load(from: Data(Self.brandFileJSON.utf8))

        #expect(brandFile.brandName == "Example Studio")
        #expect(brandFile.clearSpaceRatio == 0.5)
        // In display order; the invalid colour is left out; hex is normalised.
        #expect(brandFile.brandColors.map(\.name) == ["Sea Grey", "Sky", "White"])
        #expect(brandFile.brandColors.map(\.hex) == ["#8FB4B0", "#3BA0D9", "#FFFFFF"])
        #expect(brandFile.brandColors[0].cmyk == CMYKColor(c: 16, m: 0, y: 1, k: 27))
        #expect(brandFile.brandColors[1].cmyk == nil)
        #expect(brandFile.logoAssets == [
            BrandFileImport.LogoAsset(key: "wordmark-dark", displayName: "Wordmark dark", variant: "dark")
        ])
    }

    @Test func brandFileImportAlsoReadsTheUnwrappedForm() throws {
        let wrapped = try JSONSerialization.jsonObject(with: Data(Self.brandFileJSON.utf8)) as? [String: Any]
        let inner = try #require(wrapped?["result"])
        let brandFile = try BrandFileImport.load(from: JSONSerialization.data(withJSONObject: inner))

        #expect(brandFile.brandColors.count == 3)
    }

    @Test func brandFileImportRejectsFilesThatAreNotABrandFile() {
        #expect(throws: BrandFileImport.ImportError.notJSON) {
            try BrandFileImport.load(from: Data("not json".utf8))
        }
        #expect(throws: BrandFileImport.ImportError.notABrandFile) {
            try BrandFileImport.load(from: Data(#"{"clientName":"x"}"#.utf8))
        }
        #expect(throws: BrandFileImport.ImportError.noColors) {
            try BrandFileImport.load(from: Data(#"{"tokens":[]}"#.utf8))
        }
    }

    @Test func brandFileImportMergesIntoExistingColoursWithoutDuplicates() throws {
        let brandFile = try BrandFileImport.load(from: Data(Self.brandFileJSON.utf8))
        let existing = [
            BrandColor(name: "My Grey", hex: "#8fb4b0"),
            BrandColor(name: "Ink", hex: "#1A1A1A")
        ]

        let merged = brandFile.merging(into: existing)

        // The existing colour keeps its name and place and gains the print value.
        #expect(merged.map(\.name) == ["My Grey", "Ink", "Sky", "White"])
        #expect(merged[0].cmyk == CMYKColor(c: 16, m: 0, y: 1, k: 27))
        #expect(merged[0].id == existing[0].id)
    }

    @Test func svgDocumentInspectorFindsComplexityAndColors() throws {
        let sourceURL = try temporarySVGURL(
            named: "svg-analysis",
            contents: """
            <svg viewBox="0 0 20 10" xmlns="http://www.w3.org/2000/svg">
              <style>
                .primary { fill: #112233; }
                .secondary { fill: #445566; }
              </style>
              <rect class="primary" width="10" height="10"/>
              <rect class="secondary" x="10" width="10" height="10" fill="#778899"/>
            </svg>
            """
        )
        defer { try? FileManager.default.removeItem(at: sourceURL) }
        
        let analysis = SVGDocumentInspector.analyzeColors(from: sourceURL)
        
        #expect(analysis != nil)
        #expect(analysis?.isComplex == true)
        #expect(analysis?.hasStyleBlock == true)
        #expect(analysis?.cssColors.contains("#112233") == true)
        #expect(analysis?.cssColors.contains("#445566") == true)
        #expect(analysis?.inlineColors.contains("#778899") == true)
    }
    
    @Test func inkscapeToolPrefersFirstExistingExecutablePath() throws {
        let tempDirectory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: tempDirectory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDirectory) }
        
        let secondPath = tempDirectory.appendingPathComponent("inkscape")
        try Data().write(to: secondPath)
        
        let executableURL = InkscapeTool.findExecutable(
            in: [
                tempDirectory.appendingPathComponent("missing-inkscape").path,
                secondPath.path
            ]
        )

        #expect(executableURL?.path == secondPath.path)
    }

    @Test func inkscapeToolLaunchesResolvedExecutableDirectly() {
        let executableURL = URL(fileURLWithPath: "/opt/homebrew/Caskroom/inkscape/1.4.3/Inkscape.app/Contents/MacOS/inkscape")

        let launchCommand = InkscapeTool.makeLaunchCommand(
            executableURL: executableURL,
            arguments: ["source.svg", "--export-type=png"]
        )

        #expect(launchCommand.executableURL.path != "/usr/bin/open")
        #expect(launchCommand.executableURL.lastPathComponent == "inkscape")
        #expect(launchCommand.arguments.contains("source.svg"))
        #expect(launchCommand.arguments.contains("--export-type=png"))
    }

    @Test func inkscapeToolResolvesHomebrewWrapperBeforeLaunching() throws {
        let tempDirectory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: tempDirectory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDirectory) }

        let wrapperURL = tempDirectory.appendingPathComponent("inkscape.wrapper.sh")
        try """
        #!/bin/sh
        exec '/Applications/Inkscape.app/Contents/MacOS/inkscape' "$@"
        """.write(to: wrapperURL, atomically: true, encoding: .utf8)

        let launchCommand = InkscapeTool.makeLaunchCommand(
            executableURL: wrapperURL,
            arguments: ["source.svg", "--export-type=pdf"],
            fileManager: .default
        )

        #expect(launchCommand.executableURL.path == "/Applications/Inkscape.app/Contents/MacOS/inkscape")
        #expect(launchCommand.arguments.contains("--export-type=pdf"))
    }

    @Test func importedSVGStorePreservesReadablePreferredFilename() throws {
        let data = Data("<svg xmlns=\"http://www.w3.org/2000/svg\"/>".utf8)
        let filename = "Sample Horizontal \(UUID().uuidString).svg"

        let cachedURL = try ImportedSVGStore.persistImportedData(
            data,
            preferredName: filename
        )
        defer { ImportedSVGStore.removeCachedFileIfNeeded(at: cachedURL) }

        #expect(cachedURL.lastPathComponent == filename)
    }

    @Test func importedSVGStoreReusesExistingFileForIdenticalData() throws {
        let data = Data("<svg xmlns=\"http://www.w3.org/2000/svg\"><rect width=\"10\" height=\"10\"/></svg>".utf8)

        let firstURL = try ImportedSVGStore.persistImportedData(
            data,
            preferredName: "icon.svg"
        )
        let secondURL = try ImportedSVGStore.persistImportedData(
            data,
            preferredName: "icon.svg"
        )
        defer { ImportedSVGStore.removeCachedFileIfNeeded(at: firstURL) }

        #expect(firstURL == secondURL)
    }
    
    @Test func ghostscriptToolBuildsBundledEnvironmentVariables() {
        let bundleResourcePath = "/Applications/LogoExporterProMax.app/Contents/Resources"
        let executableURL = URL(fileURLWithPath: "\(bundleResourcePath)/Inkscape.app/Contents/Resources/bin/gs")
        let environment = GhostscriptTool.environment(
            for: executableURL,
            bundleResourcePath: bundleResourcePath,
            baseEnvironment: ["PATH": "/usr/bin"]
        )
        
        #expect(environment["PATH"] == "/usr/bin")
        #expect(environment["GS_LIB"] == "\(bundleResourcePath)/Inkscape.app/Contents/Resources/share/ghostscript/9.56.1/lib")
        #expect(environment["GS_FONTPATH"] == "\(bundleResourcePath)/Inkscape.app/Contents/Resources/share/fonts")
        #expect(environment["GS_RESOURCE_DIR"] == "\(bundleResourcePath)/Inkscape.app/Contents/Resources/share/ghostscript/9.56.1/Resource")
    }
    
    @Test func ghostscriptToolFindsPreferredCMYKProfile() throws {
        let tempDirectory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: tempDirectory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDirectory) }
        
        let profileURL = tempDirectory.appendingPathComponent("CoatedFOGRA39.icc")
        try Data("icc".utf8).write(to: profileURL)
        
        let profile = GhostscriptTool.preferredCMYKProfile(searchDirectories: [tempDirectory.path])
        
        #expect(profile == profileURL.path)
    }
    
    @Test func assetRoleCarriesExportNamingMetadata() {
        #expect(AssetRole.icon.displayName == "Icon")
        #expect(!AssetRole.icon.isLogo)
        #expect(AssetRole.horizontal.isLogo)
        #expect(AssetRole.vertical.isLogo)
        #expect(AssetRole.icon.folderComponents == ["01 Logo & Icon", "02 Icon"])
        #expect(AssetRole.horizontal.filenameComponent() == "horizontal_logo")
        #expect(AssetRole.horizontal.filenameComponent(wordmarkNamingStyle: .generic) == "logo")
        #expect(AssetRole.vertical.filenameComponent(wordmarkNamingStyle: .generic) == "logo")
        #expect(AssetRole.vertical.folderComponents == ["01 Logo & Icon", "01 Logo", "02 Vertical"])
        #expect(AssetRole.horizontal.folderComponents(wordmarkNamingStyle: .generic) == ["01 Logo & Icon", "01 Logo"])
        #expect(AssetRole.vertical.folderComponents(wordmarkNamingStyle: .generic) == ["01 Logo & Icon", "01 Logo"])
        #expect(AssetRole.horizontal.folderComponents(singleLogoPackage: true) == ["01 Logo", "01 Horizontal"])
        #expect(AssetRole.vertical.folderComponents(singleLogoPackage: true) == ["01 Logo", "02 Vertical"])
        #expect(AssetRole.icon.folderComponents(singleLogoPackage: true) == ["01 Logo & Icon", "02 Icon"])
    }
    
    @Test func sourceSVGDecodesLegacyOrientationKeyIntoAssetRole() throws {
        let jsonData = Data("""
        {
          "id": "E0F3465A-0C92-4EF0-B3E3-C7BFA7B88611",
          "url": "file:///tmp/legacy.svg",
          "orientation": "horizontal"
        }
        """.utf8)
        
        let decoded = try JSONDecoder().decode(SourceSVG.self, from: jsonData)
        
        #expect(decoded.assetRole == .horizontal)
        #expect(!decoded.containsLiveText)
    }

    @Test func sourceSVGDetectsLiveTextFromSourceMarkup() throws {
        let sourceURL = try temporarySVGURL(
            named: "live-text-source",
            contents: """
            <svg viewBox="0 0 10 10" xmlns="http://www.w3.org/2000/svg">
              <text x="1" y="8">Sample Studio</text>
            </svg>
            """
        )
        defer { try? FileManager.default.removeItem(at: sourceURL) }

        let sourceSVG = SourceSVG(url: sourceURL, assetRole: .horizontal)

        #expect(sourceSVG.containsLiveText)
    }

    @Test func sourceSVGDoesNotFlagOutlinedWordmarkAsLiveText() throws {
        let sourceURL = try temporarySVGURL(
            named: "outlined-wordmark",
            contents: """
            <svg viewBox="0 0 10 10" xmlns="http://www.w3.org/2000/svg">
              <path d="M0 0h10v10H0z"/>
            </svg>
            """
        )
        defer { try? FileManager.default.removeItem(at: sourceURL) }

        let sourceSVG = SourceSVG(url: sourceURL, assetRole: .horizontal)

        #expect(!sourceSVG.containsLiveText)
    }
    
    @Test func assetExporterAddsBackgroundRectForSolidSVGWithoutClearSpace() throws {
        let sourceURL = try temporarySVGURL(
            named: "solid-export",
            contents: """
            <svg viewBox="0 0 10 10" xmlns="http://www.w3.org/2000/svg">
              <rect width="10" height="10" fill="#000000"/>
            </svg>
            """
        )
        defer { try? FileManager.default.removeItem(at: sourceURL) }
        
        let sourceSVG = SourceSVG(url: sourceURL, assetRole: .icon)
        let variant = Variant(
            svgID: sourceSVG.id,
            foregroundColor: .init(hex: "#FFFFFF", name: "White"),
            backgroundColor: .init(hex: "#123456", name: "Brand Blue"),
            backgroundIsTransparent: false
        )
        let exporter = AssetExporter(clientName: "ACME", lockForegroundColors: false)
        
        let output = try exporter.svgOutputString(svg: sourceSVG, variant: variant, clearSpaceRatio: 0)
        
        #expect(output.contains("fill=\"#123456\""))
        #expect(output.contains("<rect width=\"10.0\" height=\"10.0\" fill=\"#123456\"/>"))
    }
    
    private func temporarySVGURL(named name: String, contents: String) throws -> URL {
        try temporarySVGURL(named: name, data: Data(contents.utf8))
    }
    
    private func temporarySVGURL(named name: String, data: Data) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(name)-\(UUID().uuidString).svg")
        try data.write(to: url)
        return url
    }
}
