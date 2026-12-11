import Foundation

/// Represents a user-supplied SVG together with its intended asset role.
/// This will later live in the document model, but for v0 we keep it simple.
struct SourceSVG: Identifiable, Codable, Equatable, Sendable {
    private enum CodingKeys: String, CodingKey {
        case id
        case url
        case assetRole
        case orientation
        case containsLiveText
    }

    let id: UUID
    let url: URL
    var assetRole: AssetRole
    let containsLiveText: Bool

    init(url: URL, assetRole: AssetRole, containsLiveText: Bool? = nil) {
        self.id = UUID()
        self.url = url
        self.assetRole = assetRole
        self.containsLiveText = containsLiveText ?? Self.containsLiveText(at: url)
    }
    
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        url = try container.decode(URL.self, forKey: .url)
        assetRole = try container.decodeIfPresent(AssetRole.self, forKey: .assetRole)
            ?? container.decode(AssetRole.self, forKey: .orientation)
        containsLiveText = try container.decodeIfPresent(Bool.self, forKey: .containsLiveText)
            ?? Self.containsLiveText(at: url)
    }
    
    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(url, forKey: .url)
        try container.encode(assetRole, forKey: .assetRole)
        try container.encode(containsLiveText, forKey: .containsLiveText)
    }

    static func containsLiveText(at url: URL) -> Bool {
        guard let data = try? Data(contentsOf: url) else {
            return false
        }

        return containsLiveText(in: data)
    }

    static func containsLiveText(in data: Data) -> Bool {
        let utf8Markup = String(decoding: data, as: UTF8.self).lowercased()
        if utf8Markup.contains("<text") || utf8Markup.contains("<tspan") {
            return true
        }

        guard let utf16Markup = String(data: data, encoding: .utf16)?.lowercased() else {
            return false
        }

        return utf16Markup.contains("<text") || utf16Markup.contains("<tspan")
    }
} 
