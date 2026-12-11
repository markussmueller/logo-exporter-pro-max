import Foundation

/// What the logo exporter takes from a brand file: the brand colours with their print
/// values, the logo clear space, and the list of logo files it holds.
///
/// A brand file is JSON with a list of design tokens, optionally inside a `result` object.
/// The README describes the format.
struct BrandFileImport: Equatable, Sendable {
    struct LogoAsset: Equatable, Sendable, Encodable {
        var key: String
        var displayName: String
        var variant: String?
    }

    var brandName: String?
    var brandColors: [BrandColor]
    /// Clear space on each side as a share of the logo height.
    var clearSpaceRatio: Double?
    var logoAssets: [LogoAsset]

    enum ImportError: LocalizedError, Equatable {
        case notJSON
        case notABrandFile
        case noColors

        var errorDescription: String? {
            switch self {
            case .notJSON:
                "The file is not valid JSON."
            case .notABrandFile:
                "The file is not a brand file (no tokens found)."
            case .noColors:
                "The brand file holds no colours."
            }
        }
    }

    static func load(contentsOf url: URL) throws -> BrandFileImport {
        try load(from: Data(contentsOf: url))
    }

    static func load(from data: Data) throws -> BrandFileImport {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw ImportError.notJSON
        }

        let root = (json["result"] as? [String: Any]) ?? json
        guard let tokens = root["tokens"] as? [[String: Any]] else {
            throw ImportError.notABrandFile
        }

        var brandColors: [BrandColor] = []
        var clearSpaceRatio: Double?

        let orderedTokens = tokens.sorted {
            (number($0["displayOrder"]) ?? .greatestFiniteMagnitude)
                < (number($1["displayOrder"]) ?? .greatestFiniteMagnitude)
        }

        for token in orderedTokens {
            let type = token["type"] as? String
            let key = (token["key"] as? String) ?? ""

            if type == "color", let value = token["value"] as? [String: Any], let rawHex = value["hex"] as? String {
                let hex = PrintColorMapper.normalizedHex(rawHex)
                guard String.isValidHexColor(hex) else {
                    continue
                }
                let label = (token["label"] as? String) ?? key
                brandColors.append(BrandColor(name: label, hex: hex, cmyk: cmyk(from: value["cmyk"])))
            } else if type == "number", key.contains("clear-space-ratio"), let ratio = number(token["value"]) {
                if ratio >= 0, ratio <= 2 {
                    clearSpaceRatio = ratio
                }
            }
        }

        guard !brandColors.isEmpty else {
            throw ImportError.noColors
        }

        let assets = (root["assets"] as? [[String: Any]]) ?? []
        let logoAssets = assets.compactMap { asset -> LogoAsset? in
            guard asset["type"] as? String == "logo", let key = asset["key"] as? String else {
                return nil
            }
            return LogoAsset(
                key: key,
                displayName: (asset["displayName"] as? String) ?? key,
                variant: asset["variant"] as? String
            )
        }

        let system = root["system"] as? [String: Any]
        return BrandFileImport(
            brandName: system?["name"] as? String,
            brandColors: brandColors,
            clearSpaceRatio: clearSpaceRatio,
            logoAssets: logoAssets
        )
    }

    /// Adds the brand file colours to an existing list. A colour that is already there (same
    /// hex) keeps its place and name and takes the brand file's print value.
    func merging(into existing: [BrandColor]) -> [BrandColor] {
        var merged = existing
        for imported in brandColors {
            let importedHex = PrintColorMapper.normalizedHex(imported.hex)
            if let index = merged.firstIndex(where: { PrintColorMapper.normalizedHex($0.hex) == importedHex }) {
                if let cmyk = imported.cmyk {
                    merged[index].cmyk = cmyk
                }
            } else {
                merged.append(imported)
            }
        }
        return merged
    }

    // MARK: - Helpers

    private static func cmyk(from value: Any?) -> CMYKColor? {
        guard let value = value as? [String: Any],
              let c = number(value["c"]), let m = number(value["m"]),
              let y = number(value["y"]), let k = number(value["k"]) else {
            return nil
        }
        let cmyk = CMYKColor(c: c, m: m, y: y, k: k)
        return cmyk.isValid ? cmyk : nil
    }

    private static func number(_ value: Any?) -> Double? {
        // JSON booleans also bridge to NSNumber; they are not numbers here.
        guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() else {
            return nil
        }
        return number.doubleValue
    }
}
