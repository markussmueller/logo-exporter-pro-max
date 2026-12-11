import Foundation

struct SVGColorAnalysis: Equatable, Sendable {
    var filename: String = ""
    var isComplex: Bool = false
    var hasStyleBlock: Bool = false
    var hasClasses: Bool = false
    var hasMasks: Bool = false
    var cssColors: [String] = []
    var inlineColors: [String] = []
    var allColors: Set<String> = []
    
    var processingMethod: String {
        isComplex ? "Enhanced CSS Processing" : "Simple Fill Replacement"
    }
    
    var complexityDescription: String {
        guard isComplex else {
            return "Simple SVG"
        }
        
        var features: [String] = []
        if hasStyleBlock { features.append("CSS Styles") }
        if hasClasses { features.append("CSS Classes") }
        if hasMasks { features.append("Masks") }
        
        return "Complex SVG (\(features.joined(separator: ", ")))"
    }
}

struct SVGDrawingSource: Sendable {
    var svgString: String
    var dimensions: CGSize
}

enum SVGDocumentInspector {
    private static let drawingSourceLock = NSLock()
    private static var drawingSourceCache: [String: SVGDrawingSource] = [:]

    static func dimensions(from url: URL) -> CGSize {
        do {
            let svgData = try Data(contentsOf: url)
            guard let svgString = String(data: svgData, encoding: .utf8) else {
                return CGSize(width: 1000, height: 1000)
            }
            
            let pattern = "viewBox=\"([0-9.\\- ]+)\""
            if let regex = try? NSRegularExpression(pattern: pattern, options: []),
               let match = regex.firstMatch(in: svgString, options: [], range: NSRange(location: 0, length: svgString.utf16.count)),
               let range = Range(match.range(at: 1), in: svgString) {
                let comps = svgString[range].split(separator: " ").compactMap { Double($0) }
                if comps.count == 4 {
                    return CGSize(width: comps[2], height: comps[3])
                }
            }
            
            let widthPattern = "width=\"([0-9.]+)\""
            let heightPattern = "height=\"([0-9.]+)\""
            
            var width: Double = 1000
            var height: Double = 1000
            
            if let widthRegex = try? NSRegularExpression(pattern: widthPattern, options: []),
               let widthMatch = widthRegex.firstMatch(in: svgString, options: [], range: NSRange(location: 0, length: svgString.utf16.count)),
               let widthRange = Range(widthMatch.range(at: 1), in: svgString) {
                width = Double(svgString[widthRange]) ?? 1000
            }
            
            if let heightRegex = try? NSRegularExpression(pattern: heightPattern, options: []),
               let heightMatch = heightRegex.firstMatch(in: svgString, options: [], range: NSRange(location: 0, length: svgString.utf16.count)),
               let heightRange = Range(heightMatch.range(at: 1), in: svgString) {
                height = Double(svgString[heightRange]) ?? 1000
            }
            
            return CGSize(width: width, height: height)
        } catch {
            return CGSize(width: 1000, height: 1000)
        }
    }

    static func drawingSource(from url: URL) -> SVGDrawingSource? {
        let cacheKey = url.path

        drawingSourceLock.lock()
        if let cached = drawingSourceCache[cacheKey] {
            drawingSourceLock.unlock()
            return cached
        }
        drawingSourceLock.unlock()

        guard let inkscapeURL = InkscapeTool.findExecutable() else {
            return nil
        }

        let normalizedURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString + "_drawing_source.svg")
        defer { try? FileManager.default.removeItem(at: normalizedURL) }

        guard InkscapeTool.exportPlainSVG(
            svgURL: url,
            outputURL: normalizedURL,
            area: .drawing,
            executableURL: inkscapeURL
        ) else {
            return nil
        }

        guard let svgString = try? String(contentsOf: normalizedURL, encoding: .utf8) else {
            return nil
        }

        let normalizedSource = SVGDrawingSource(
            svgString: svgString,
            dimensions: dimensions(from: normalizedURL)
        )

        drawingSourceLock.lock()
        drawingSourceCache[cacheKey] = normalizedSource
        drawingSourceLock.unlock()

        return normalizedSource
    }

    static func drawingDimensions(from url: URL) -> CGSize? {
        drawingSource(from: url)?.dimensions
    }
    
    static func analyzeColors(from url: URL) -> SVGColorAnalysis? {
        do {
            let svgData = try Data(contentsOf: url)
            guard let svgString = String(data: svgData, encoding: .utf8) else { return nil }
            
            var analysis = SVGColorAnalysis()
            analysis.filename = url.lastPathComponent
            analysis.hasStyleBlock = svgString.contains("<style")
            analysis.hasClasses = svgString.contains("class=")
            analysis.hasMasks = svgString.contains("mask:")
            analysis.isComplex = analysis.hasStyleBlock || analysis.hasClasses || analysis.hasMasks
            
            if analysis.hasStyleBlock {
                let styleBlockPattern = "<style[^>]*>([\\s\\S]*?)</style>"
                if let styleRegex = try? NSRegularExpression(pattern: styleBlockPattern, options: .caseInsensitive),
                   let match = styleRegex.firstMatch(in: svgString, options: [], range: NSRange(location: 0, length: svgString.utf16.count)),
                   match.numberOfRanges > 1,
                   let styleRange = Range(match.range(at: 1), in: svgString) {
                    let cssContent = String(svgString[styleRange])
                    analysis.cssColors = extractColorsFromCSS(cssContent)
                }
            }
            
            analysis.inlineColors = extractColorsFromSVGAttributes(svgString)
            analysis.allColors = Set(analysis.cssColors).union(Set(analysis.inlineColors))
            
            return analysis
        } catch {
            print("Error analyzing SVG colors: \(error)")
            return nil
        }
    }
    
    private static func extractColorsFromCSS(_ cssContent: String) -> [String] {
        var colors: [String] = []
        let hexColorPattern = "#[0-9A-Fa-f]{6}|#[0-9A-Fa-f]{3}"
        
        do {
            let hexRegex = try NSRegularExpression(pattern: hexColorPattern, options: [])
            let matches = hexRegex.matches(in: cssContent, options: [], range: NSRange(location: 0, length: cssContent.utf16.count))
            
            for match in matches {
                if let range = Range(match.range, in: cssContent) {
                    let color = String(cssContent[range]).lowercased()
                    if !colors.contains(color) {
                        colors.append(color)
                    }
                }
            }
        } catch {
            print("Error extracting CSS colors: \(error)")
        }
        
        return colors
    }
    
    private static func extractColorsFromSVGAttributes(_ svgString: String) -> [String] {
        var colors: [String] = []
        let fillPattern = "fill=\"(#[0-9A-Fa-f]{6}|#[0-9A-Fa-f]{3})\""
        
        do {
            let fillRegex = try NSRegularExpression(pattern: fillPattern, options: .caseInsensitive)
            let matches = fillRegex.matches(in: svgString, options: [], range: NSRange(location: 0, length: svgString.utf16.count))
            
            for match in matches {
                if match.numberOfRanges > 1,
                   let colorRange = Range(match.range(at: 1), in: svgString) {
                    let color = String(svgString[colorRange]).lowercased()
                    if !colors.contains(color) {
                        colors.append(color)
                    }
                }
            }
        } catch {
            print("Error extracting inline colors: \(error)")
        }
        
        return colors
    }
}
