import AppKit
import Foundation

struct AssetExporter: Sendable {
    var clientName: String
    var lockForegroundColors: Bool
    var wordmarkNamingStyle: WordmarkNamingStyle = .specific
    var exportLanguage: ExportLanguage = .german
    var singleLogoPackage: Bool = false
    var bundleResourcePath: String?
    /// Hex → CMYK as the brand guide states it. Print PDFs use these values exactly.
    var brandCMYKByHex: [String: CMYKColor] = [:]
    var logger: @Sendable (String) -> Void = { _ in }
    
    func exportPNG(
        svg: SourceSVG,
        variant: Variant,
        exportRoot: URL,
        resolution: ExportResolution,
        clearSpaceRatio: Double
    ) {
        let (folder, filename) = ExportPathBuilder.pngPath(
            for: svg,
            variant: variant,
            root: exportRoot,
            clientName: clientName,
            resolution: resolution,
            clearSpaceRatio: clearSpaceRatio,
            language: exportLanguage,
            singleLogoPackage: singleLogoPackage,
            wordmarkNamingStyle: wordmarkNamingStyle
        )
        
        do {
            try Self.ensureDirectory(folder)
        } catch {
            log("Failed to create folder: \(folder.path)")
            return
        }
        
        let outputURL = folder.appendingPathComponent(filename)
        let svgDimensions = exportCanvasDimensions(for: svg.url, preferDrawingBounds: true)
        let layout = ExportCanvasLayout.make(
            svgDimensions: svgDimensions,
            targetResolution: Double(resolution.pixels),
            clearSpaceRatio: clearSpaceRatio
        )

        if clearSpaceRatio == 0,
           exportRasterFromDrawingBounds(
                svg: svg,
                variant: variant,
                outputURL: outputURL,
                targetPixelSize: layout.canvasSize,
                fileType: .png
           ) {
            log("Exported (Drawing): \(filename)")
            return
        }

        let didExportWithCanvas = exportPNGFromTrimmedLogo(
            svg: svg,
            variant: variant,
            outputURL: outputURL,
            canvasSize: layout.canvasSize,
            logoSize: layout.logoSize,
            padding: layout.clearSpace
        )

        if didExportWithCanvas {
            log("Exported (Canvas): \(filename)")
            return
        }

        if variant.backgroundIsTransparent {
            log("⚠️ Canvas transparent PNG failed for \(filename), trying Inkscape.")
        }
        
        let enhancedSVGURL = createEnhancedSVG(
            from: svg.url,
            variant: variant,
            logoSize: layout.logoSize,
            padding: layout.clearSpace
        )
        defer { removeTemporaryEnhancedSVGIfNeeded(enhancedSVGURL) }
        
        let didExportWithInkscape = InkscapeTool.exportPNG(
            svgURL: enhancedSVGURL,
            pngURL: outputURL,
            width: Int(layout.canvasSize.width),
            height: Int(layout.canvasSize.height)
        )
        
        if didExportWithInkscape {
            log("Exported (Inkscape): \(filename)")
        } else {
            log("❌ Failed to export PNG: \(filename) (Inkscape)")
        }
    }
    
    func exportPDF(
        svg: SourceSVG,
        variant: Variant,
        exportRoot: URL,
        clearSpaceRatio: Double
    ) {
        let (folder, filename) = ExportPathBuilder.pdfPath(
            for: svg,
            variant: variant,
            root: exportRoot,
            clientName: clientName,
            clearSpaceRatio: clearSpaceRatio,
            language: exportLanguage,
            singleLogoPackage: singleLogoPackage,
            wordmarkNamingStyle: wordmarkNamingStyle
        )
        
        do {
            try Self.ensureDirectory(folder)
        } catch {
            log("Failed to create PDF folder: \(folder.path)")
            return
        }
        
        let finalPDFURL = folder.appendingPathComponent(filename)
        let temporaryRGBPDFURL = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + "_rgb.pdf")
        defer { try? FileManager.default.removeItem(at: temporaryRGBPDFURL) }
        
        let svgDimensions = exportCanvasDimensions(for: svg.url, preferDrawingBounds: true)
        let layout = ExportCanvasLayout.make(
            svgDimensions: svgDimensions,
            targetResolution: 2000,
            clearSpaceRatio: clearSpaceRatio,
            snapToWholePixels: false
        )

        let enhancedSVGURL = createEnhancedSVG(
            from: svg.url,
            variant: variant,
            logoSize: layout.logoSize,
            padding: layout.clearSpace
        )
        defer { removeTemporaryEnhancedSVGIfNeeded(enhancedSVGURL) }

        if exportExactCMYKPDF(
            enhancedSVGURL: enhancedSVGURL,
            canvasSize: layout.canvasSize,
            finalPDFURL: finalPDFURL,
            filename: filename
        ) {
            return
        }

        log("⚠️ Exact CMYK export failed for \(filename), falling back to automatic conversion.")
        log("🎨 Creating RGB PDF: \(filename)")

        let didCreateRGBPDF = InkscapeTool.exportPDF(svgURL: enhancedSVGURL, pdfURL: temporaryRGBPDFURL)
        guard didCreateRGBPDF else {
            log("❌ Failed to create RGB PDF: \(filename)")
            return
        }
        
        log("🔄 Converting to CMYK with ICC profiles: \(filename)")
        let didConvertToCMYK = GhostscriptTool.convertPDFToCMYK(
            inputURL: temporaryRGBPDFURL,
            outputURL: finalPDFURL,
            bundleResourcePath: bundleResourcePath
        )
        
        if didConvertToCMYK {
            if PDFExportValidator.isReadable(finalPDFURL) {
                log("✅ Exported PDF after Ghostscript CMYK conversion: \(filename)")
            } else {
                log("❌ Failed to validate converted PDF: \(filename)")
            }
        } else {
            log("❌ Failed to convert to CMYK: \(filename)")
        }
    }
    
    /// Inkscape → EPS → brand colours written as exact CMYK → Ghostscript → PDF.
    private func exportExactCMYKPDF(
        enhancedSVGURL: URL,
        canvasSize: CGSize,
        finalPDFURL: URL,
        filename: String
    ) -> Bool {
        let temporaryDirectory = FileManager.default.temporaryDirectory
        let rgbEPSURL = temporaryDirectory.appendingPathComponent(UUID().uuidString + "_rgb.eps")
        let cmykEPSURL = temporaryDirectory.appendingPathComponent(UUID().uuidString + "_cmyk.eps")
        defer {
            try? FileManager.default.removeItem(at: rgbEPSURL)
            try? FileManager.default.removeItem(at: cmykEPSURL)
        }

        guard InkscapeTool.exportEPS(svgURL: enhancedSVGURL, epsURL: rgbEPSURL),
              let epsData = try? Data(contentsOf: rgbEPSURL),
              let epsString = String(data: epsData, encoding: .isoLatin1) else {
            return false
        }

        // SVG user units are CSS pixels; a PDF point is 0.75 of one.
        let pageSize = CGSize(width: canvasSize.width * 0.75, height: canvasSize.height * 0.75)
        let rewritten = PrintColorMapper.rewrite(
            eps: epsString,
            brandCMYKByHex: brandCMYKByHex,
            hiResBoundingBox: pageSize
        )

        guard let cmykData = rewritten.eps.data(using: .isoLatin1),
              (try? cmykData.write(to: cmykEPSURL)) != nil,
              GhostscriptTool.convertEPSToCMYKPDF(
                inputURL: cmykEPSURL,
                outputURL: finalPDFURL,
                bundleResourcePath: bundleResourcePath
              ),
              PDFExportValidator.isReadable(finalPDFURL) else {
            try? FileManager.default.removeItem(at: finalPDFURL)
            return false
        }

        if rewritten.unmappedHexes.isEmpty {
            log("✅ Exported PDF with exact CMYK values: \(filename)")
        } else {
            log("⚠️ Exported PDF: \(filename) – no brand CMYK value for \(rewritten.unmappedHexes.joined(separator: ", ")), converted automatically")
        }
        return true
    }

    func exportJPG(
        svg: SourceSVG,
        variant: Variant,
        exportRoot: URL,
        resolution: ExportResolution,
        clearSpaceRatio: Double
    ) {
        guard !variant.backgroundIsTransparent else {
            return
        }
        
        let (folder, filename) = ExportPathBuilder.jpgPath(
            for: svg,
            variant: variant,
            root: exportRoot,
            clientName: clientName,
            resolution: resolution,
            clearSpaceRatio: clearSpaceRatio,
            language: exportLanguage,
            singleLogoPackage: singleLogoPackage,
            wordmarkNamingStyle: wordmarkNamingStyle
        )
        
        do {
            try Self.ensureDirectory(folder)
        } catch {
            log("Failed to create folder: \(folder.path)")
            return
        }
        
        let outputURL = folder.appendingPathComponent(filename)
        let svgDimensions = exportCanvasDimensions(for: svg.url, preferDrawingBounds: true)
        let layout = ExportCanvasLayout.make(
            svgDimensions: svgDimensions,
            targetResolution: Double(resolution.pixels),
            clearSpaceRatio: clearSpaceRatio
        )

        if clearSpaceRatio == 0,
           exportRasterFromDrawingBounds(
                svg: svg,
                variant: variant,
                outputURL: outputURL,
                targetPixelSize: layout.canvasSize,
                fileType: .jpeg
           ) {
            log("Exported JPG (Drawing): \(filename)")
            return
        }

        let (pngFolder, pngFilename) = ExportPathBuilder.pngPath(
            for: svg,
            variant: variant,
            root: exportRoot,
            clientName: clientName,
            resolution: resolution,
            clearSpaceRatio: clearSpaceRatio,
            language: exportLanguage,
            singleLogoPackage: singleLogoPackage,
            wordmarkNamingStyle: wordmarkNamingStyle
        )
        let reusablePNGURL = pngFolder.appendingPathComponent(pngFilename)

        if FileManager.default.fileExists(atPath: reusablePNGURL.path),
           let pngImage = NSImage(contentsOf: reusablePNGURL) {
            if writeJPEG(from: pngImage, to: outputURL) {
                log("Exported JPG from PNG: \(filename)")
                return
            }
        }

        let didExportWithCanvas = exportRasterImage(
            svg: svg,
            variant: variant,
            outputURL: outputURL,
            canvasSize: layout.canvasSize,
            logoSize: layout.logoSize,
            padding: layout.clearSpace,
            fileType: .jpeg
        )

        if didExportWithCanvas {
            log("Exported JPG: \(filename)")
        } else {
            log("Failed JPG export: \(filename)")
        }
    }
    
    func exportSVG(
        svg: SourceSVG,
        variant: Variant,
        exportRoot: URL,
        clearSpaceRatio: Double
    ) {
        let (folder, filename) = ExportPathBuilder.svgPath(
            for: svg,
            variant: variant,
            root: exportRoot,
            clientName: clientName,
            clearSpaceRatio: clearSpaceRatio,
            language: exportLanguage,
            singleLogoPackage: singleLogoPackage,
            wordmarkNamingStyle: wordmarkNamingStyle
        )
        
        do {
            try Self.ensureDirectory(folder)
            let outputURL = folder.appendingPathComponent(filename)
            let svgOutput = try svgOutputString(svg: svg, variant: variant, clearSpaceRatio: clearSpaceRatio)
            try svgOutput.write(to: outputURL, atomically: true, encoding: .utf8)
            log("✅ Exported SVG: \(filename)")
        } catch {
            log("❌ Failed to export SVG: \(filename) - \(error.localizedDescription)")
        }
    }

    func exportWebAsset(_ job: WebExportJob) {
        let (folder, filename) = ExportPathBuilder.webPath(for: job)

        do {
            try Self.ensureDirectory(folder)
        } catch {
            log("Failed to create web asset folder: \(folder.path)")
            return
        }

        let outputURL = folder.appendingPathComponent(filename)

        switch job.kind {
        case .faviconAdaptiveSVG:
            do {
                let svgOutput = try adaptiveFaviconSVGString(for: job)
                try svgOutput.write(to: outputURL, atomically: true, encoding: .utf8)
                log("🌐 Exported adaptive favicon SVG: \(filename)")
            } catch {
                log("❌ Failed adaptive favicon SVG export: \(filename) - \(error.localizedDescription)")
            }
        case .faviconSVG:
            do {
                let svgOutput = try solidFaviconSVGString(for: job)
                try svgOutput.write(to: outputURL, atomically: true, encoding: .utf8)
                log("🌐 Exported web favicon SVG: \(filename)")
            } catch {
                log("❌ Failed web favicon SVG export: \(filename) - \(error.localizedDescription)")
            }
        case .faviconPNG(_, let size):
            let didExport = exportWebRasterImage(
                svg: job.svg,
                variant: job.variant,
                outputURL: outputURL,
                canvasSize: CGSize(width: size, height: size),
                maxWidthRatio: 0.78,
                maxHeightRatio: 0.78,
                backgroundColor: NSColor(hex: job.variant.backgroundColor?.hex ?? "#FFFFFF"),
                fileType: .png
            )

            log(
                didExport
                    ? "🌐 Exported web favicon PNG: \(filename)"
                    : "❌ Failed web favicon PNG export: \(filename)"
            )
        case .faviconICO:
            let didExport = exportFaviconICO(job: job, outputURL: outputURL)

            log(
                didExport
                    ? "🌐 Exported favicon ICO fallback: \(filename)"
                    : "❌ Failed favicon ICO fallback export: \(filename)"
            )
        case .safariPinnedTabSVG:
            do {
                let svgOutput = try safariPinnedTabSVGString(for: job)
                try svgOutput.write(to: outputURL, atomically: true, encoding: .utf8)
                log("🌐 Exported Safari pinned-tab icon: \(filename)")
            } catch {
                log("❌ Failed Safari pinned-tab icon export: \(filename) - \(error.localizedDescription)")
            }
        case .appleTouchIcon(let size):
            let didExport = exportWebRasterImage(
                svg: job.svg,
                variant: job.variant,
                outputURL: outputURL,
                canvasSize: CGSize(width: size, height: size),
                maxWidthRatio: 0.62,
                maxHeightRatio: 0.62,
                backgroundColor: NSColor(hex: job.variant.backgroundColor?.hex ?? "#FFFFFF"),
                fileType: .png
            )

            log(
                didExport
                    ? "🌐 Exported Apple touch icon: \(filename)"
                    : "❌ Failed Apple touch icon export: \(filename)"
            )
        case .webclip(let size):
            let didExport = exportWebRasterImage(
                svg: job.svg,
                variant: job.variant,
                outputURL: outputURL,
                canvasSize: CGSize(width: size, height: size),
                maxWidthRatio: 0.62,
                maxHeightRatio: 0.62,
                backgroundColor: NSColor(hex: job.variant.backgroundColor?.hex ?? "#FFFFFF"),
                fileType: .png
            )

            log(
                didExport
                    ? "🌐 Exported Webflow webclip icon: \(filename)"
                    : "❌ Failed Webflow webclip icon export: \(filename)"
            )
        case .manifestIcon(let size, let maskable):
            let didExport = exportWebRasterImage(
                svg: job.svg,
                variant: job.variant,
                outputURL: outputURL,
                canvasSize: CGSize(width: size, height: size),
                maxWidthRatio: maskable ? 0.58 : 0.66,
                maxHeightRatio: maskable ? 0.58 : 0.66,
                backgroundColor: NSColor(hex: job.variant.backgroundColor?.hex ?? "#FFFFFF"),
                fileType: .png
            )

            log(
                didExport
                    ? "🌐 Exported manifest app icon: \(filename)"
                    : "❌ Failed manifest app icon export: \(filename)"
            )
        case .socialProfile:
            let didExport = exportWebRasterImage(
                svg: job.svg,
                variant: job.variant,
                outputURL: outputURL,
                canvasSize: CGSize(width: 1080, height: 1080),
                maxWidthRatio: 0.62,
                maxHeightRatio: 0.62,
                backgroundColor: NSColor(hex: job.variant.backgroundColor?.hex ?? "#FFFFFF"),
                fileType: .png
            )

            log(
                didExport
                    ? "🌐 Exported social profile image: \(filename)"
                    : "❌ Failed social profile image export: \(filename)"
            )
        case .openGraph:
            let layout = openGraphLayout(for: job.svg.assetRole)
            let didExport = exportWebRasterImage(
                svg: job.svg,
                variant: job.variant,
                outputURL: outputURL,
                canvasSize: CGSize(width: 1200, height: 630),
                maxWidthRatio: layout.maxWidthRatio,
                maxHeightRatio: layout.maxHeightRatio,
                backgroundColor: NSColor(hex: job.variant.backgroundColor?.hex ?? "#FFFFFF"),
                fileType: .png
            )

            log(
                didExport
                    ? "🌐 Exported OG image: \(filename)"
                    : "❌ Failed OG image export: \(filename)"
            )
        case .facebookCover, .linkedInProfileCover, .linkedInPageCover:
            let didExport = exportPatternCover(job: job, outputURL: outputURL)

            log(
                didExport
                    ? "🌐 Exported cover photo: \(filename)"
                    : "❌ Failed cover photo export: \(filename)"
            )
        case .websiteManifest:
            do {
                try websiteManifestContents(for: job).write(
                    to: outputURL,
                    atomically: true,
                    encoding: .utf8
                )
                log("🌐 Exported website manifest: \(filename)")
            } catch {
                log("❌ Failed website manifest export: \(filename) - \(error.localizedDescription)")
            }
        case .websiteHeadSnippet:
            do {
                try websiteHeadSnippetContents(for: job).write(
                    to: outputURL,
                    atomically: true,
                    encoding: .utf8
                )
                log("🌐 Exported website head snippet: \(filename)")
            } catch {
                log("❌ Failed website head snippet export: \(filename) - \(error.localizedDescription)")
            }
        }
    }

    private func exportFaviconICO(job: WebExportJob, outputURL: URL) -> Bool {
        let temporaryFolder = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)

        do {
            try Self.ensureDirectory(temporaryFolder)
        } catch {
            log("❌ Failed to prepare temporary ICO folder: \(error.localizedDescription)")
            return false
        }
        defer { try? FileManager.default.removeItem(at: temporaryFolder) }

        let sourceVariant = job.darkModeVariant ?? job.lightModeVariant ?? job.variant
        let sizes = [16, 32, 48, 64]
        var pngURLs: [URL] = []

        for size in sizes {
            let pngURL = temporaryFolder.appendingPathComponent("favicon-\(size).png")
            let didExport = exportWebRasterImage(
                svg: job.svg,
                variant: sourceVariant,
                outputURL: pngURL,
                canvasSize: CGSize(width: size, height: size),
                maxWidthRatio: 0.78,
                maxHeightRatio: 0.78,
                backgroundColor: NSColor(hex: sourceVariant.backgroundColor?.hex ?? "#FFFFFF"),
                fileType: .png
            )

            guard didExport else {
                return false
            }

            pngURLs.append(pngURL)
        }

        return ICOWriter.createICO(from: pngURLs, outputURL: outputURL)
    }

    private func safariPinnedTabMaskVariant(for job: WebExportJob) -> Variant {
        return Variant(
            svgID: job.svg.id,
            foregroundColor: .init(hex: "#000000", name: "Black"),
            backgroundColor: nil,
            backgroundIsTransparent: true
        )
    }

    private func safariPinnedTabSVGString(for job: WebExportJob) throws -> String {
        let source = SVGDocumentInspector.drawingSource(from: job.svg.url)
        let sourceSVG: String

        if let source {
            sourceSVG = source.svgString
        } else {
            sourceSVG = try String(contentsOf: job.svg.url, encoding: .utf8)
        }

        let blackSVG = applySVGColorOverrides(
            svgString: sourceSVG,
            variant: safariPinnedTabMaskVariant(for: job)
        )
        let fallbackDimensions = source?.dimensions ?? SVGDocumentInspector.dimensions(from: job.svg.url)
        let sourceViewBox = svgViewBox(in: blackSVG)
            ?? CGRect(origin: .zero, size: fallbackDimensions)

        guard sourceViewBox.width > 0, sourceViewBox.height > 0 else {
            throw CocoaError(.fileReadCorruptFile)
        }

        let canvasSize: CGFloat = 16
        let inset: CGFloat = 1
        let availableSize = canvasSize - (inset * 2)
        let scale = min(
            availableSize / sourceViewBox.width,
            availableSize / sourceViewBox.height
        )
        let translateX = inset
            + ((availableSize - (sourceViewBox.width * scale)) / 2)
            - (sourceViewBox.minX * scale)
        let translateY = inset
            + ((availableSize - (sourceViewBox.height * scale)) / 2)
            - (sourceViewBox.minY * scale)
        let innerContent = svgInnerContent(in: blackSVG)

        return """
        <?xml version="1.0" encoding="UTF-8"?>
        <svg width="16" height="16" viewBox="0 0 16 16" xmlns="http://www.w3.org/2000/svg">
          <g transform="matrix(\(scale) 0 0 \(scale) \(translateX) \(translateY))">
            \(innerContent)
          </g>
        </svg>
        """
    }

    private func svgViewBox(in svgString: String) -> CGRect? {
        let number = "[-+0-9.eE]+"
        let pattern = "viewBox\\s*=\\s*[\"']\\s*(\(number))[,\\s]+(\(number))[,\\s]+(\(number))[,\\s]+(\(number))\\s*[\"']"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
              let match = regex.firstMatch(
                in: svgString,
                options: [],
                range: NSRange(location: 0, length: svgString.utf16.count)
              ),
              match.numberOfRanges == 5 else {
            return nil
        }

        let values = (1...4).compactMap { index -> Double? in
            guard let range = Range(match.range(at: index), in: svgString) else {
                return nil
            }
            return Double(svgString[range])
        }

        guard values.count == 4 else {
            return nil
        }

        return CGRect(
            x: values[0],
            y: values[1],
            width: values[2],
            height: values[3]
        )
    }

    private func svgInnerContent(in svgString: String) -> String {
        let pattern = "<svg\\b[^>]*>([\\s\\S]*)</svg>"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
              let match = regex.firstMatch(
                in: svgString,
                options: [],
                range: NSRange(location: 0, length: svgString.utf16.count)
              ),
              match.numberOfRanges > 1,
              let range = Range(match.range(at: 1), in: svgString) else {
            return svgString
        }

        return String(svgString[range])
    }

    private func safariPinnedTabColor(for job: WebExportJob) -> String {
        if let lightModeVariant = job.lightModeVariant,
           !ExportPlanner.isWhite(lightModeVariant.foregroundColor.hex) {
            return ExportPlanner.normalizedHex(lightModeVariant.foregroundColor.hex)
        }

        if !ExportPlanner.isWhite(job.variant.foregroundColor.hex) {
            return ExportPlanner.normalizedHex(job.variant.foregroundColor.hex)
        }

        return "#000000"
    }

    private func websiteManifestContents(for job: WebExportJob) -> String {
        let manifestBackgroundColor = ExportPlanner.normalizedHex(
            job.variant.backgroundColor?.hex ?? "#FFFFFF"
        )
        let manifestThemeColor = ExportPlanner.normalizedHex(
            job.darkModeVariant?.backgroundColor?.hex
                ?? job.variant.backgroundColor?.hex
                ?? "#111111"
        )
        let shortName = manifestShortName(for: clientName)
        let manifest192Filename = WebExportKind.manifestIcon(size: 192, maskable: false).filename
        let manifest512Filename = WebExportKind.manifestIcon(size: 512, maskable: false).filename
        let manifestMaskableFilename = WebExportKind.manifestIcon(size: 512, maskable: true).filename
        let manifestMaskable1024Filename = WebExportKind.manifestIcon(size: 1024, maskable: true).filename

        return """
        {
          "name": "\(jsonEscaped(clientName))",
          "short_name": "\(jsonEscaped(shortName))",
          "start_url": "/",
          "display": "standalone",
          "background_color": "\(manifestBackgroundColor)",
          "theme_color": "\(manifestThemeColor)",
          "icons": [
            {
              "src": "/\(manifest192Filename)",
              "sizes": "192x192",
              "type": "image/png"
            },
            {
              "src": "/\(manifest512Filename)",
              "sizes": "512x512",
              "type": "image/png"
            },
            {
              "src": "/\(manifestMaskableFilename)",
              "sizes": "512x512",
              "type": "image/png",
              "purpose": "maskable"
            },
            {
              "src": "/\(manifestMaskable1024Filename)",
              "sizes": "1024x1024",
              "type": "image/png",
              "purpose": "maskable"
            }
          ]
        }
        """
    }

    private func websiteHeadSnippetContents(for job: WebExportJob) -> String {
        let lightThemeColor = ExportPlanner.normalizedHex(
            job.lightModeVariant?.backgroundColor?.hex ?? "#FFFFFF"
        )
        let darkThemeColor = ExportPlanner.normalizedHex(
            job.darkModeVariant?.backgroundColor?.hex
                ?? job.variant.backgroundColor?.hex
                ?? "#111111"
        )
        let safariPinnedTabColor = safariPinnedTabColor(for: job)
        let faviconICOFilename = WebExportKind.faviconICO.filename
        let adaptiveFaviconFilename = WebExportKind.faviconAdaptiveSVG.filename
        let faviconLight32Filename = WebExportKind.faviconPNG(.lightMode, size: 32).filename
        let faviconDark32Filename = WebExportKind.faviconPNG(.darkMode, size: 32).filename
        let faviconLight16Filename = WebExportKind.faviconPNG(.lightMode, size: 16).filename
        let faviconDark16Filename = WebExportKind.faviconPNG(.darkMode, size: 16).filename
        let appleTouchIcon152Filename = WebExportKind.appleTouchIcon(size: 152).filename
        let appleTouchIcon167Filename = WebExportKind.appleTouchIcon(size: 167).filename
        let appleTouchIcon180Filename = WebExportKind.appleTouchIcon(size: 180).filename
        let webclipFilename = WebExportKind.webclip(size: 256).filename
        let pinnedTabFilename = WebExportKind.safariPinnedTabSVG.filename
        let manifestFilename = WebExportKind.websiteManifest.filename
        let lightOpenGraphFilename = WebExportKind.openGraph(.lightMode).filename

        return """
        <!-- Upload these files to your public site root or replace the /file-name paths below with your final CDN URLs. -->
        <!-- Webflow users: upload \(webclipFilename) in Site settings > General > Icons > Webclip, and use favicon.ico or a 32x32 favicon PNG as the built-in fallback favicon there if you want to replace template defaults. -->
        <meta name="color-scheme" content="light dark">
        <link rel="icon" href="/\(faviconICOFilename)" sizes="any">
        <link rel="icon" href="/\(adaptiveFaviconFilename)" type="image/svg+xml">
        <link rel="icon" type="image/png" sizes="32x32" href="/\(faviconLight32Filename)" media="(prefers-color-scheme: light)">
        <link rel="icon" type="image/png" sizes="32x32" href="/\(faviconDark32Filename)" media="(prefers-color-scheme: dark)">
        <link rel="icon" type="image/png" sizes="16x16" href="/\(faviconLight16Filename)" media="(prefers-color-scheme: light)">
        <link rel="icon" type="image/png" sizes="16x16" href="/\(faviconDark16Filename)" media="(prefers-color-scheme: dark)">
        <link rel="apple-touch-icon" sizes="152x152" href="/\(appleTouchIcon152Filename)">
        <link rel="apple-touch-icon" sizes="167x167" href="/\(appleTouchIcon167Filename)">
        <link rel="apple-touch-icon" sizes="180x180" href="/\(appleTouchIcon180Filename)">
        <link rel="mask-icon" href="/\(pinnedTabFilename)" color="\(safariPinnedTabColor)">
        <link rel="manifest" href="/\(manifestFilename)">
        <meta name="theme-color" media="(prefers-color-scheme: light)" content="\(lightThemeColor)">
        <meta name="theme-color" media="(prefers-color-scheme: dark)" content="\(darkThemeColor)">

        <!-- Pick the OG image variant that best matches the share-card look you want. -->
        <meta property="og:image" content="/\(lightOpenGraphFilename)">
        <meta property="og:image:width" content="1200">
        <meta property="og:image:height" content="630">
        <meta name="twitter:card" content="summary_large_image">
        <meta name="twitter:image" content="/\(lightOpenGraphFilename)">
        """
    }

    private func adaptiveFaviconSVGString(for job: WebExportJob) throws -> String {
        let fallbackVariant = normalizedVariant(job.variant)
        let lightVariant = normalizedVariant(job.lightModeVariant ?? fallbackVariant)
        let darkVariant = normalizedVariant(job.darkModeVariant ?? lightVariant)

        var lightSVG = try solidFaviconSVGString(
            svg: job.svg,
            variant: lightVariant
        )

        let lightForeground = lightVariant.foregroundColor.hex
        let darkForeground = darkVariant.foregroundColor.hex
        let lightBackground = lightVariant.backgroundColor?.hex ?? "#ffffff"
        let darkBackground = darkVariant.backgroundColor?.hex ?? "#111111"

        lightSVG = lightSVG.replacingOccurrences(
            of: lightForeground,
            with: "currentColor",
            options: .caseInsensitive
        )
        lightSVG = lightSVG.replacingOccurrences(
            of: lightBackground,
            with: "var(--favicon-background)",
            options: .caseInsensitive
        )

        let adaptiveStyle = """
        <style>
          :root {
            color-scheme: light dark;
            color: \(lightForeground);
            --favicon-background: \(lightBackground);
          }
          @media (prefers-color-scheme: dark) {
            :root {
              color: \(darkForeground);
              --favicon-background: \(darkBackground);
            }
          }
        </style>
        """

        let pattern = "(<svg[^>]*>)"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else {
            return lightSVG
        }

        return regex.stringByReplacingMatches(
            in: lightSVG,
            options: [],
            range: NSRange(location: 0, length: lightSVG.utf16.count),
            withTemplate: "$1\n\(adaptiveStyle)"
        )
    }

    private func solidFaviconSVGString(for job: WebExportJob) throws -> String {
        try solidFaviconSVGString(svg: job.svg, variant: job.variant)
    }

    private func solidFaviconSVGString(svg: SourceSVG, variant: Variant) throws -> String {
        let drawingDimensions = SVGDocumentInspector.drawingDimensions(from: svg.url)
            ?? SVGDocumentInspector.dimensions(from: svg.url)
        let baseDimension = max(drawingDimensions.width, drawingDimensions.height)
        let logoSize = CGSize(width: baseDimension, height: baseDimension)
        let padding = baseDimension * 0.08
        let enhancedSVGURL = createEnhancedSVG(
            from: svg.url,
            variant: normalizedVariant(variant),
            logoSize: logoSize,
            padding: padding
        )
        defer { removeTemporaryEnhancedSVGIfNeeded(enhancedSVGURL) }

        return try String(contentsOf: enhancedSVGURL, encoding: .utf8)
    }

    private func normalizedVariant(_ variant: Variant) -> Variant {
        Variant(
            svgID: variant.svgID,
            foregroundColor: .init(
                hex: ExportPlanner.normalizedHex(variant.foregroundColor.hex),
                name: variant.foregroundColor.name
            ),
            backgroundColor: variant.backgroundColor.map {
                .init(
                    hex: ExportPlanner.normalizedHex($0.hex),
                    name: $0.name
                )
            },
            backgroundIsTransparent: variant.backgroundIsTransparent
        )
    }

    private func manifestShortName(for clientName: String) -> String {
        let trimmed = clientName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return "App"
        }

        if trimmed.count <= 12 {
            return trimmed
        }

        if let firstWord = trimmed.split(separator: " ").first, !firstWord.isEmpty {
            return String(firstWord.prefix(12))
        }

        return String(trimmed.prefix(12))
    }

    private func jsonEscaped(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
    }
    
    func svgOutputString(
        svg: SourceSVG,
        variant: Variant,
        clearSpaceRatio: Double
    ) throws -> String {
        if clearSpaceRatio > 0 {
            let svgDimensions = exportCanvasDimensions(for: svg.url, preferDrawingBounds: true)
            let clearSpace = svgDimensions.height * clearSpaceRatio
            let logoSize = CGSize(width: svgDimensions.width, height: svgDimensions.height)
            let enhancedSVGURL = createEnhancedSVG(
                from: svg.url,
                variant: variant,
                logoSize: logoSize,
                padding: clearSpace
            )
            defer { removeTemporaryEnhancedSVGIfNeeded(enhancedSVGURL) }
            
            return try String(contentsOf: enhancedSVGURL, encoding: .utf8)
        }
        
        let baseSource = SVGDocumentInspector.drawingSource(from: svg.url)
        let baseSVGString: String
        let svgDimensions: CGSize

        if let baseSource {
            baseSVGString = baseSource.svgString
            svgDimensions = baseSource.dimensions
        } else {
            let originalSVGData = try Data(contentsOf: svg.url)
            guard let svgString = String(data: originalSVGData, encoding: .utf8) else {
                throw CocoaError(.fileReadInapplicableStringEncoding)
            }
            baseSVGString = svgString
            svgDimensions = SVGDocumentInspector.dimensions(from: svg.url)
        }

        var svgString = baseSVGString
        svgString = applySVGColorOverrides(svgString: svgString, variant: variant)

        if !variant.backgroundIsTransparent, let backgroundColor = variant.backgroundColor {
            let svgTagPattern = "(<svg[^>]*>)"
            
            if let regex = try? NSRegularExpression(pattern: svgTagPattern, options: .caseInsensitive) {
                svgString = regex.stringByReplacingMatches(
                    in: svgString,
                    options: [],
                    range: NSRange(location: 0, length: svgString.utf16.count),
                    withTemplate: "$1\n  <rect width=\"\(svgDimensions.width)\" height=\"\(svgDimensions.height)\" fill=\"\(backgroundColor.hex)\"/>"
                )
            }
        }

        return svgString
    }

    private func exportCanvasDimensions(for svgURL: URL, preferDrawingBounds: Bool) -> CGSize {
        if preferDrawingBounds, let drawingDimensions = SVGDocumentInspector.drawingDimensions(from: svgURL) {
            return drawingDimensions
        }

        return SVGDocumentInspector.dimensions(from: svgURL)
    }

    private func exportPNGFromTrimmedLogo(
        svg: SourceSVG,
        variant: Variant,
        outputURL: URL,
        canvasSize: CGSize,
        logoSize: CGSize,
        padding: CGFloat
    ) -> Bool {
        exportRasterImage(
            svg: svg,
            variant: variant,
            outputURL: outputURL,
            canvasSize: canvasSize,
            logoSize: logoSize,
            padding: padding,
            fileType: .png
        )
    }

    private func exportRasterFromDrawingBounds(
        svg: SourceSVG,
        variant: Variant,
        outputURL: URL,
        targetPixelSize: CGSize,
        fileType: NSBitmapImageRep.FileType
    ) -> Bool {
        do {
            guard let rendered = try renderDrawingBoundsLogoImage(
                svg: svg,
                variant: variant,
                targetPixelSize: targetPixelSize
            ) else {
                return false
            }

            guard let cgImage = cgImage(from: rendered.image),
                  let outputData = renderedRasterData(
                    canvasPixelSize: rendered.pixelSize,
                    backgroundColor: variant.backgroundIsTransparent && fileType == .png
                        ? nil
                        : NSColor(hex: variant.backgroundColor?.hex ?? "#FFFFFF"),
                    logoImage: cgImage,
                    logoRect: CGRect(origin: .zero, size: rendered.pixelSize),
                    fileType: fileType
                  ) else {
                log("❌ Failed to create final \(fileType == .jpeg ? "JPG" : "PNG") data.")
                return false
            }

            try outputData.write(to: outputURL)
            return true
        } catch {
            log("❌ Error in drawing-bounds export: \(error.localizedDescription)")
            return false
        }
    }
    
    private func applySVGColorOverrides(svgString: String, variant: Variant) -> String {
        let result = SVGColorProcessor(lockForegroundColors: lockForegroundColors)
            .applyColorOverrides(svgString: svgString, variant: variant)
        result.messages.forEach(log)
        return result.svgString
    }
    
    private func createEnhancedSVG(
        from svgURL: URL,
        variant: Variant,
        logoSize: CGSize,
        padding: CGFloat
    ) -> URL {
        let result = SVGColorProcessor(lockForegroundColors: lockForegroundColors)
            .createEnhancedSVG(from: svgURL, variant: variant, logoSize: logoSize, padding: padding)
        result.messages.forEach(log)
        return result.url
    }
    
    private func findInkscape() -> URL? {
        if let executableURL = InkscapeTool.findExecutable() {
            return executableURL
        }
        
        InkscapeTool.installationGuidance.forEach(log)
        return nil
    }
    
    private func removeTemporaryEnhancedSVGIfNeeded(_ url: URL) {
        guard url.lastPathComponent.hasSuffix("_enhanced.svg") else {
            return
        }
        
        try? FileManager.default.removeItem(at: url)
    }

    private func writeJPEG(from image: NSImage, to outputURL: URL) -> Bool {
        guard let tiffData = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiffData),
              let jpgData = bitmap.representation(using: .jpeg, properties: [.compressionFactor: 1.0]) else {
            return false
        }

        do {
            try jpgData.write(to: outputURL)
            return true
        } catch {
            return false
        }
    }

    private func exportRasterImage(
        svg: SourceSVG,
        variant: Variant,
        outputURL: URL,
        canvasSize: CGSize,
        logoSize: CGSize,
        padding: CGFloat,
        fileType: NSBitmapImageRep.FileType
    ) -> Bool {
        let backgroundColor = variant.backgroundIsTransparent
            ? nil
            : NSColor(hex: variant.backgroundColor?.hex ?? "#FFFFFF")
        let logoRect = CGRect(
            x: padding,
            y: padding,
            width: logoSize.width,
            height: logoSize.height
        )

        return exportRasterImage(
            svg: svg,
            variant: variant,
            outputURL: outputURL,
            canvasSize: canvasSize,
            logoRect: logoRect,
            backgroundColor: backgroundColor,
            fileType: fileType
        )
    }

    private func exportWebRasterImage(
        svg: SourceSVG,
        variant: Variant,
        outputURL: URL,
        canvasSize: CGSize,
        maxWidthRatio: CGFloat,
        maxHeightRatio: CGFloat,
        backgroundColor: NSColor?,
        fileType: NSBitmapImageRep.FileType
    ) -> Bool {
        let svgDimensions = exportCanvasDimensions(for: svg.url, preferDrawingBounds: true)
        let logoSize = fittedLogoSize(
            svgDimensions: svgDimensions,
            canvasSize: canvasSize,
            maxWidthRatio: maxWidthRatio,
            maxHeightRatio: maxHeightRatio
        )
        let logoRect = CGRect(
            x: (canvasSize.width - logoSize.width) / 2,
            y: (canvasSize.height - logoSize.height) / 2,
            width: logoSize.width,
            height: logoSize.height
        )

        return exportRasterImage(
            svg: svg,
            variant: variant,
            outputURL: outputURL,
            canvasSize: canvasSize,
            logoRect: logoRect,
            backgroundColor: backgroundColor,
            fileType: fileType
        )
    }

    private func exportRasterImage(
        svg: SourceSVG,
        variant: Variant,
        outputURL: URL,
        canvasSize: CGSize,
        logoRect: CGRect,
        backgroundColor: NSColor?,
        fileType: NSBitmapImageRep.FileType
    ) -> Bool {
        do {
            guard let logoImage = try renderTrimmedLogoImage(
                svg: svg,
                variant: variant,
                targetRenderSize: logoRect.size
            ) else {
                return false
            }

            guard let cgImage = cgImage(from: logoImage),
                  let outputData = renderedRasterData(
                    canvasPixelSize: canvasSize,
                    backgroundColor: backgroundColor,
                    logoImage: cgImage,
                    logoRect: logoRect,
                    fileType: fileType
                  ) else {
                log("❌ Failed to create final \(fileType == .png ? "PNG" : "raster") data.")
                return false
            }

            try outputData.write(to: outputURL)
            return true
        } catch {
            log("❌ Error in raster export: \(error.localizedDescription)")
            return false
        }
    }

    private func fittedLogoSize(
        svgDimensions: CGSize,
        canvasSize: CGSize,
        maxWidthRatio: CGFloat,
        maxHeightRatio: CGFloat
    ) -> CGSize {
        guard svgDimensions.width > 0, svgDimensions.height > 0 else {
            return CGSize(width: 1, height: 1)
        }

        let maxWidth = canvasSize.width * maxWidthRatio
        let maxHeight = canvasSize.height * maxHeightRatio
        let scale = min(maxWidth / svgDimensions.width, maxHeight / svgDimensions.height)

        return CGSize(
            width: max(svgDimensions.width * scale, 1),
            height: max(svgDimensions.height * scale, 1)
        )
    }

    private func openGraphLayout(for assetRole: AssetRole) -> (maxWidthRatio: CGFloat, maxHeightRatio: CGFloat) {
        switch assetRole {
        case .horizontal:
            (0.7, 0.42)
        case .vertical:
            (0.42, 0.7)
        case .icon:
            (0.32, 0.62)
        case .pattern1, .pattern2, .pattern3, .pattern4:
            (0.32, 0.62)
        }
    }

    private struct PatternCoverLayout {
        let canvasSize: CGSize
        let contentInsets: NSEdgeInsets
        let gap: CGFloat
    }

    private func exportPatternCover(job: WebExportJob, outputURL: URL) -> Bool {
        let patternSVGs = job.supportingSVGs.isEmpty ? [job.svg] : job.supportingSVGs
        guard !patternSVGs.isEmpty,
              let layout = patternCoverLayout(for: job.kind) else {
            return false
        }

        let canvasSize = layout.canvasSize
        let contentRect = CGRect(
            x: layout.contentInsets.left,
            y: layout.contentInsets.bottom,
            width: max(canvasSize.width - layout.contentInsets.left - layout.contentInsets.right, 1),
            height: max(canvasSize.height - layout.contentInsets.top - layout.contentInsets.bottom, 1)
        )
        let gap = layout.gap
        let patternCount = CGFloat(patternSVGs.count)
        let slotWidth = max((contentRect.width - (gap * max(patternCount - 1, 0))) / patternCount, 1)
        let slotHeight = max(contentRect.height, 1)
        let slotInnerInsetX = slotWidth * 0.06
        let slotInnerInsetY = slotHeight * 0.06
        let targetRenderSize = CGSize(
            width: max(slotWidth - (slotInnerInsetX * 2), 1),
            height: max(slotHeight - (slotInnerInsetY * 2), 1)
        )

        do {
            var layers: [(CGImage, CGRect)] = []

            for (index, svg) in patternSVGs.enumerated() {
                guard let renderedImage = try renderOriginalTrimmedLogoImage(
                    svg: svg,
                    targetRenderSize: targetRenderSize
                ), let cgImage = cgImage(from: renderedImage) else {
                    return false
                }

                let slotRect = CGRect(
                    x: contentRect.minX + (CGFloat(index) * (slotWidth + gap)),
                    y: contentRect.minY,
                    width: slotWidth,
                    height: slotHeight
                ).insetBy(dx: slotInnerInsetX, dy: slotInnerInsetY)

                let fittedSize = fittedImageSize(
                    imageSize: renderedImage.size,
                    availableSize: slotRect.size
                )
                let drawRect = CGRect(
                    x: slotRect.midX - (fittedSize.width / 2),
                    y: slotRect.midY - (fittedSize.height / 2),
                    width: fittedSize.width,
                    height: fittedSize.height
                )
                layers.append((cgImage, drawRect))
            }

            guard let outputData = layeredRasterData(
                canvasPixelSize: canvasSize,
                backgroundColor: NSColor(hex: job.variant.backgroundColor?.hex ?? "#FFF2D0"),
                layers: layers,
                fileType: .png
            ) else {
                return false
            }

            try outputData.write(to: outputURL)
            return true
        } catch {
            log("❌ Error exporting pattern cover: \(error.localizedDescription)")
            return false
        }
    }

    private func patternCoverLayout(for kind: WebExportKind) -> PatternCoverLayout? {
        switch kind {
        case .facebookCover(.upload):
            PatternCoverLayout(
                canvasSize: CGSize(width: 851, height: 315),
                contentInsets: .init(top: 22, left: 70, bottom: 22, right: 70),
                gap: 16
            )
        case .facebookCover(.master4x):
            PatternCoverLayout(
                canvasSize: CGSize(width: 3404, height: 1260),
                contentInsets: .init(top: 88, left: 280, bottom: 88, right: 280),
                gap: 64
            )
        case .facebookCover(.master2x):
            PatternCoverLayout(
                canvasSize: CGSize(width: 1702, height: 630),
                contentInsets: .init(top: 44, left: 140, bottom: 44, right: 140),
                gap: 32
            )
        case .linkedInProfileCover(.upload):
            PatternCoverLayout(
                canvasSize: CGSize(width: 1584, height: 396),
                contentInsets: .init(top: 54, left: 300, bottom: 54, right: 78),
                gap: 24
            )
        case .linkedInProfileCover(.master2x):
            PatternCoverLayout(
                canvasSize: CGSize(width: 3168, height: 792),
                contentInsets: .init(top: 108, left: 600, bottom: 108, right: 156),
                gap: 48
            )
        case .linkedInPageCover(.upload):
            PatternCoverLayout(
                canvasSize: CGSize(width: 4200, height: 700),
                contentInsets: .init(top: 90, left: 220, bottom: 90, right: 220),
                gap: 56
            )
        case .linkedInPageCover(.master2x):
            PatternCoverLayout(
                canvasSize: CGSize(width: 8400, height: 1400),
                contentInsets: .init(top: 180, left: 440, bottom: 180, right: 440),
                gap: 112
            )
        default:
            nil
        }
    }

    private func fittedImageSize(imageSize: CGSize, availableSize: CGSize) -> CGSize {
        guard imageSize.width > 0, imageSize.height > 0 else {
            return CGSize(width: 1, height: 1)
        }

        let scale = min(
            availableSize.width / imageSize.width,
            availableSize.height / imageSize.height
        )

        return CGSize(
            width: max(imageSize.width * scale, 1),
            height: max(imageSize.height * scale, 1)
        )
    }

    private func renderTrimmedLogoImage(
        svg: SourceSVG,
        variant: Variant,
        targetRenderSize: CGSize
    ) throws -> NSImage? {
        try renderTrimmedSVGImage(
            svg: svg,
            variant: variant,
            targetRenderSize: targetRenderSize,
            applyColorOverrides: true
        )
    }

    private func renderOriginalTrimmedLogoImage(
        svg: SourceSVG,
        targetRenderSize: CGSize
    ) throws -> NSImage? {
        try renderTrimmedSVGImage(
            svg: svg,
            variant: nil,
            targetRenderSize: targetRenderSize,
            applyColorOverrides: false
        )
    }

    private func renderTrimmedSVGImage(
        svg: SourceSVG,
        variant: Variant?,
        targetRenderSize: CGSize,
        applyColorOverrides: Bool
    ) throws -> NSImage? {
        let temporaryPNGURL = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + "_temp_logo.png")
        let temporarySVGURL = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + "_colored_logo.svg")
        defer {
            try? FileManager.default.removeItem(at: temporaryPNGURL)
            try? FileManager.default.removeItem(at: temporarySVGURL)
        }

        let baseSVGString: String
        if let drawingSource = SVGDocumentInspector.drawingSource(from: svg.url) {
            baseSVGString = drawingSource.svgString
        } else {
            let svgData = try Data(contentsOf: svg.url)
            guard let svgString = String(data: svgData, encoding: .utf8) else {
                return nil
            }
            baseSVGString = svgString
        }

        var svgString = baseSVGString
        if applyColorOverrides, let variant {
            svgString = applySVGColorOverrides(svgString: svgString, variant: variant)
        }
        try svgString.write(to: temporarySVGURL, atomically: true, encoding: .utf8)

        guard let inkscapeURL = findInkscape() else {
            log("❌ Inkscape not found for raster pre-render.")
            return nil
        }

        let didRenderDrawing = InkscapeTool.exportPNG(
            svgURL: temporarySVGURL,
            pngURL: temporaryPNGURL,
            width: max(Int(targetRenderSize.width.rounded()), 1),
            height: max(Int(targetRenderSize.height.rounded()), 1),
            area: .drawing,
            executableURL: inkscapeURL
        )
        guard didRenderDrawing else {
            log("❌ Inkscape pre-render failed: \(temporaryPNGURL.lastPathComponent)")
            return nil
        }

        guard let pageImage = NSImage(contentsOf: temporaryPNGURL) else {
            log("❌ Failed to load pre-rendered logo: \(temporaryPNGURL.lastPathComponent)")
            return nil
        }

        return pageImage
    }

    private func renderDrawingBoundsLogoImage(
        svg: SourceSVG,
        variant: Variant,
        targetPixelSize: CGSize
    ) throws -> (image: NSImage, pixelSize: CGSize)? {
        let temporaryPNGURL = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + "_drawing_logo.png")
        let temporarySVGURL = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + "_drawing_logo.svg")
        defer {
            try? FileManager.default.removeItem(at: temporaryPNGURL)
            try? FileManager.default.removeItem(at: temporarySVGURL)
        }

        let svgData = try Data(contentsOf: svg.url)
        guard var svgString = String(data: svgData, encoding: .utf8) else {
            return nil
        }

        svgString = applySVGColorOverrides(svgString: svgString, variant: variant)
        try svgString.write(to: temporarySVGURL, atomically: true, encoding: .utf8)

        guard let inkscapeURL = findInkscape() else {
            log("❌ Inkscape not found for drawing-bounds render.")
            return nil
        }

        let didRenderDrawing = InkscapeTool.exportPNG(
            svgURL: temporarySVGURL,
            pngURL: temporaryPNGURL,
            width: targetPixelSize.width >= targetPixelSize.height ? max(Int(targetPixelSize.width), 1) : nil,
            height: targetPixelSize.width >= targetPixelSize.height ? nil : max(Int(targetPixelSize.height), 1),
            area: .drawing,
            executableURL: inkscapeURL
        )
        guard didRenderDrawing else {
            log("❌ Inkscape drawing-bounds render failed: \(temporaryPNGURL.lastPathComponent)")
            return nil
        }

        let pngData = try Data(contentsOf: temporaryPNGURL)
        guard let bitmap = NSBitmapImageRep(data: pngData),
              let image = NSImage(contentsOf: temporaryPNGURL) else {
            log("❌ Failed to load drawing-bounds render: \(temporaryPNGURL.lastPathComponent)")
            return nil
        }

        return (
            image: image,
            pixelSize: CGSize(width: bitmap.pixelsWide, height: bitmap.pixelsHigh)
        )
    }

    private func trimmedImageToVisibleBounds(_ image: NSImage) -> NSImage? {
        guard let tiffData = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiffData),
              let cgImage = bitmap.cgImage else {
            return nil
        }

        let width = bitmap.pixelsWide
        let height = bitmap.pixelsHigh
        var minX = width
        var minY = height
        var maxX = -1
        var maxY = -1

        for y in 0..<height {
            for x in 0..<width {
                guard let color = bitmap.colorAt(x: x, y: y),
                      color.alphaComponent > 0.01 else {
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

        let cropRect = CGRect(
            x: minX,
            y: height - maxY - 1,
            width: maxX - minX + 1,
            height: maxY - minY + 1
        )

        guard let croppedCGImage = cgImage.cropping(to: cropRect) else {
            return nil
        }

        return NSImage(
            cgImage: croppedCGImage,
            size: NSSize(width: cropRect.width, height: cropRect.height)
        )
    }

    private func cgImage(from image: NSImage) -> CGImage? {
        guard let tiffData = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiffData) else {
            return nil
        }

        return bitmap.cgImage
    }

    private func renderedRasterData(
        canvasPixelSize: CGSize,
        backgroundColor: NSColor?,
        logoImage: CGImage,
        logoRect: CGRect,
        fileType: NSBitmapImageRep.FileType
    ) -> Data? {
        let pixelWidth = max(Int(canvasPixelSize.width.rounded()), 1)
        let pixelHeight = max(Int(canvasPixelSize.height.rounded()), 1)

        guard let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: pixelWidth,
            pixelsHigh: pixelHeight,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bitmapFormat: [],
            bytesPerRow: 0,
            bitsPerPixel: 0
        ), let graphicsContext = NSGraphicsContext(bitmapImageRep: bitmap) else {
            return nil
        }

        graphicsContext.imageInterpolation = .high

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = graphicsContext
        defer { NSGraphicsContext.restoreGraphicsState() }

        let canvasRect = NSRect(x: 0, y: 0, width: pixelWidth, height: pixelHeight)
        if let backgroundColor {
            backgroundColor.setFill()
        } else {
            NSColor.clear.setFill()
        }
        canvasRect.fill()

        NSImage(cgImage: logoImage, size: NSSize(width: logoRect.width, height: logoRect.height)).draw(
            in: logoRect,
            from: .zero,
            operation: .sourceOver,
            fraction: 1.0
        )

        let properties: [NSBitmapImageRep.PropertyKey: Any] = fileType == .jpeg
            ? [.compressionFactor: 1.0]
            : [:]
        return bitmap.representation(using: fileType, properties: properties)
    }

    private func layeredRasterData(
        canvasPixelSize: CGSize,
        backgroundColor: NSColor?,
        layers: [(CGImage, CGRect)],
        fileType: NSBitmapImageRep.FileType
    ) -> Data? {
        let pixelWidth = max(Int(canvasPixelSize.width.rounded()), 1)
        let pixelHeight = max(Int(canvasPixelSize.height.rounded()), 1)

        guard let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: pixelWidth,
            pixelsHigh: pixelHeight,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bitmapFormat: [],
            bytesPerRow: 0,
            bitsPerPixel: 0
        ), let graphicsContext = NSGraphicsContext(bitmapImageRep: bitmap) else {
            return nil
        }

        graphicsContext.imageInterpolation = .high

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = graphicsContext
        defer { NSGraphicsContext.restoreGraphicsState() }

        let canvasRect = NSRect(x: 0, y: 0, width: pixelWidth, height: pixelHeight)
        if let backgroundColor {
            backgroundColor.setFill()
        } else {
            NSColor.clear.setFill()
        }
        canvasRect.fill()

        for (cgImage, drawRect) in layers {
            NSImage(
                cgImage: cgImage,
                size: NSSize(width: drawRect.width, height: drawRect.height)
            ).draw(
                in: drawRect,
                from: .zero,
                operation: .sourceOver,
                fraction: 1.0
            )
        }

        let properties: [NSBitmapImageRep.PropertyKey: Any] = fileType == .jpeg
            ? [.compressionFactor: 1.0]
            : [:]
        return bitmap.representation(using: fileType, properties: properties)
    }
    
    private func log(_ message: String) {
        logger(message)
    }
    
    private static func ensureDirectory(_ url: URL) throws {
        var current = url
        var stack: [URL] = []
        
        while !FileManager.default.fileExists(atPath: current.path) {
            stack.append(current)
            current.deleteLastPathComponent()
            if current.pathComponents.count == 1 {
                break
            }
        }
        
        for directory in stack.reversed() {
            var isDirectory: ObjCBool = false
            if FileManager.default.fileExists(atPath: directory.path, isDirectory: &isDirectory), !isDirectory.boolValue {
                try FileManager.default.removeItem(at: directory)
            }
            
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        }
    }
}

/// Writes a Windows icon file whose images are the PNGs as they are, the way browsers
/// and Windows have read `favicon.ico` for years. No outside tool needed.
enum ICOWriter {
    static func createICO(from pngURLs: [URL], outputURL: URL) -> Bool {
        var images: [(width: Int, height: Int, data: Data)] = []
        for url in pngURLs {
            guard let data = try? Data(contentsOf: url),
                  let bitmap = NSBitmapImageRep(data: data),
                  bitmap.pixelsWide <= 256, bitmap.pixelsHigh <= 256 else {
                return false
            }
            images.append((bitmap.pixelsWide, bitmap.pixelsHigh, data))
        }
        guard !images.isEmpty, let ico = icoData(images: images) else {
            return false
        }
        return (try? ico.write(to: outputURL, options: .atomic)) != nil
    }

    static func icoData(images: [(width: Int, height: Int, data: Data)]) -> Data? {
        guard images.count <= Int(UInt16.max) else {
            return nil
        }
        var output = Data()
        func append16(_ value: Int) { output.append(contentsOf: [UInt8(value & 0xFF), UInt8((value >> 8) & 0xFF)]) }
        func append32(_ value: Int) {
            output.append(contentsOf: (0..<4).map { UInt8((value >> ($0 * 8)) & 0xFF) })
        }

        append16(0)
        append16(1)
        append16(images.count)

        var offset = 6 + 16 * images.count
        for image in images {
            output.append(UInt8(image.width >= 256 ? 0 : image.width))
            output.append(UInt8(image.height >= 256 ? 0 : image.height))
            output.append(0)
            output.append(0)
            append16(1)
            append16(32)
            append32(image.data.count)
            append32(offset)
            offset += image.data.count
        }
        for image in images {
            output.append(image.data)
        }
        return output
    }
}
