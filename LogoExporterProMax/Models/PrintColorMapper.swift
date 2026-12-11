import Foundation

/// A print colour as the brand guide states it, in percent (0–100 per channel).
struct CMYKColor: Codable, Equatable, Hashable, Sendable {
    var c: Double
    var m: Double
    var y: Double
    var k: Double

    static let black = CMYKColor(c: 0, m: 0, y: 0, k: 100)
    static let paperWhite = CMYKColor(c: 0, m: 0, y: 0, k: 0)

    var isValid: Bool {
        [c, m, y, k].allSatisfy { $0 >= 0 && $0 <= 100 }
    }

    /// `0.16 0 0.01 0.27 setcmykcolor`
    var postScriptOperator: String {
        let parts = [c, m, y, k].map { Self.format($0 / 100) }
        return parts.joined(separator: " ") + " setcmykcolor"
    }

    private static func format(_ value: Double) -> String {
        var text = String(format: "%.4f", locale: Locale(identifier: "en_US_POSIX"), value)
        while text.contains("."), text.hasSuffix("0") { text.removeLast() }
        if text.hasSuffix(".") { text.removeLast() }
        return text
    }
}

/// Swaps the RGB and grey colour operators of an Inkscape EPS for exact CMYK values.
///
/// Why: converting RGB to CMYK through a colour profile gives values that differ from the
/// brand guide and turns pure black into four-colour black. Writing the CMYK numbers into
/// the file means the PDF holds exactly what the brand guide states.
enum PrintColorMapper {
    struct Result: Equatable, Sendable {
        var eps: String
        /// Hex colours that were written as exact CMYK.
        var mappedHexes: [String]
        /// Hex colours with no known CMYK value; they stay RGB and get profile-converted later.
        var unmappedHexes: [String]
    }

    static func normalizedHex(_ hex: String) -> String {
        var value = hex.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if value.hasPrefix("#") { value.removeFirst() }
        if value.count == 3 {
            value = value.map { "\($0)\($0)" }.joined()
        }
        return "#" + value
    }

    /// CMYK for a hex colour: the brand value when there is one, K-only for pure black, no ink for pure white.
    static func cmyk(forHex hex: String, brandCMYKByHex: [String: CMYKColor]) -> CMYKColor? {
        let key = normalizedHex(hex)
        if let brandValue = brandCMYKByHex[key] {
            return brandValue
        }
        switch key {
        case "#000000": return .black
        case "#FFFFFF": return .paperWhite
        default: return nil
        }
    }

    static func normalizedLookup(_ brandCMYKByHex: [String: CMYKColor]) -> [String: CMYKColor] {
        var lookup: [String: CMYKColor] = [:]
        for (hex, cmyk) in brandCMYKByHex where cmyk.isValid {
            lookup[normalizedHex(hex)] = cmyk
        }
        return lookup
    }

    static func rewrite(
        eps: String,
        brandCMYKByHex: [String: CMYKColor],
        hiResBoundingBox: CGSize? = nil
    ) -> Result {
        let lookup = normalizedLookup(brandCMYKByHex)
        var mapped: [String] = []
        var unmapped: [String] = []

        func note(_ hex: String, isMapped: Bool) {
            if isMapped {
                if !mapped.contains(hex) { mapped.append(hex) }
            } else if !unmapped.contains(hex) {
                unmapped.append(hex)
            }
        }

        let number = "(-?(?:\\d+\\.?\\d*|\\.\\d+))"
        var output = eps

        // `r g b rg` (fill) and `r g b RG` (stroke)
        output = replacing(
            pattern: "(?m)(^|[ \\t])\(number) \(number) \(number) (rg|RG)(?=[ \\t]*$)",
            in: output
        ) { groups in
            guard let red = Double(groups[2]), let green = Double(groups[3]), let blue = Double(groups[4]) else {
                return nil
            }
            let hex = hexString(red: red, green: green, blue: blue)
            guard let cmyk = cmyk(forHex: hex, brandCMYKByHex: lookup) else {
                note(hex, isMapped: false)
                return nil
            }
            note(hex, isMapped: true)
            return groups[1] + cmyk.postScriptOperator
        }

        // `v g` (fill) and `v G` (stroke): Inkscape writes neutral colours such as black as grey.
        output = replacing(
            pattern: "(?m)(^|[ \\t])\(number) (g|G)(?=[ \\t]*$)",
            in: output
        ) { groups in
            guard let grey = Double(groups[2]) else {
                return nil
            }
            let hex = hexString(red: grey, green: grey, blue: grey)
            guard let cmyk = cmyk(forHex: hex, brandCMYKByHex: lookup) else {
                note(hex, isMapped: false)
                return nil
            }
            note(hex, isMapped: true)
            return groups[1] + cmyk.postScriptOperator
        }

        if let hiResBoundingBox {
            output = insertingHiResBoundingBox(hiResBoundingBox, into: output)
        }

        return Result(eps: output, mappedHexes: mapped, unmappedHexes: unmapped)
    }

    // MARK: - Helpers

    private static func hexString(red: Double, green: Double, blue: Double) -> String {
        func channel(_ value: Double) -> Int {
            min(max(Int((value * 255).rounded()), 0), 255)
        }
        return String(format: "#%02X%02X%02X", channel(red), channel(green), channel(blue))
    }

    /// The EPS header only carries a whole-point bounding box, which would add a sliver of
    /// empty page. The high-resolution box keeps the page exactly as large as the artwork.
    private static func insertingHiResBoundingBox(_ size: CGSize, into eps: String) -> String {
        guard !eps.contains("%%HiResBoundingBox:"),
              let range = eps.range(of: "(?m)^%%BoundingBox:.*$", options: .regularExpression) else {
            return eps
        }
        let posix = Locale(identifier: "en_US_POSIX")
        let line = String(format: "\n%%%%HiResBoundingBox: 0 0 %.5f %.5f", locale: posix, size.width, size.height)
        var output = eps
        output.insert(contentsOf: line, at: range.upperBound)
        return output
    }

    private static func replacing(
        pattern: String,
        in text: String,
        transform: ([String]) -> String?
    ) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern) else {
            return text
        }
        let source = text as NSString
        var output = ""
        var cursor = 0
        for match in regex.matches(in: text, range: NSRange(location: 0, length: source.length)) {
            let groups = (0..<match.numberOfRanges).map { index -> String in
                let range = match.range(at: index)
                return range.location == NSNotFound ? "" : source.substring(with: range)
            }
            output += source.substring(with: NSRange(location: cursor, length: match.range.location - cursor))
            output += transform(groups) ?? groups[0]
            cursor = match.range.location + match.range.length
        }
        output += source.substring(from: cursor)
        return output
    }
}
