import Foundation
import SwiftUI

struct Variant: Identifiable, Codable, Equatable, Sendable {
    let id: UUID
    let svgID: UUID // Link to SourceSVG
    var foregroundColor: ColorData
    var backgroundColor: ColorData?
    var backgroundIsTransparent: Bool

    struct ColorData: Codable, Equatable, Sendable {
        var hex: String // e.g. "#FF0000"
        var name: String?
    }

    init(svgID: UUID, foregroundColor: ColorData, backgroundColor: ColorData? = nil, backgroundIsTransparent: Bool = true) {
        self.id = UUID()
        self.svgID = svgID
        self.foregroundColor = foregroundColor
        self.backgroundColor = backgroundColor
        self.backgroundIsTransparent = backgroundIsTransparent
    }
} 
