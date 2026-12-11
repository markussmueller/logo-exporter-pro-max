import Foundation

enum ExportFormat: String, CaseIterable, Identifiable, Codable, Sendable {
    case png = "PNG"
    case jpg = "JPG"
    case svg = "SVG"
    case pdf = "PDF"
    
    var id: String { rawValue }
}

enum ExportResolution: String, CaseIterable, Identifiable, Codable, Sendable {
    case res1000 = "1000px"
    case res2000 = "2000px"
    case res4000 = "4000px"
    
    var id: String { rawValue }
    
    var pixels: Int {
        switch self {
        case .res1000: 1000
        case .res2000: 2000
        case .res4000: 4000
        }
    }
}

enum ExportLanguage: String, CaseIterable, Identifiable, Codable, Sendable {
    case english
    case german

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .english:
            "English"
        case .german:
            "Deutsch"
        }
    }
}

struct ExportOptions: Codable, Sendable {
    var selectedFormats: Set<ExportFormat> = [.png, .jpg, .svg, .pdf]
    var selectedResolutions: Set<ExportResolution> = [.res2000]
    var includeWebAndSocialAssets = true
    var exportLanguage: ExportLanguage = .german

    private enum CodingKeys: String, CodingKey {
        case selectedFormats
        case selectedResolutions
        case includeWebAndSocialAssets
        case exportLanguage
    }

    init(
        selectedFormats: Set<ExportFormat> = [.png, .jpg, .svg, .pdf],
        selectedResolutions: Set<ExportResolution> = [.res2000],
        includeWebAndSocialAssets: Bool = true,
        exportLanguage: ExportLanguage = .german
    ) {
        self.selectedFormats = selectedFormats
        self.selectedResolutions = selectedResolutions
        self.includeWebAndSocialAssets = includeWebAndSocialAssets
        self.exportLanguage = exportLanguage
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        selectedFormats = try container.decodeIfPresent(
            Set<ExportFormat>.self,
            forKey: .selectedFormats
        ) ?? [.png, .jpg, .svg, .pdf]
        selectedResolutions = try container.decodeIfPresent(
            Set<ExportResolution>.self,
            forKey: .selectedResolutions
        ) ?? [.res2000]
        includeWebAndSocialAssets = try container.decodeIfPresent(
            Bool.self,
            forKey: .includeWebAndSocialAssets
        ) ?? true
        exportLanguage = try container.decodeIfPresent(
            ExportLanguage.self,
            forKey: .exportLanguage
        ) ?? .german
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(selectedFormats, forKey: .selectedFormats)
        try container.encode(selectedResolutions, forKey: .selectedResolutions)
        try container.encode(includeWebAndSocialAssets, forKey: .includeWebAndSocialAssets)
        try container.encode(exportLanguage, forKey: .exportLanguage)
    }
}
