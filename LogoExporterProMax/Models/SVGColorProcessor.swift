import Foundation

struct SVGColorOverrideResult: Sendable {
    var svgString: String
    var messages: [String]
}

struct SVGEnhancedSVGResult: Sendable {
    var url: URL
    var messages: [String]
}

private struct SVGCSSProcessingResult: Sendable {
    var cssString: String
    var messages: [String]
    var foundHexColors: Bool
}

private struct SVGBackgroundNormalizationResult: Sendable {
    var svgString: String
    var removedBackgroundRect: Bool
}

struct SVGColorProcessor: Sendable {
    var lockForegroundColors: Bool
    
    func applyColorOverrides(svgString: String, variant: Variant) -> SVGColorOverrideResult {
        if lockForegroundColors {
            return SVGColorOverrideResult(
                svgString: svgString,
                messages: ["🔒 SVG colors locked - using original colors"]
            )
        }
        
        if let enhancedResult = applyEnhancedColorOverrides(svgString: svgString, variant: variant) {
            var messages = ["🎨 Using enhanced CSS processing for complex SVG"]
            messages.append(contentsOf: enhancedResult.messages)
            return SVGColorOverrideResult(
                svgString: enhancedResult.svgString,
                messages: messages
            )
        }
        
        var modifiedSVG = svgString
        let colorHex = variant.foregroundColor.hex
        
        do {
            let styleBlockRegex = try NSRegularExpression(pattern: "<style[\\s\\S]*?</style>", options: .caseInsensitive)
            modifiedSVG = styleBlockRegex.stringByReplacingMatches(in: modifiedSVG, options: [], range: NSRange(location: 0, length: modifiedSVG.utf16.count), withTemplate: "")
            
            let styleAttrRegex = try NSRegularExpression(pattern: "style=\"[^\"]*\"", options: .caseInsensitive)
            modifiedSVG = styleAttrRegex.stringByReplacingMatches(in: modifiedSVG, options: [], range: NSRange(location: 0, length: modifiedSVG.utf16.count), withTemplate: "")
        } catch {
            print("Error applying SVG color overrides: \(error)")
        }
        
        modifiedSVG = applyDirectForegroundOverrides(svgString: modifiedSVG, targetColor: colorHex)
        
        return SVGColorOverrideResult(svgString: modifiedSVG, messages: [])
    }
    
    func createEnhancedSVG(from svgURL: URL, variant: Variant, logoSize: CGSize, padding: CGFloat) -> SVGEnhancedSVGResult {
        let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + "_enhanced.svg")
        let canvasWidth = logoSize.width + (2 * padding)
        let canvasHeight = logoSize.height + (2 * padding)
        
        do {
            let baseSource = SVGDocumentInspector.drawingSource(from: svgURL)
            let baseSVGString: String

            if let baseSource {
                baseSVGString = baseSource.svgString
            } else {
                let svgData = try Data(contentsOf: svgURL)
                guard let svgString = String(data: svgData, encoding: .utf8) else {
                    return SVGEnhancedSVGResult(url: svgURL, messages: [])
                }
                baseSVGString = svgString
            }

            let drawingDimensions = baseSource?.dimensions ?? SVGDocumentInspector.dimensions(from: svgURL)
            let colorOverrideResult = applyColorOverrides(svgString: baseSVGString, variant: variant)
            var modifiedSVG = colorOverrideResult.svgString

            guard !modifiedSVG.isEmpty else {
                return SVGEnhancedSVGResult(url: svgURL, messages: [])
            }

            let svgTagPattern = "<svg[^>]*>"
            if let svgTagRegex = try? NSRegularExpression(pattern: svgTagPattern, options: .caseInsensitive),
               let match = svgTagRegex.firstMatch(in: modifiedSVG, options: [], range: NSRange(location: 0, length: modifiedSVG.utf16.count)),
               let range = Range(match.range, in: modifiedSVG) {
                var rootSVGTag = String(modifiedSVG[range])
                rootSVGTag = rootSVGTag.replacingOccurrences(of: "width=\"[^\"]*\"", with: "", options: .regularExpression)
                rootSVGTag = rootSVGTag.replacingOccurrences(of: "height=\"[^\"]*\"", with: "", options: .regularExpression)
                rootSVGTag = rootSVGTag.replacingOccurrences(of: "viewBox=\"[^\"]*\"", with: "", options: .regularExpression)
                rootSVGTag = rootSVGTag.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
                rootSVGTag = rootSVGTag.replacingOccurrences(of: " >", with: ">")
                modifiedSVG = svgTagRegex.stringByReplacingMatches(in: modifiedSVG, options: [], range: NSRange(location: 0, length: modifiedSVG.utf16.count), withTemplate: rootSVGTag)
            }
            
            let innerContentPattern = "<svg[^>]*>([\\s\\S]*)</svg>"
            var innerSVGContent = modifiedSVG
            if let innerContentRegex = try? NSRegularExpression(pattern: innerContentPattern, options: .caseInsensitive),
               let match = innerContentRegex.firstMatch(in: modifiedSVG, options: [], range: NSRange(location: 0, length: modifiedSVG.utf16.count)),
               match.numberOfRanges > 1,
               let contentRange = Range(match.range(at: 1), in: modifiedSVG) {
                innerSVGContent = String(modifiedSVG[contentRange])
            }
            
            var newSVG = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"
            newSVG += "<svg width=\"\(canvasWidth)\" height=\"\(canvasHeight)\" viewBox=\"0 0 \(canvasWidth) \(canvasHeight)\" xmlns=\"http://www.w3.org/2000/svg\" overflow=\"visible\" style=\"overflow:visible\">\n"
            
            if !variant.backgroundIsTransparent, let bg = variant.backgroundColor {
                newSVG += "  <rect width=\"\(canvasWidth)\" height=\"\(canvasHeight)\" fill=\"\(bg.hex)\"/>\n"
            }
            
            newSVG += "  <g transform=\"translate(\(padding), \(padding))\">\n"
            newSVG += "    <svg width=\"\(logoSize.width)\" height=\"\(logoSize.height)\" viewBox=\"0 0 \(drawingDimensions.width) \(drawingDimensions.height)\" preserveAspectRatio=\"xMidYMid meet\" overflow=\"visible\" style=\"overflow:visible\">\n"
            newSVG += "      \(innerSVGContent)\n"
            newSVG += "    </svg>\n"
            newSVG += "  </g>\n"
            newSVG += "</svg>"
            
            try newSVG.write(to: tempURL, atomically: true, encoding: .utf8)
            return SVGEnhancedSVGResult(url: tempURL, messages: colorOverrideResult.messages)
        } catch {
            var messages: [String] = []
            messages.append("Error creating enhanced SVG: \(error.localizedDescription)")
            return SVGEnhancedSVGResult(url: svgURL, messages: messages)
        }
    }
    
    private func applyEnhancedColorOverrides(svgString: String, variant: Variant) -> SVGColorOverrideResult? {
        let colorHex = variant.foregroundColor.hex
        let hasStyleBlock = svgString.contains("<style")
        let hasClasses = svgString.contains("class=")
        let hasMasks = svgString.contains("mask:")
        
        guard hasStyleBlock || hasClasses || hasMasks else {
            return nil
        }
        
        var modifiedSVG = svgString
        var messages: [String] = []
        let secondaryColor = variant.backgroundIsTransparent ? colorHex : (variant.backgroundColor?.hex ?? colorHex)
        var foundHexColors = false

        let backgroundNormalization = normalizeCanvasBackgroundIfNeeded(svgString: modifiedSVG)
        modifiedSVG = backgroundNormalization.svgString
        if backgroundNormalization.removedBackgroundRect {
            messages.append("🎨 Removed full-canvas source background rect")
        }
        
        let styleBlockPattern = "<style[^>]*>([\\s\\S]*?)</style>"
        if let styleRegex = try? NSRegularExpression(pattern: styleBlockPattern, options: .caseInsensitive) {
            let matches = styleRegex.matches(in: modifiedSVG, options: [], range: NSRange(location: 0, length: modifiedSVG.utf16.count))
            
            for match in matches.reversed() {
                if match.numberOfRanges > 1,
                   let styleRange = Range(match.range(at: 1), in: modifiedSVG),
                   let fullMatchRange = Range(match.range, in: modifiedSVG) {
                    let cssContent = String(modifiedSVG[styleRange])
                    let cssResult = processSimpleTwoColorCSS(cssContent: cssContent, primaryColor: colorHex, secondaryColor: secondaryColor)
                    foundHexColors = foundHexColors || cssResult.foundHexColors
                    messages.append(contentsOf: cssResult.messages)
                    let newStyleBlock = "<style>\n\(cssResult.cssString)\n</style>"
                    modifiedSVG = modifiedSVG.replacingCharacters(in: fullMatchRange, with: newStyleBlock)
                }
            }
        }
        
        modifiedSVG = processInlineFillAttributes(svgString: modifiedSVG, targetColor: colorHex)
        modifiedSVG = applyImplicitForegroundFillOverrides(svgString: modifiedSVG, targetColor: colorHex)

        if !foundHexColors {
            modifiedSVG = applyDirectForegroundOverrides(svgString: modifiedSVG, targetColor: colorHex)
            messages.append("🎨 No explicit source colors found; applied direct foreground fill override")
        }

        return SVGColorOverrideResult(svgString: modifiedSVG, messages: messages)
    }
    
    private func processSimpleTwoColorCSS(cssContent: String, primaryColor: String, secondaryColor: String) -> SVGCSSProcessingResult {
        var processedCSS = cssContent
        let hexColorPattern = "#[0-9A-Fa-f]{6}|#[0-9A-Fa-f]{3}"
        var foundColors: [String: Int] = [:]
        var messages: [String] = []
        
        do {
            let hexRegex = try NSRegularExpression(pattern: hexColorPattern, options: [])
            let matches = hexRegex.matches(in: processedCSS, options: [], range: NSRange(location: 0, length: processedCSS.utf16.count))
            
            for match in matches {
                if let range = Range(match.range, in: processedCSS) {
                    let color = String(processedCSS[range]).lowercased()
                    foundColors[color, default: 0] += 1
                }
            }
            
            let sortedColors = foundColors.sorted { $0.value > $1.value }.map { $0.key }
            var colorMapping: [String: String] = [:]
            
            if !sortedColors.isEmpty {
                colorMapping[sortedColors[0]] = primaryColor.lowercased()
            }
            if sortedColors.count >= 2 {
                colorMapping[sortedColors[1]] = secondaryColor.lowercased()
            }
            if sortedColors.count > 2 {
                for index in 2..<sortedColors.count {
                    colorMapping[sortedColors[index]] = primaryColor.lowercased()
                }
            }
            
            for (oldColor, newColor) in colorMapping {
                processedCSS = processedCSS.replacingOccurrences(
                    of: "fill: \(oldColor)",
                    with: "fill: \(newColor)",
                    options: .caseInsensitive
                )
                processedCSS = processedCSS.replacingOccurrences(
                    of: "stroke: \(oldColor)",
                    with: "stroke: \(newColor)",
                    options: .caseInsensitive
                )
                processedCSS = processedCSS.replacingOccurrences(
                    of: oldColor,
                    with: newColor,
                    options: .caseInsensitive
                )
            }
            
            let mappingInfo = colorMapping.map { "\($0.key) → \($0.value)" }.joined(separator: ", ")
            if !mappingInfo.isEmpty {
                messages.append("🎨 Color mapping: \(mappingInfo)")
            }
        } catch {
            print("Error processing CSS colors: \(error)")
            messages.append("⚠️ CSS color processing error: \(error.localizedDescription)")
        }
        
        if foundColors.isEmpty {
            messages.append("ℹ️ No hex colors found in CSS - using defaults")
        }
        
        return SVGCSSProcessingResult(
            cssString: processedCSS,
            messages: messages,
            foundHexColors: !foundColors.isEmpty
        )
    }
    
    private func processInlineFillAttributes(svgString: String, targetColor: String) -> String {
        var modifiedSVG = svgString
        
        do {
            let fillPattern = "fill=\"(#[0-9A-Fa-f]{6}|#[0-9A-Fa-f]{3})\""
            let fillRegex = try NSRegularExpression(pattern: fillPattern, options: .caseInsensitive)
            modifiedSVG = fillRegex.stringByReplacingMatches(
                in: modifiedSVG,
                options: [],
                range: NSRange(location: 0, length: modifiedSVG.utf16.count),
                withTemplate: "fill=\"\(targetColor)\""
            )
        } catch {
            print("Error processing inline fill attributes: \(error)")
        }
        
        return modifiedSVG
    }

    private func applyImplicitForegroundFillOverrides(svgString: String, targetColor: String) -> String {
        var modifiedSVG = svgString
        let elements = ["path", "rect", "circle", "ellipse", "polygon", "polyline", "text", "tspan"]

        for element in elements {
            do {
                let noPaintRegex = try NSRegularExpression(
                    pattern: "<" + element + "(?![^>]*\\bfill=)(?![^>]*\\bstroke=)([^>]*)>",
                    options: .caseInsensitive
                )
                modifiedSVG = noPaintRegex.stringByReplacingMatches(
                    in: modifiedSVG,
                    options: [],
                    range: NSRange(location: 0, length: modifiedSVG.utf16.count),
                    withTemplate: "<" + element + " fill=\"" + targetColor + "\"$1>"
                )
            } catch {
                print("Error applying implicit foreground override for \(element): \(error)")
            }
        }

        return modifiedSVG
    }

    private func applyDirectForegroundOverrides(svgString: String, targetColor: String) -> String {
        var modifiedSVG = svgString
        let elements = ["path", "rect", "circle", "ellipse", "polygon", "polyline", "text", "tspan"]

        for element in elements {
            do {
                let fillRegex = try NSRegularExpression(
                    pattern: "<" + element + "([^>]*)fill=\"(?!none)[^\"]*\"([^>]*)>",
                    options: .caseInsensitive
                )
                modifiedSVG = fillRegex.stringByReplacingMatches(
                    in: modifiedSVG,
                    options: [],
                    range: NSRange(location: 0, length: modifiedSVG.utf16.count),
                    withTemplate: "<" + element + "$1fill=\"" + targetColor + "\"$2>"
                )

                let strokeRegex = try NSRegularExpression(
                    pattern: "<" + element + "([^>]*)stroke=\"(?!none)[^\"]*\"([^>]*)>",
                    options: .caseInsensitive
                )
                modifiedSVG = strokeRegex.stringByReplacingMatches(
                    in: modifiedSVG,
                    options: [],
                    range: NSRange(location: 0, length: modifiedSVG.utf16.count),
                    withTemplate: "<" + element + "$1stroke=\"" + targetColor + "\"$2>"
                )

                let noPaintRegex = try NSRegularExpression(
                    pattern: "<" + element + "(?![^>]*\\bfill=)(?![^>]*\\bstroke=)([^>]*)>",
                    options: .caseInsensitive
                )
                modifiedSVG = noPaintRegex.stringByReplacingMatches(
                    in: modifiedSVG,
                    options: [],
                    range: NSRange(location: 0, length: modifiedSVG.utf16.count),
                    withTemplate: "<" + element + " fill=\"" + targetColor + "\"$1>"
                )
            } catch {
                print("Error applying direct foreground override for \(element): \(error)")
            }
        }

        return modifiedSVG
    }

    private func normalizeCanvasBackgroundIfNeeded(svgString: String) -> SVGBackgroundNormalizationResult {
        guard let canvasSize = svgDimensions(from: svgString) else {
            return SVGBackgroundNormalizationResult(svgString: svgString, removedBackgroundRect: false)
        }

        guard let rectRegex = try? NSRegularExpression(pattern: "<rect\\b([^>]*)/?>", options: .caseInsensitive) else {
            return SVGBackgroundNormalizationResult(svgString: svgString, removedBackgroundRect: false)
        }

        let matches = rectRegex.matches(
            in: svgString,
            options: [],
            range: NSRange(location: 0, length: svgString.utf16.count)
        )

        guard !matches.isEmpty else {
            return SVGBackgroundNormalizationResult(svgString: svgString, removedBackgroundRect: false)
        }

        let paintableElementCount = paintableElementMatchCount(in: svgString)
        guard paintableElementCount > 1 else {
            return SVGBackgroundNormalizationResult(svgString: svgString, removedBackgroundRect: false)
        }

        var candidateRanges: [Range<String.Index>] = []

        for match in matches {
            guard match.numberOfRanges > 1,
                  let attributeRange = Range(match.range(at: 1), in: svgString),
                  let fullRange = Range(match.range, in: svgString) else {
                continue
            }

            let attributes = parseAttributes(from: String(svgString[attributeRange]))
            if isFullCanvasRect(attributes: attributes, canvasSize: canvasSize) {
                candidateRanges.append(fullRange)
            }
        }

        guard !candidateRanges.isEmpty, paintableElementCount > candidateRanges.count else {
            return SVGBackgroundNormalizationResult(svgString: svgString, removedBackgroundRect: false)
        }

        var normalizedSVG = svgString
        for range in candidateRanges.sorted(by: { $0.lowerBound > $1.lowerBound }) {
            normalizedSVG.removeSubrange(range)
        }

        return SVGBackgroundNormalizationResult(svgString: normalizedSVG, removedBackgroundRect: true)
    }

    private func svgDimensions(from svgString: String) -> CGSize? {
        let viewBoxPattern = "viewBox=\"([0-9.\\- ]+)\""
        if let viewBoxRegex = try? NSRegularExpression(pattern: viewBoxPattern, options: .caseInsensitive),
           let match = viewBoxRegex.firstMatch(in: svgString, options: [], range: NSRange(location: 0, length: svgString.utf16.count)),
           let range = Range(match.range(at: 1), in: svgString) {
            let components = svgString[range].split(separator: " ").compactMap { Double($0) }
            if components.count == 4 {
                return CGSize(width: components[2], height: components[3])
            }
        }

        let widthPattern = "width=\"([0-9.]+%?)\""
        let heightPattern = "height=\"([0-9.]+%?)\""

        guard let width = firstMatchedLength(pattern: widthPattern, in: svgString, relativeTo: 1000),
              let height = firstMatchedLength(pattern: heightPattern, in: svgString, relativeTo: 1000) else {
            return nil
        }

        return CGSize(width: width, height: height)
    }

    private func firstMatchedLength(pattern: String, in svgString: String, relativeTo referenceDimension: Double) -> Double? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
              let match = regex.firstMatch(in: svgString, options: [], range: NSRange(location: 0, length: svgString.utf16.count)),
              let range = Range(match.range(at: 1), in: svgString) else {
            return nil
        }

        return parseLength(String(svgString[range]), relativeTo: referenceDimension)
    }

    private func paintableElementMatchCount(in svgString: String) -> Int {
        guard let regex = try? NSRegularExpression(
            pattern: "<(?:path|rect|circle|ellipse|polygon|polyline|text|tspan)\\b",
            options: .caseInsensitive
        ) else {
            return 0
        }

        return regex.numberOfMatches(in: svgString, options: [], range: NSRange(location: 0, length: svgString.utf16.count))
    }

    private func parseAttributes(from attributeString: String) -> [String: String] {
        guard let regex = try? NSRegularExpression(
            pattern: "([A-Za-z_:][A-Za-z0-9_:\\-]*)\\s*=\\s*\"([^\"]*)\"",
            options: .caseInsensitive
        ) else {
            return [:]
        }

        let matches = regex.matches(
            in: attributeString,
            options: [],
            range: NSRange(location: 0, length: attributeString.utf16.count)
        )

        var attributes: [String: String] = [:]
        for match in matches {
            guard match.numberOfRanges > 2,
                  let keyRange = Range(match.range(at: 1), in: attributeString),
                  let valueRange = Range(match.range(at: 2), in: attributeString) else {
                continue
            }

            attributes[String(attributeString[keyRange]).lowercased()] = String(attributeString[valueRange])
        }

        return attributes
    }

    private func isFullCanvasRect(attributes: [String: String], canvasSize: CGSize) -> Bool {
        guard let width = parseLength(attributes["width"], relativeTo: canvasSize.width),
              let height = parseLength(attributes["height"], relativeTo: canvasSize.height) else {
            return false
        }

        let x = parseLength(attributes["x"], relativeTo: canvasSize.width) ?? 0
        let y = parseLength(attributes["y"], relativeTo: canvasSize.height) ?? 0
        let widthTolerance = max(0.5, canvasSize.width * 0.01)
        let heightTolerance = max(0.5, canvasSize.height * 0.01)

        return abs(x) <= widthTolerance &&
            abs(y) <= heightTolerance &&
            abs(width - canvasSize.width) <= widthTolerance &&
            abs(height - canvasSize.height) <= heightTolerance
    }

    private func parseLength(_ rawValue: String?, relativeTo referenceDimension: Double) -> Double? {
        guard let rawValue else {
            return nil
        }

        let trimmedValue = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedValue.hasSuffix("%") {
            let numericValue = trimmedValue.dropLast()
            guard let percent = Double(numericValue) else {
                return nil
            }
            return (percent / 100.0) * referenceDimension
        }

        return Double(trimmedValue)
    }
}
