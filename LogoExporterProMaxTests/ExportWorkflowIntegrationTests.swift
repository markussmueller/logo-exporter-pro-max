import AppKit
import Foundation
import Testing
@testable import LogoExporterProMax

struct ExportWorkflowIntegrationTests {
    @Test func svgExportSessionProducesExpectedFilesEndToEnd() throws {
        let exportRoot = try temporaryDirectory(named: "svg-export-session")
        let sourceURL = try temporarySVGURL(
            named: "integration-source",
            contents: """
            <svg viewBox="0 0 20 10" xmlns="http://www.w3.org/2000/svg">
              <rect width="20" height="10" fill="#000000"/>
            </svg>
            """
        )
        defer {
            try? FileManager.default.removeItem(at: exportRoot)
            try? FileManager.default.removeItem(at: sourceURL)
        }
        
        let sourceSVG = SourceSVG(url: sourceURL, assetRole: .icon)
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
        exportOptions.selectedFormats = [.svg]
        exportOptions.selectedResolutions = [.res1000]
        exportOptions.includeWebAndSocialAssets = false
        
        let plan = ExportPlanner.buildPlan(
            sourceSVGs: [sourceSVG],
            colorVariants: colorVariants,
            exportOptions: exportOptions,
            paddingRatio: 0,
            exportRoot: exportRoot
        )
        
        let logs = TestLogStore()
        let exporter = AssetExporter(
            clientName: "Sample Studio",
            lockForegroundColors: false,
            bundleResourcePath: nil,
            logger: { logs.append($0) }
        )
        
        let processedCount = ExportSessionRunner.run(
            plan: plan,
            exporter: exporter,
            logger: { logs.append($0) },
            progress: { _ in }
        )
        let recordedLogs = logs.snapshot()
        
        let exportedSVGs = try exportedFiles(in: exportRoot, withExtension: "svg")
        let transparentPath = ExportPathBuilder.svgPath(
            for: sourceSVG,
            variant: Variant(
                svgID: sourceSVG.id,
                foregroundColor: .init(hex: "#123456", name: "Brand"),
                backgroundColor: nil,
                backgroundIsTransparent: true
            ),
            root: exportRoot,
            clientName: "Sample Studio",
            clearSpaceRatio: 0
        )
        
        #expect(processedCount == 6)
        #expect(exportedSVGs.count == 6)
        #expect(recordedLogs.contains { $0.contains("Exported SVG") })
        #expect(FileManager.default.fileExists(atPath: transparentPath.0.appendingPathComponent(transparentPath.1).path))
        
        let transparentContents = try String(
            contentsOf: transparentPath.0.appendingPathComponent(transparentPath.1),
            encoding: .utf8
        )
        #expect(transparentContents.contains("#123456"))
    }

    @Test func webAndSocialPackExportsTopLevelDeliverables() throws {
        guard InkscapeTool.findExecutable() != nil else {
            return
        }

        let exportRoot = try temporaryDirectory(named: "web-social-export-session")
        let horizontalURL = try temporarySVGURL(
            named: "web-pack-horizontal",
            contents: """
            <svg viewBox="0 0 120 32" xmlns="http://www.w3.org/2000/svg">
              <path d="M0 0H120V32H0Z" fill="#000000"/>
            </svg>
            """
        )
        defer {
            try? FileManager.default.removeItem(at: exportRoot)
            try? FileManager.default.removeItem(at: horizontalURL)
        }

        let sourceSVGs = [
            SourceSVG(url: horizontalURL, assetRole: .horizontal)
        ]
        let colorVariants = [
            ColorVariant(
                name: "Brand auf White",
                foregroundColor: "#123456",
                backgroundColor: "#FFFFFF",
                backgroundIsTransparent: false,
                foregroundColorName: "Brand"
            ),
            ColorVariant(
                name: "White auf Night",
                foregroundColor: "#FFFFFF",
                backgroundColor: "#111827",
                backgroundIsTransparent: false,
                foregroundColorName: "White"
            )
        ]
        var exportOptions = ExportOptions()
        exportOptions.selectedFormats = []
        exportOptions.selectedResolutions = [.res1000]
        exportOptions.includeWebAndSocialAssets = true

        let plan = ExportPlanner.buildPlan(
            sourceSVGs: sourceSVGs,
            colorVariants: colorVariants,
            exportOptions: exportOptions,
            paddingRatio: 0,
            exportRoot: exportRoot
        )

        let logs = TestLogStore()
        let exporter = AssetExporter(
            clientName: "Sample Studio",
            lockForegroundColors: false,
            bundleResourcePath: nil,
            logger: { logs.append($0) }
        )

        let processedCount = ExportSessionRunner.run(
            plan: plan,
            exporter: exporter,
            logger: { logs.append($0) },
            progress: { _ in }
        )

        #expect(plan.jobs.isEmpty)
        #expect(plan.webJobs.count == 23)
        #expect(processedCount == 23)

        let adaptiveFaviconURL = exportRoot
            .appendingPathComponent("02 Web & Social/01 Favicons")
            .appendingPathComponent("favicon.svg")
        let faviconLightURL = exportRoot
            .appendingPathComponent("02 Web & Social/01 Favicons")
            .appendingPathComponent("favicon-light-mode.svg")
        let faviconDarkURL = exportRoot
            .appendingPathComponent("02 Web & Social/01 Favicons")
            .appendingPathComponent("favicon-dark-mode-32x32.png")
        let pinnedTabURL = exportRoot
            .appendingPathComponent("02 Web & Social/01 Favicons")
            .appendingPathComponent("safari-pinned-tab.svg")
        let manifestURL = exportRoot
            .appendingPathComponent("02 Web & Social/05 Website Snippet")
            .appendingPathComponent("site.webmanifest")
        let webclipURL = exportRoot
            .appendingPathComponent("02 Web & Social/02 App Icons")
            .appendingPathComponent("webclip-256x256.png")
        let maskable1024URL = exportRoot
            .appendingPathComponent("02 Web & Social/02 App Icons")
            .appendingPathComponent("android-chrome-maskable-1024x1024.png")
        let appleTouch152URL = exportRoot
            .appendingPathComponent("02 Web & Social/02 App Icons")
            .appendingPathComponent("apple-touch-icon-152x152.png")
        let appleTouch167URL = exportRoot
            .appendingPathComponent("02 Web & Social/02 App Icons")
            .appendingPathComponent("apple-touch-icon-167x167.png")
        let appleTouch180URL = exportRoot
            .appendingPathComponent("02 Web & Social/02 App Icons")
            .appendingPathComponent("apple-touch-icon.png")
        let snippetURL = exportRoot
            .appendingPathComponent("02 Web & Social/05 Website Snippet")
            .appendingPathComponent("website-head-snippet.html")
        let profileLightURL = exportRoot
            .appendingPathComponent("02 Web & Social/03 Profile Images")
            .appendingPathComponent("social_profile_light-mode_1080x1080.png")
        let ogDarkURL = exportRoot
            .appendingPathComponent("02 Web & Social/04 Open Graph")
            .appendingPathComponent("og_image_dark-mode_1200x630.png")

        #expect(FileManager.default.fileExists(atPath: adaptiveFaviconURL.path))
        #expect(FileManager.default.fileExists(atPath: faviconLightURL.path))
        #expect(FileManager.default.fileExists(atPath: faviconDarkURL.path))
        #expect(FileManager.default.fileExists(atPath: pinnedTabURL.path))
        #expect(FileManager.default.fileExists(atPath: manifestURL.path))
        #expect(FileManager.default.fileExists(atPath: webclipURL.path))
        #expect(FileManager.default.fileExists(atPath: maskable1024URL.path))
        #expect(FileManager.default.fileExists(atPath: appleTouch152URL.path))
        #expect(FileManager.default.fileExists(atPath: appleTouch167URL.path))
        #expect(FileManager.default.fileExists(atPath: appleTouch180URL.path))
        #expect(FileManager.default.fileExists(atPath: snippetURL.path))
        #expect(FileManager.default.fileExists(atPath: profileLightURL.path))
        #expect(FileManager.default.fileExists(atPath: ogDarkURL.path))

        let adaptiveFaviconContents = try String(contentsOf: adaptiveFaviconURL, encoding: .utf8)
        let lightFaviconContents = try String(contentsOf: faviconLightURL, encoding: .utf8)
        let pinnedTabContents = try String(contentsOf: pinnedTabURL, encoding: .utf8)
        let manifestContents = try String(contentsOf: manifestURL, encoding: .utf8)
        let snippetContents = try String(contentsOf: snippetURL, encoding: .utf8)

        #expect(adaptiveFaviconContents.contains("prefers-color-scheme: dark"))
        #expect(adaptiveFaviconContents.contains("currentColor"))
        #expect(adaptiveFaviconContents.contains("--favicon-background"))
        #expect(adaptiveFaviconContents.contains("#123456"))
        #expect(adaptiveFaviconContents.contains("#ffffff"))
        #expect(adaptiveFaviconContents.contains("#111827"))
        #expect(lightFaviconContents.contains("<rect"))
        #expect(lightFaviconContents.contains("#ffffff"))
        #expect(pinnedTabContents.contains("viewBox=\"0 0 16 16\""))
        #expect(pinnedTabContents.contains("#000000"))
        #expect(!pinnedTabContents.contains("<rect"))
        #expect(snippetContents.contains("/favicon.svg"))
        #expect(snippetContents.contains("webclip-256x256.png"))
        #expect(snippetContents.contains("media=\"(prefers-color-scheme: dark)\""))
        #expect(snippetContents.contains("mask-icon\" href=\"/safari-pinned-tab.svg\" color=\"#123456\""))
        #expect(snippetContents.contains("sizes=\"152x152\" href=\"/apple-touch-icon-152x152.png\""))
        #expect(snippetContents.contains("sizes=\"167x167\" href=\"/apple-touch-icon-167x167.png\""))
        #expect(snippetContents.contains("sizes=\"180x180\" href=\"/apple-touch-icon.png\""))
        #expect(snippetContents.contains("/og_image_light-mode_1200x630.png"))
        #expect(!snippetContents.contains("matchMedia"))
        #expect(manifestContents.contains("/android-chrome-maskable-1024x1024.png"))
        #expect(manifestContents.contains("\"sizes\": \"1024x1024\""))

        let maskable1024Bitmap = try #require(NSBitmapImageRep(data: Data(contentsOf: maskable1024URL)))
        let appleTouch152Bitmap = try #require(NSBitmapImageRep(data: Data(contentsOf: appleTouch152URL)))
        let appleTouch167Bitmap = try #require(NSBitmapImageRep(data: Data(contentsOf: appleTouch167URL)))
        let appleTouch180Bitmap = try #require(NSBitmapImageRep(data: Data(contentsOf: appleTouch180URL)))
        #expect(maskable1024Bitmap.pixelsWide == 1024)
        #expect(maskable1024Bitmap.pixelsHigh == 1024)
        #expect(appleTouch152Bitmap.pixelsWide == 152)
        #expect(appleTouch152Bitmap.pixelsHigh == 152)
        #expect(appleTouch167Bitmap.pixelsWide == 167)
        #expect(appleTouch167Bitmap.pixelsHigh == 167)
        #expect(appleTouch180Bitmap.pixelsWide == 180)
        #expect(appleTouch180Bitmap.pixelsHigh == 180)

        let exportedFilenames = Set(
            (FileManager.default.enumerator(
                at: exportRoot.appendingPathComponent("02 Web & Social"),
                includingPropertiesForKeys: nil
            )?.compactMap { ($0 as? URL)?.lastPathComponent }) ?? []
        )
        let referencePattern = "(?:href|content|src)=\"/([^\"]+)\""
        let referenceRegex = try NSRegularExpression(pattern: referencePattern)
        let referenceText = snippetContents + "\n" + manifestContents
        let referencedFilenames = referenceRegex.matches(
            in: referenceText,
            range: NSRange(location: 0, length: referenceText.utf16.count)
        ).compactMap { match -> String? in
            guard let range = Range(match.range(at: 1), in: referenceText) else {
                return nil
            }
            return String(referenceText[range])
        }
        #expect(referencedFilenames.allSatisfy(exportedFilenames.contains))
    }

    @Test func englishAssetExporterWritesEnglishHierarchyEndToEnd() throws {
        let exportRoot = try temporaryDirectory(named: "english-svg-export")
        let sourceURL = try temporarySVGURL(
            named: "english-integration-source",
            contents: """
            <svg viewBox="0 0 20 10" xmlns="http://www.w3.org/2000/svg">
              <path fill="#000000" d="M0 0h20v10H0z"/>
            </svg>
            """
        )
        defer {
            try? FileManager.default.removeItem(at: exportRoot)
            try? FileManager.default.removeItem(at: sourceURL)
        }

        let sourceSVG = SourceSVG(url: sourceURL, assetRole: .horizontal)
        let variant = Variant(
            svgID: sourceSVG.id,
            foregroundColor: .init(hex: "#16708C", name: "Dark Teal"),
            backgroundColor: .init(hex: "#CCEAF1", name: "Light Blue"),
            backgroundIsTransparent: false
        )
        let exporter = AssetExporter(
            clientName: "Acme",
            lockForegroundColors: false,
            wordmarkNamingStyle: .generic,
            exportLanguage: .english,
            singleLogoPackage: true
        )

        exporter.exportSVG(
            svg: sourceSVG,
            variant: variant,
            exportRoot: exportRoot,
            clearSpaceRatio: 0
        )

        let expectedPath = exportRoot
            .appendingPathComponent("01 Logo/01 Digital (RGB)/03 SVG/02 Without Clear Space/02 With Background")
            .appendingPathComponent("acme_logo_dark_teal_on_light_blue_no_clearspace_rgb.svg")
        #expect(FileManager.default.fileExists(atPath: expectedPath.path))
        #expect(!expectedPath.path.contains("01 Logo & Icon"))
    }
    
    @Test func pngExportProducesFileWhenInkscapeIsAvailable() throws {
        guard InkscapeTool.findExecutable() != nil else {
            return
        }
        
        let exportRoot = try temporaryDirectory(named: "png-export-session")
        let sourceURL = try temporarySVGURL(
            named: "png-source",
            contents: """
            <svg viewBox="0 0 24 24" xmlns="http://www.w3.org/2000/svg">
              <circle cx="12" cy="12" r="10" fill="#000000"/>
            </svg>
            """
        )
        defer {
            try? FileManager.default.removeItem(at: exportRoot)
            try? FileManager.default.removeItem(at: sourceURL)
        }
        
        let sourceSVG = SourceSVG(url: sourceURL, assetRole: .icon)
        let variant = Variant(
            svgID: sourceSVG.id,
            foregroundColor: .init(hex: "#123456", name: "Brand"),
            backgroundColor: .init(hex: "#FFFFFF", name: "White"),
            backgroundIsTransparent: false
        )
        let exporter = AssetExporter(clientName: "Sample Studio", lockForegroundColors: false)
        
        exporter.exportPNG(
            svg: sourceSVG,
            variant: variant,
            exportRoot: exportRoot,
            resolution: .res1000,
            clearSpaceRatio: 0
        )
        
        let path = ExportPathBuilder.pngPath(
            for: sourceSVG,
            variant: variant,
            root: exportRoot,
            clientName: "Sample Studio",
            resolution: .res1000,
            clearSpaceRatio: 0
        )
        
        #expect(FileManager.default.fileExists(atPath: path.0.appendingPathComponent(path.1).path))
    }

    @Test func webExportSessionProducesPatternCoverPhotosWhenPatternsAreLoaded() throws {
        guard InkscapeTool.findExecutable() != nil else {
            return
        }

        let exportRoot = try temporaryDirectory(named: "pattern-cover-web-export")
        let iconURL = try temporarySVGURL(
            named: "cover-icon",
            contents: """
            <svg viewBox="0 0 24 24" xmlns="http://www.w3.org/2000/svg">
              <circle cx="12" cy="12" r="10" fill="#000000"/>
            </svg>
            """
        )
        let patternURLs = try [
            temporarySVGURL(
                named: "cover-pattern-1",
                contents: """
                <svg viewBox="0 0 120 120" xmlns="http://www.w3.org/2000/svg">
                  <path d="M10 110 C35 50 85 50 110 10" fill="none" stroke="#636B2F" stroke-width="10" stroke-linecap="round"/>
                </svg>
                """
            ),
            temporarySVGURL(
                named: "cover-pattern-2",
                contents: """
                <svg viewBox="0 0 120 120" xmlns="http://www.w3.org/2000/svg">
                  <path d="M20 110 C30 60 90 60 100 10" fill="none" stroke="#C06225" stroke-width="10" stroke-linecap="round"/>
                </svg>
                """
            ),
            temporarySVGURL(
                named: "cover-pattern-3",
                contents: """
                <svg viewBox="0 0 120 120" xmlns="http://www.w3.org/2000/svg">
                  <path d="M10 90 C40 10 80 10 110 90" fill="none" stroke="#6B3521" stroke-width="10" stroke-linecap="round"/>
                </svg>
                """
            ),
            temporarySVGURL(
                named: "cover-pattern-4",
                contents: """
                <svg viewBox="0 0 120 120" xmlns="http://www.w3.org/2000/svg">
                  <path d="M10 100 C45 35 75 35 110 100" fill="none" stroke="#8FB4B0" stroke-width="10" stroke-linecap="round"/>
                </svg>
                """
            )
        ]
        defer {
            try? FileManager.default.removeItem(at: exportRoot)
            try? FileManager.default.removeItem(at: iconURL)
            patternURLs.forEach { try? FileManager.default.removeItem(at: $0) }
        }

        let sourceSVGs = [
            SourceSVG(url: iconURL, assetRole: .icon),
            SourceSVG(url: patternURLs[0], assetRole: .pattern1),
            SourceSVG(url: patternURLs[1], assetRole: .pattern2),
            SourceSVG(url: patternURLs[2], assetRole: .pattern3),
            SourceSVG(url: patternURLs[3], assetRole: .pattern4)
        ]
        let colorVariants = [
            ColorVariant(
                name: "Carbon Deep auf Primrose Sand",
                foregroundColor: "#0F1A1B",
                backgroundColor: "#FFF2D0",
                backgroundIsTransparent: false,
                foregroundColorName: "Carbon Deep"
            ),
            ColorVariant(
                name: "Primrose Sand auf Carbon Deep",
                foregroundColor: "#FFF2D0",
                backgroundColor: "#0F1A1B",
                backgroundIsTransparent: false,
                foregroundColorName: "Primrose Sand"
            )
        ]
        var exportOptions = ExportOptions()
        exportOptions.selectedFormats = []
        exportOptions.selectedResolutions = [.res1000]
        exportOptions.includeWebAndSocialAssets = true

        let plan = ExportPlanner.buildPlan(
            sourceSVGs: sourceSVGs,
            colorVariants: colorVariants,
            exportOptions: exportOptions,
            paddingRatio: 0,
            exportRoot: exportRoot
        )

        let logs = TestLogStore()
        let exporter = AssetExporter(
            clientName: "Harbour Yoga",
            lockForegroundColors: false,
            bundleResourcePath: nil,
            logger: { logs.append($0) }
        )

        let processedCount = ExportSessionRunner.run(
            plan: plan,
            exporter: exporter,
            logger: { logs.append($0) },
            progress: { _ in }
        )

        #expect(plan.jobs.isEmpty)
        #expect(plan.webJobs.count == 29)
        #expect(processedCount == 29)

        let facebookURL = exportRoot
            .appendingPathComponent("02 Web & Social/06 Cover Photos")
            .appendingPathComponent("facebook_cover_851x315.png")
        let facebookMasterURL = exportRoot
            .appendingPathComponent("02 Web & Social/06 Cover Photos")
            .appendingPathComponent("facebook_cover_master_4x_3404x1260.png")
        let linkedInProfileURL = exportRoot
            .appendingPathComponent("02 Web & Social/06 Cover Photos")
            .appendingPathComponent("linkedin_profile_cover_1584x396.png")
        let linkedInProfileMasterURL = exportRoot
            .appendingPathComponent("02 Web & Social/06 Cover Photos")
            .appendingPathComponent("linkedin_profile_cover_master_2x_3168x792.png")
        let linkedInPageURL = exportRoot
            .appendingPathComponent("02 Web & Social/06 Cover Photos")
            .appendingPathComponent("linkedin_page_cover_4200x700.png")
        let linkedInPageMasterURL = exportRoot
            .appendingPathComponent("02 Web & Social/06 Cover Photos")
            .appendingPathComponent("linkedin_page_cover_master_2x_8400x1400.png")

        #expect(FileManager.default.fileExists(atPath: facebookURL.path))
        #expect(FileManager.default.fileExists(atPath: facebookMasterURL.path))
        #expect(FileManager.default.fileExists(atPath: linkedInProfileURL.path))
        #expect(FileManager.default.fileExists(atPath: linkedInProfileMasterURL.path))
        #expect(FileManager.default.fileExists(atPath: linkedInPageURL.path))
        #expect(FileManager.default.fileExists(atPath: linkedInPageMasterURL.path))

        let facebookBitmap = try #require(NSBitmapImageRep(data: Data(contentsOf: facebookURL)))
        let facebookMasterBitmap = try #require(NSBitmapImageRep(data: Data(contentsOf: facebookMasterURL)))
        let linkedInProfileBitmap = try #require(NSBitmapImageRep(data: Data(contentsOf: linkedInProfileURL)))
        let linkedInProfileMasterBitmap = try #require(NSBitmapImageRep(data: Data(contentsOf: linkedInProfileMasterURL)))
        let linkedInPageBitmap = try #require(NSBitmapImageRep(data: Data(contentsOf: linkedInPageURL)))
        let linkedInPageMasterBitmap = try #require(NSBitmapImageRep(data: Data(contentsOf: linkedInPageMasterURL)))

        #expect(facebookBitmap.pixelsWide == 851)
        #expect(facebookBitmap.pixelsHigh == 315)
        #expect(facebookMasterBitmap.pixelsWide == 3404)
        #expect(facebookMasterBitmap.pixelsHigh == 1260)
        #expect(linkedInProfileBitmap.pixelsWide == 1584)
        #expect(linkedInProfileBitmap.pixelsHigh == 396)
        #expect(linkedInProfileMasterBitmap.pixelsWide == 3168)
        #expect(linkedInProfileMasterBitmap.pixelsHigh == 792)
        #expect(linkedInPageBitmap.pixelsWide == 4200)
        #expect(linkedInPageBitmap.pixelsHigh == 700)
        #expect(linkedInPageMasterBitmap.pixelsWide == 8400)
        #expect(linkedInPageMasterBitmap.pixelsHigh == 1400)
    }

    @Test func solidPNGNoClearSpaceTrimsIntrinsicBottomSlack() throws {
        guard InkscapeTool.findExecutable() != nil else {
            return
        }

        let exportRoot = try temporaryDirectory(named: "png-trim-export-session")
        let sourceURL = try temporarySVGURL(
            named: "png-trim-source",
            contents: """
            <svg viewBox="0 0 20 20" xmlns="http://www.w3.org/2000/svg">
              <rect width="20" height="10" fill="#000000"/>
            </svg>
            """
        )
        defer {
            try? FileManager.default.removeItem(at: exportRoot)
            try? FileManager.default.removeItem(at: sourceURL)
        }

        let sourceSVG = SourceSVG(url: sourceURL, assetRole: .horizontal)
        let variant = Variant(
            svgID: sourceSVG.id,
            foregroundColor: .init(hex: "#FFFFFF", name: "White"),
            backgroundColor: .init(hex: "#000000", name: "Black"),
            backgroundIsTransparent: false
        )

        AssetExporter(
            clientName: "Sample Studio",
            lockForegroundColors: false
        ).exportPNG(
            svg: sourceSVG,
            variant: variant,
            exportRoot: exportRoot,
            resolution: .res1000,
            clearSpaceRatio: 0
        )

        let path = ExportPathBuilder.pngPath(
            for: sourceSVG,
            variant: variant,
            root: exportRoot,
            clientName: "Sample Studio",
            resolution: .res1000,
            clearSpaceRatio: 0
        )
        let outputURL = path.0.appendingPathComponent(path.1)

        guard let image = NSImage(contentsOf: outputURL),
              let analysis = nonBackgroundBounds(in: image, backgroundColor: NSColor(hex: "#000000")) else {
            Issue.record("Failed to inspect exported solid PNG bounds.")
            return
        }

        let bottomMargin = analysis.bounds.minY
        let topMargin = analysis.pixelHeight - analysis.bounds.maxY - 1

        #expect(max(analysis.pixelWidth, analysis.pixelHeight) == 1000)
        #expect(abs(topMargin - bottomMargin) <= 4)
        #expect(bottomMargin <= 4)
    }

    @Test func fixtureHorizontalNoClearSpaceJPGDoesNotLeaveBottomSlack() throws {
        guard InkscapeTool.findExecutable() != nil else {
            return
        }

        let exportRoot = try temporaryDirectory(named: "fixture-horizontal-no-clearspace")
        defer { try? FileManager.default.removeItem(at: exportRoot) }

        let sourceURL = try fixtureURL(named: "Sample Horizontal.svg")
        let sourceSVG = SourceSVG(url: sourceURL, assetRole: .horizontal)
        let variant = Variant(
            svgID: sourceSVG.id,
            foregroundColor: .init(hex: "#F2EFE6", name: "Cream"),
            backgroundColor: .init(hex: "#1B1B1F", name: "Ink"),
            backgroundIsTransparent: false
        )

        AssetExporter(
            clientName: "Sample Studio",
            lockForegroundColors: false
        ).exportJPG(
            svg: sourceSVG,
            variant: variant,
            exportRoot: exportRoot,
            resolution: .res1000,
            clearSpaceRatio: 0
        )

        let path = ExportPathBuilder.jpgPath(
            for: sourceSVG,
            variant: variant,
            root: exportRoot,
            clientName: "Sample Studio",
            resolution: .res1000,
            clearSpaceRatio: 0
        )
        let outputURL = path.0.appendingPathComponent(path.1)

        guard let image = NSImage(contentsOf: outputURL),
              let analysis = nonBackgroundBounds(in: image, backgroundColor: NSColor(hex: "#1B1B1F")) else {
            Issue.record("Failed to inspect exported horizontal no-clearspace JPG bounds.")
            return
        }

        let bottomMargin = analysis.bounds.minY
        #expect(max(analysis.pixelWidth, analysis.pixelHeight) == 1000)
        #expect(bottomMargin <= 6)
    }

    @Test func fixtureHorizontalRes2000JPGExportsUseRequestedPixelsAndStayVisible() throws {
        guard InkscapeTool.findExecutable() != nil else {
            return
        }

        let exportRoot = try temporaryDirectory(named: "fixture-horizontal-res2000-jpg")
        defer { try? FileManager.default.removeItem(at: exportRoot) }

        let sourceURL = try fixtureURL(named: "Sample Horizontal.svg")
        let sourceSVG = SourceSVG(url: sourceURL, assetRole: .horizontal)
        let variant = Variant(
            svgID: sourceSVG.id,
            foregroundColor: .init(hex: "#F2EFE6", name: "Cream"),
            backgroundColor: .init(hex: "#1B1B1F", name: "Ink"),
            backgroundIsTransparent: false
        )

        let exporter = AssetExporter(
            clientName: "Sample Studio",
            lockForegroundColors: false
        )

        exporter.exportJPG(
            svg: sourceSVG,
            variant: variant,
            exportRoot: exportRoot,
            resolution: .res2000,
            clearSpaceRatio: 0
        )

        let noClearPath = ExportPathBuilder.jpgPath(
            for: sourceSVG,
            variant: variant,
            root: exportRoot,
            clientName: "Sample Studio",
            resolution: .res2000,
            clearSpaceRatio: 0
        )
        let noClearURL = noClearPath.0.appendingPathComponent(noClearPath.1)

        guard let noClearImage = NSImage(contentsOf: noClearURL),
              let noClearAnalysis = nonBackgroundBounds(in: noClearImage, backgroundColor: NSColor(hex: "#1B1B1F")) else {
            Issue.record("Failed to inspect exported horizontal res2000 no-clearspace JPG bounds.")
            return
        }

        let noClearBottomMargin = noClearAnalysis.bounds.minY
        #expect(max(noClearAnalysis.pixelWidth, noClearAnalysis.pixelHeight) == 2000)
        #expect(noClearAnalysis.pixelWidth == 2000)
        #expect(noClearAnalysis.bounds.width > 1900)
        #expect(noClearAnalysis.bounds.height > 200)
        #expect(noClearBottomMargin <= 8)

        exporter.exportPNG(
            svg: sourceSVG,
            variant: variant,
            exportRoot: exportRoot,
            resolution: .res2000,
            clearSpaceRatio: 0.1
        )
        exporter.exportJPG(
            svg: sourceSVG,
            variant: variant,
            exportRoot: exportRoot,
            resolution: .res2000,
            clearSpaceRatio: 0.1
        )

        let clearPath = ExportPathBuilder.jpgPath(
            for: sourceSVG,
            variant: variant,
            root: exportRoot,
            clientName: "Sample Studio",
            resolution: .res2000,
            clearSpaceRatio: 0.1
        )
        let clearURL = clearPath.0.appendingPathComponent(clearPath.1)

        guard let clearImage = NSImage(contentsOf: clearURL),
              let clearAnalysis = nonBackgroundBounds(in: clearImage, backgroundColor: NSColor(hex: "#1B1B1F")) else {
            Issue.record("Failed to inspect exported horizontal res2000 clearspace JPG bounds.")
            return
        }

        let clearTopMargin = clearAnalysis.pixelHeight - clearAnalysis.bounds.maxY - 1
        let clearBottomMargin = clearAnalysis.bounds.minY

        #expect(max(clearAnalysis.pixelWidth, clearAnalysis.pixelHeight) == 2000)
        #expect(clearAnalysis.pixelWidth == 2000)
        #expect(clearAnalysis.bounds.width > 1500)
        #expect(clearAnalysis.bounds.height > 150)
        #expect(clearTopMargin >= 10)
        #expect(abs(clearTopMargin - clearBottomMargin) <= 1)
    }

    @Test func fixtureHorizontalClearspacePNGRetainsVisibleTopMargin() throws {
        guard InkscapeTool.findExecutable() != nil else {
            return
        }

        let exportRoot = try temporaryDirectory(named: "fixture-horizontal-clearspace-png")
        defer { try? FileManager.default.removeItem(at: exportRoot) }

        let sourceURL = try fixtureURL(named: "Sample Horizontal.svg")
        let sourceSVG = SourceSVG(url: sourceURL, assetRole: .horizontal)
        let variant = Variant(
            svgID: sourceSVG.id,
            foregroundColor: .init(hex: "#000000", name: "Black"),
            backgroundColor: .init(hex: "#FFFFFF", name: "White"),
            backgroundIsTransparent: false
        )

        AssetExporter(
            clientName: "Sample Studio",
            lockForegroundColors: false
        ).exportPNG(
            svg: sourceSVG,
            variant: variant,
            exportRoot: exportRoot,
            resolution: .res1000,
            clearSpaceRatio: 0.1
        )

        let path = ExportPathBuilder.pngPath(
            for: sourceSVG,
            variant: variant,
            root: exportRoot,
            clientName: "Sample Studio",
            resolution: .res1000,
            clearSpaceRatio: 0.1
        )
        let outputURL = path.0.appendingPathComponent(path.1)

        guard let image = NSImage(contentsOf: outputURL),
              let analysis = nonBackgroundBounds(in: image, backgroundColor: NSColor(hex: "#FFFFFF")) else {
            Issue.record("Failed to inspect exported horizontal clearspace PNG bounds.")
            return
        }

        let topMargin = analysis.pixelHeight - analysis.bounds.maxY - 1
        let bottomMargin = analysis.bounds.minY

        #expect(max(analysis.pixelWidth, analysis.pixelHeight) == 1000)
        // Clear space is 10% of the logo height, the same above and below.
        let logoHeight = analysis.bounds.height
        #expect(abs(topMargin - (logoHeight * 0.1)) <= 2)
        #expect(abs(bottomMargin - (logoHeight * 0.1)) <= 2)
        #expect(abs(topMargin - bottomMargin) <= 1)
    }

    @Test func fixtureSVGExportAcrossAssetRolesProducesExpectedOutputs() throws {
        let exportRoot = try temporaryDirectory(named: "fixture-svg-export-session")
        defer { try? FileManager.default.removeItem(at: exportRoot) }

        let sourceSVGs = try fixtureSourceSVGs()
        let colorVariants = [creamOnInkVariant()]
        var exportOptions = ExportOptions()
        exportOptions.selectedFormats = [.svg]
        exportOptions.selectedResolutions = [.res1000]
        exportOptions.includeWebAndSocialAssets = false

        let plan = ExportPlanner.buildPlan(
            sourceSVGs: sourceSVGs,
            colorVariants: colorVariants,
            exportOptions: exportOptions,
            paddingRatio: 0.1,
            exportRoot: exportRoot
        )

        let logs = TestLogStore()
        let exporter = AssetExporter(
            clientName: "Sample Studio",
            lockForegroundColors: false,
            bundleResourcePath: nil,
            logger: { logs.append($0) }
        )

        let processedCount = ExportSessionRunner.run(
            plan: plan,
            exporter: exporter,
            logger: { logs.append($0) },
            progress: { _ in }
        )
        let recordedLogs = logs.snapshot()

        let expectedCounts = Dictionary(grouping: plan.jobs, by: \.format).mapValues { $0.count }
        let exportedSVGs = try exportedFiles(in: exportRoot, withExtension: "svg")

        #expect(processedCount == plan.jobCount)
        #expect(exportedSVGs.count == (expectedCounts[.svg] ?? 0))
        #expect(recordedLogs.contains { $0.contains("No explicit source colors found; applied direct foreground fill override") })

        let horizontalSVG = sourceSVGs.first { $0.assetRole == .horizontal }!
        let iconSVG = sourceSVGs.first { $0.assetRole == .icon }!
        let verticalSVG = sourceSVGs.first { $0.assetRole == .vertical }!

        let solidCreamVariant = Variant(
            svgID: horizontalSVG.id,
            foregroundColor: .init(hex: "#F2EFE6", name: "Cream"),
            backgroundColor: .init(hex: "#1B1B1F", name: "Ink"),
            backgroundIsTransparent: false
        )
        let solidWhiteVariant = Variant(
            svgID: iconSVG.id,
            foregroundColor: .init(hex: "#FFFFFF", name: "White"),
            backgroundColor: .init(hex: "#000000", name: "Black"),
            backgroundIsTransparent: false
        )
        let transparentBlackVariant = Variant(
            svgID: verticalSVG.id,
            foregroundColor: .init(hex: "#000000", name: "Black"),
            backgroundColor: nil,
            backgroundIsTransparent: true
        )

        let horizontalPath = ExportPathBuilder.svgPath(
            for: horizontalSVG,
            variant: solidCreamVariant,
            root: exportRoot,
            clientName: "Sample Studio",
            clearSpaceRatio: 0.1
        )
        let iconPath = ExportPathBuilder.svgPath(
            for: iconSVG,
            variant: solidWhiteVariant,
            root: exportRoot,
            clientName: "Sample Studio",
            clearSpaceRatio: 0
        )
        let verticalPath = ExportPathBuilder.svgPath(
            for: verticalSVG,
            variant: transparentBlackVariant,
            root: exportRoot,
            clientName: "Sample Studio",
            clearSpaceRatio: 0
        )

        let horizontalURL = horizontalPath.0.appendingPathComponent(horizontalPath.1)
        let iconURL = iconPath.0.appendingPathComponent(iconPath.1)
        let verticalURL = verticalPath.0.appendingPathComponent(verticalPath.1)

        #expect(FileManager.default.fileExists(atPath: horizontalURL.path))
        #expect(FileManager.default.fileExists(atPath: iconURL.path))
        #expect(FileManager.default.fileExists(atPath: verticalURL.path))

        let horizontalContents = try String(contentsOf: horizontalURL, encoding: .utf8)
        let iconContents = try String(contentsOf: iconURL, encoding: .utf8)
        let verticalContents = try String(contentsOf: verticalURL, encoding: .utf8)

        #expect(horizontalContents.contains("fill=\"#F2EFE6\""))
        #expect(horizontalContents.contains("fill=\"#1B1B1F\""))
        #expect(iconContents.contains("fill=\"#FFFFFF\""))
        #expect(iconContents.contains("fill=\"#000000\""))
        #expect(verticalContents.contains("fill=\"#000000\""))
        #expect(!verticalContents.contains("<rect width=\"594.34\" height=\"259.46\""))
    }

    @Test func fixtureFullFormatExportProducesReadablePackageAndReusesPNGForJPG() throws {
        guard InkscapeTool.findExecutable() != nil else {
            return
        }

        guard GhostscriptTool.testExecutable(bundleResourcePath: nil) else {
            return
        }

        let exportRoot = try temporaryDirectory(named: "fixture-full-export-session")
        defer { try? FileManager.default.removeItem(at: exportRoot) }

        let horizontalFixtureURL = try fixtureURL(named: "Sample Horizontal.svg")
        let sourceSVG = SourceSVG(url: horizontalFixtureURL, assetRole: .horizontal)
        let colorVariants = [creamOnInkVariant()]
        var exportOptions = ExportOptions()
        exportOptions.selectedFormats = [.png, .jpg, .svg, .pdf]
        exportOptions.selectedResolutions = [.res1000]
        exportOptions.includeWebAndSocialAssets = false

        let plan = ExportPlanner.buildPlan(
            sourceSVGs: [sourceSVG],
            colorVariants: colorVariants,
            exportOptions: exportOptions,
            paddingRatio: 0.1,
            exportRoot: exportRoot
        )

        let logs = TestLogStore()
        let exporter = AssetExporter(
            clientName: "Sample Studio",
            lockForegroundColors: false,
            bundleResourcePath: nil,
            logger: { logs.append($0) }
        )

        let processedCount = ExportSessionRunner.run(
            plan: plan,
            exporter: exporter,
            logger: { logs.append($0) },
            progress: { _ in }
        )
        let recordedLogs = logs.snapshot()

        let expectedCounts = Dictionary(grouping: plan.jobs, by: \.format).mapValues { $0.count }
        let exportedSVGs = try exportedFiles(in: exportRoot, withExtension: "svg")
        let exportedPNGs = try exportedFiles(in: exportRoot, withExtension: "png")
        let exportedJPGs = try exportedFiles(in: exportRoot, withExtension: "jpg")
        let exportedPDFs = try exportedFiles(in: exportRoot, withExtension: "pdf")

        #expect(processedCount == plan.jobCount)
        #expect(exportedSVGs.count == (expectedCounts[.svg] ?? 0))
        #expect(exportedPNGs.count == (expectedCounts[.png] ?? 0))
        #expect(exportedJPGs.count == (expectedCounts[.jpg] ?? 0))
        #expect(exportedPDFs.count == (expectedCounts[.pdf] ?? 0))
        #expect(recordedLogs.contains { $0.contains("Exported JPG from PNG") })
        #expect(recordedLogs.contains { $0.contains("No explicit source colors found; applied direct foreground fill override") })

        let creamSolidVariant = Variant(
            svgID: sourceSVG.id,
            foregroundColor: .init(hex: "#F2EFE6", name: "Cream"),
            backgroundColor: .init(hex: "#1B1B1F", name: "Ink"),
            backgroundIsTransparent: false
        )
        let transparentVariant = Variant(
            svgID: sourceSVG.id,
            foregroundColor: .init(hex: "#F2EFE6", name: "Cream"),
            backgroundColor: nil,
            backgroundIsTransparent: true
        )

        let svgPath = ExportPathBuilder.svgPath(
            for: sourceSVG,
            variant: creamSolidVariant,
            root: exportRoot,
            clientName: "Sample Studio",
            clearSpaceRatio: 0.1
        )
        let pngPath = ExportPathBuilder.pngPath(
            for: sourceSVG,
            variant: transparentVariant,
            root: exportRoot,
            clientName: "Sample Studio",
            resolution: .res1000,
            clearSpaceRatio: 0
        )
        let jpgPath = ExportPathBuilder.jpgPath(
            for: sourceSVG,
            variant: creamSolidVariant,
            root: exportRoot,
            clientName: "Sample Studio",
            resolution: .res1000,
            clearSpaceRatio: 0.1
        )
        let pdfPath = ExportPathBuilder.pdfPath(
            for: sourceSVG,
            variant: creamSolidVariant,
            root: exportRoot,
            clientName: "Sample Studio",
            clearSpaceRatio: 0.1
        )

        let svgURL = svgPath.0.appendingPathComponent(svgPath.1)
        let pngURL = pngPath.0.appendingPathComponent(pngPath.1)
        let jpgURL = jpgPath.0.appendingPathComponent(jpgPath.1)
        let pdfURL = pdfPath.0.appendingPathComponent(pdfPath.1)

        #expect(FileManager.default.fileExists(atPath: svgURL.path))
        #expect(FileManager.default.fileExists(atPath: pngURL.path))
        #expect(FileManager.default.fileExists(atPath: jpgURL.path))
        #expect(FileManager.default.fileExists(atPath: pdfURL.path))
        #expect(PDFExportValidator.isReadable(pdfURL))

        let svgContents = try String(contentsOf: svgURL, encoding: .utf8)
        #expect(svgContents.contains("fill=\"#F2EFE6\""))
        #expect(svgContents.contains("fill=\"#1B1B1F\""))
    }

    @Test func appProcessScenarioLaunchesFullAppAndExportsPackage() throws {
        guard InkscapeTool.findExecutable() != nil else {
            return
        }

        let exportRoot = try temporaryDirectory(named: "app-process-export-session")
        let completionMarkerURL = exportRoot.appendingPathComponent("completion.json")
        defer { try? FileManager.default.removeItem(at: exportRoot) }

        let appBundleURL = try hostApplicationBundleURL()
        let appExecutableURL = appBundleURL
            .appendingPathComponent("Contents/MacOS", isDirectory: true)
            .appendingPathComponent("LogoExporterProMax")
        let horizontalFixtureURL = try fixtureURL(named: "Sample Horizontal.svg")

        let scenarioJSON = try encodedAppProcessScenarioJSON(
            sourceSVGPath: horizontalFixtureURL.path,
            exportFolderPath: exportRoot.path,
            completionMarkerPath: completionMarkerURL.path
        )

        let outputPipe = Pipe()
        let errorPipe = Pipe()
        let process = Process()
        process.executableURL = appExecutableURL
        process.environment = appProcessEnvironment(scenarioJSON: scenarioJSON)
        process.standardOutput = outputPipe
        process.standardError = errorPipe

        try process.run()
        defer {
            if process.isRunning {
                process.terminate()
                process.waitUntilExit()
            }
        }

        let completion = try waitForCompletionMarker(
            at: completionMarkerURL,
            process: process,
            timeout: 180,
            outputPipe: outputPipe,
            errorPipe: errorPipe
        )

        let svgFilename = "sample_studio_logo_cream_auf_ink_clearspace_rgb.svg"
        let jpgFilename = "sample_studio_logo_cream_auf_ink_clearspace_1000px_rgb.jpg"
        let pngFilename = "sample_studio_logo_cream_auf_transparent_no_clearspace_1000px_rgb.png"
        let ogFilename = "og_image_dark-mode_1200x630.png"

        guard let svgURL = waitForExportedFile(
            named: svgFilename,
            in: exportRoot,
            timeout: 10
        ) else {
            Issue.record("Missing expected SVG export: \(svgFilename)")
            return
        }

        guard let jpgURL = waitForExportedFile(
            named: jpgFilename,
            in: exportRoot,
            timeout: 10
        ) else {
            Issue.record("Missing expected JPG export: \(jpgFilename)")
            return
        }

        guard let pngURL = waitForExportedFile(
            named: pngFilename,
            in: exportRoot,
            timeout: 10
        ) else {
            Issue.record("Missing expected PNG export: \(pngFilename)")
            return
        }

        guard let ogURL = waitForExportedFile(
            named: ogFilename,
            in: exportRoot,
            timeout: 10
        ) else {
            Issue.record("Missing expected web OG export: \(ogFilename)")
            return
        }

        if process.isRunning {
            let exitDeadline = Date().addingTimeInterval(10)
            while process.isRunning && Date() < exitDeadline {
                RunLoop.current.run(until: Date().addingTimeInterval(0.2))
            }
        }
        if process.isRunning {
            process.terminate()
        }
        process.waitUntilExit()

        #expect(process.terminationStatus == 0 || process.terminationStatus == 15)
        #expect(completion.processedCount == 53)
        #expect(completion.totalFiles == 53)
        #expect(completion.log.contains { $0.contains("Preparing export of 53 files") })
        #expect(completion.log.contains { $0.contains("Export completed! Processed 53 files") })
        #expect(completion.log.contains { $0.contains("Exported JPG from PNG") })

        #expect(FileManager.default.fileExists(atPath: svgURL.path))
        #expect(FileManager.default.fileExists(atPath: jpgURL.path))
        #expect(FileManager.default.fileExists(atPath: pngURL.path))
        #expect(FileManager.default.fileExists(atPath: ogURL.path))
        #expect(svgURL.path.contains("/03 SVG/01 Mit Mindestfreiraum/02 Mit Hintergrund/"))
        #expect(jpgURL.path.contains("/01 JPG/01 Mit Mindestfreiraum/"))
        #expect(pngURL.path.contains("/02 PNG/02 Ohne Freiraum/01 Transparenter Hintergrund/"))
        #expect(ogURL.path.contains("/02 Web & Social/04 Open Graph/"))

        let svgContents = try String(contentsOf: svgURL, encoding: .utf8)
        #expect(svgContents.contains("fill=\"#F2EFE6\""))
        #expect(svgContents.contains("fill=\"#1B1B1F\""))
    }
    
    private func temporarySVGURL(named name: String, contents: String) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(name)-\(UUID().uuidString).svg")
        try Data(contents.utf8).write(to: url)
        return url
    }
    
    private func temporaryDirectory(named name: String) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(name)-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func workspaceRootURL() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private func fixtureURL(named name: String) throws -> URL {
        let url = workspaceRootURL()
            .appendingPathComponent("Fixtures", isDirectory: true)
            .appendingPathComponent(name)

        guard FileManager.default.fileExists(atPath: url.path) else {
            throw CocoaError(.fileNoSuchFile)
        }

        return url
    }

    private func fixtureSourceSVGs() throws -> [SourceSVG] {
        [
            SourceSVG(url: try fixtureURL(named: "Sample Icon.svg"), assetRole: .icon),
            SourceSVG(url: try fixtureURL(named: "Sample Horizontal.svg"), assetRole: .horizontal),
            SourceSVG(url: try fixtureURL(named: "Sample Vertical.svg"), assetRole: .vertical)
        ]
    }

    private func creamOnInkVariant() -> ColorVariant {
        ColorVariant(
            name: "Cream auf Ink",
            foregroundColor: "#F2EFE6",
            backgroundColor: "#1B1B1F",
            backgroundIsTransparent: false,
            foregroundColorName: "Cream"
        )
    }

    private func hostApplicationBundleURL() throws -> URL {
        let mainBundleURL = Bundle.main.bundleURL
        if mainBundleURL.pathExtension == "app" {
            return mainBundleURL
        }

        if let appBundleURL = Bundle.allBundles.first(where: { $0.bundleURL.pathExtension == "app" })?.bundleURL {
            return appBundleURL
        }

        throw CocoaError(.fileNoSuchFile)
    }

    private func encodedAppProcessScenarioJSON(
        sourceSVGPath: String,
        exportFolderPath: String,
        completionMarkerPath: String
    ) throws -> String {
        let scenario = AppProcessLaunchScenario(
            clientName: "Sample Studio",
            currentStep: 4,
            lockSVGForegroundColors: false,
            selectedExportFolderPath: exportFolderPath,
            sourceSVGs: [
                AppProcessSeededSourceSVG(path: sourceSVGPath, assetRole: "horizontal")
            ],
            colorVariants: [
                AppProcessSeededColorVariant(
                    name: "Cream auf Ink",
                    foregroundColor: "#F2EFE6",
                    backgroundColor: "#1B1B1F",
                    backgroundIsTransparent: false,
                    foregroundColorName: "Cream"
                )
            ],
            exportOptions: AppProcessSeededExportOptions(
                selectedFormats: ["PNG", "JPG", "SVG"],
                selectedResolutions: ["1000px"]
            ),
            paddingRatio: 0.1,
            autoStartExport: true,
            exitAfterExport: true,
            completionMarkerPath: completionMarkerPath
        )

        let data = try JSONEncoder().encode(scenario)
        return String(decoding: data, as: UTF8.self)
    }

    private func appProcessEnvironment(scenarioJSON: String) -> [String: String] {
        let currentEnvironment = ProcessInfo.processInfo.environment
        var environment: [String: String] = [:]

        for key in ["HOME", "PATH", "TMPDIR", "SHELL"] {
            if let value = currentEnvironment[key] {
                environment[key] = value
            }
        }

        environment["LOGO_EXPORTER_PRO_MAX_UITEST_SCENARIO"] = scenarioJSON
        return environment
    }

    private func waitForCompletionMarker(
        at url: URL,
        process: Process,
        timeout: TimeInterval,
        outputPipe: Pipe,
        errorPipe: Pipe
    ) throws -> AppLaunchScenario.ExportCompletionMarker {
        let deadline = Date().addingTimeInterval(timeout)

        while Date() < deadline {
            if FileManager.default.fileExists(atPath: url.path) {
                let data = try Data(contentsOf: url)
                return try JSONDecoder().decode(AppLaunchScenario.ExportCompletionMarker.self, from: data)
            }

            if !process.isRunning {
                break
            }

            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }

        // Reading a pipe to its end blocks until the child exits, so stop the child first.
        if process.isRunning {
            process.terminate()
            process.waitUntilExit()
        }

        let stdout = String(
            decoding: outputPipe.fileHandleForReading.readDataToEndOfFile(),
            as: UTF8.self
        )
        let stderr = String(
            decoding: errorPipe.fileHandleForReading.readDataToEndOfFile(),
            as: UTF8.self
        )
        Issue.record(
            """
            Full-app export process did not write a completion marker within \(Int(timeout)) seconds.
            terminationStatus=\(process.terminationStatus)
            stdout=\(stdout)
            stderr=\(stderr)
            """
        )
        throw CocoaError(.fileReadNoSuchFile)
    }
    
    private func exportedFiles(in root: URL, withExtension pathExtension: String) throws -> [URL] {
        let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)
        let files = enumerator?.compactMap { $0 as? URL }.filter {
            $0.pathExtension.lowercased() == pathExtension.lowercased()
        } ?? []
        return files.sorted { $0.path < $1.path }
    }

    private func waitForFile(at url: URL, timeout: TimeInterval) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)

        while Date() < deadline {
            if FileManager.default.fileExists(atPath: url.path) {
                return true
            }

            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }

        return FileManager.default.fileExists(atPath: url.path)
    }

    private func waitForExportedFile(named filename: String, in root: URL, timeout: TimeInterval) -> URL? {
        let deadline = Date().addingTimeInterval(timeout)

        while Date() < deadline {
            if let exportedURL = try? exportedFile(in: root, named: filename) {
                return exportedURL
            }

            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }

        return try? exportedFile(in: root, named: filename)
    }

    private func exportedFile(in root: URL, named filename: String) throws -> URL? {
        let enumerator = FileManager.default.enumerator(
            at: root,
            includingPropertiesForKeys: nil
        )

        return enumerator?
            .compactMap { $0 as? URL }
            .first(where: { $0.lastPathComponent == filename })
    }

    private func nonBackgroundBounds(
        in image: NSImage,
        backgroundColor: NSColor
    ) -> (bounds: CGRect, pixelWidth: CGFloat, pixelHeight: CGFloat)? {
        guard let tiffData = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiffData) else {
            return nil
        }

        let width = bitmap.pixelsWide
        let height = bitmap.pixelsHigh
        let requestedBackground = backgroundColor.usingColorSpace(.deviceRGB) ?? backgroundColor
        // JPEG round-trips can shift the encoded color profile slightly. The
        // top-left corner is guaranteed background in these fixtures, so use
        // the decoded pixel when it is still recognizably the requested color.
        let decodedCorner = bitmap.colorAt(x: 0, y: 0)?.usingColorSpace(.deviceRGB)
        let cornerDistance = decodedCorner.map {
            abs($0.redComponent - requestedBackground.redComponent)
                + abs($0.greenComponent - requestedBackground.greenComponent)
                + abs($0.blueComponent - requestedBackground.blueComponent)
        } ?? .infinity
        let background = cornerDistance < 0.3
            ? decodedCorner ?? requestedBackground
            : requestedBackground

        var minX = width
        var minY = height
        var maxX = -1
        var maxY = -1

        for y in 0..<height {
            for x in 0..<width {
                guard let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB) else {
                    continue
                }

                let distance = abs(color.redComponent - background.redComponent)
                    + abs(color.greenComponent - background.greenComponent)
                    + abs(color.blueComponent - background.blueComponent)
                if distance < 0.03 {
                    continue
                }

                minX = min(minX, x)
                minY = min(minY, y)
                maxX = max(maxX, x)
                maxY = max(maxY, y)
            }
        }

        guard maxX >= minX, maxY >= minY else {
            return nil
        }

        return (
            bounds: CGRect(
                x: minX,
                y: minY,
                width: maxX - minX + 1,
                height: maxY - minY + 1
            ),
            pixelWidth: CGFloat(width),
            pixelHeight: CGFloat(height)
        )
    }
}

private final class TestLogStore: @unchecked Sendable {
    private let lock = NSLock()
    private var entries: [String] = []

    func append(_ entry: String) {
        lock.lock()
        entries.append(entry)
        lock.unlock()
    }

    func snapshot() -> [String] {
        lock.lock()
        defer { lock.unlock() }
        return entries
    }
}

private struct AppProcessLaunchScenario: Encodable {
    let clientName: String
    let currentStep: Int
    let lockSVGForegroundColors: Bool
    let selectedExportFolderPath: String
    let sourceSVGs: [AppProcessSeededSourceSVG]
    let colorVariants: [AppProcessSeededColorVariant]
    let exportOptions: AppProcessSeededExportOptions
    let paddingRatio: Double
    let autoStartExport: Bool
    let exitAfterExport: Bool
    let completionMarkerPath: String
}

private struct AppProcessSeededSourceSVG: Encodable {
    let path: String
    let assetRole: String
}

private struct AppProcessSeededColorVariant: Encodable {
    let name: String
    let foregroundColor: String
    let backgroundColor: String
    let backgroundIsTransparent: Bool
    let foregroundColorName: String?
}

private struct AppProcessSeededExportOptions: Encodable {
    let selectedFormats: [String]
    let selectedResolutions: [String]
}
