import Foundation

struct ColorVariant: Identifiable, Codable, Equatable, Sendable {
    let id: UUID
    var name: String
    var foregroundColor: String
    var backgroundColor: String
    var backgroundIsTransparent: Bool
    var foregroundColorName: String?
    
    init(
        name: String,
        foregroundColor: String,
        backgroundColor: String = "#FFFFFF",
        backgroundIsTransparent: Bool = true,
        foregroundColorName: String? = nil
    ) {
        self.id = UUID()
        self.name = name
        self.foregroundColor = foregroundColor
        self.backgroundColor = backgroundColor
        self.backgroundIsTransparent = backgroundIsTransparent
        self.foregroundColorName = foregroundColorName
    }
    
    private init(
        id: UUID,
        name: String,
        foregroundColor: String,
        backgroundColor: String,
        backgroundIsTransparent: Bool,
        foregroundColorName: String?
    ) {
        self.id = id
        self.name = name
        self.foregroundColor = foregroundColor
        self.backgroundColor = backgroundColor
        self.backgroundIsTransparent = backgroundIsTransparent
        self.foregroundColorName = foregroundColorName
    }
    
    func updated(
        name: String? = nil,
        foregroundColor: String? = nil,
        backgroundColor: String? = nil,
        backgroundIsTransparent: Bool? = nil,
        foregroundColorName: String? = nil
    ) -> ColorVariant {
        ColorVariant(
            id: id,
            name: name ?? self.name,
            foregroundColor: foregroundColor ?? self.foregroundColor,
            backgroundColor: backgroundColor ?? self.backgroundColor,
            backgroundIsTransparent: backgroundIsTransparent ?? self.backgroundIsTransparent,
            foregroundColorName: foregroundColorName ?? self.foregroundColorName
        )
    }
}
