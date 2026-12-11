import Foundation

struct BrandColor: Identifiable, Codable, Equatable, Hashable, Sendable {
    let id: UUID
    var name: String
    var hex: String
    /// Print value from the brand guide. Without it, print files fall back to an automatic conversion.
    var cmyk: CMYKColor?

    init(name: String, hex: String, cmyk: CMYKColor? = nil) {
        self.id = UUID()
        self.name = name
        self.hex = hex
        self.cmyk = cmyk
    }

    /// Hex → brand CMYK for every colour that has a print value.
    static func cmykByHex(_ brandColors: [BrandColor]) -> [String: CMYKColor] {
        var lookup: [String: CMYKColor] = [:]
        for brandColor in brandColors {
            if let cmyk = brandColor.cmyk, cmyk.isValid {
                lookup[PrintColorMapper.normalizedHex(brandColor.hex)] = cmyk
            }
        }
        return lookup
    }
}
