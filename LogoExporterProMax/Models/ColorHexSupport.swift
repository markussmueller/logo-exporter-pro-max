import AppKit
import Foundation
import SwiftUI

extension String {
    static func formatHexInput(_ input: String) -> String {
        var cleaned = input.uppercased()
        
        cleaned = cleaned.replacingOccurrences(of: "[^#0-9A-F]", with: "", options: .regularExpression)
        
        if !cleaned.hasPrefix("#") {
            cleaned = "#" + cleaned
        }
        
        if cleaned.count > 7 {
            cleaned = String(cleaned.prefix(7))
        }
        
        return cleaned
    }
    
    static func isValidHexColor(_ input: String) -> Bool {
        let pattern = "^#(?:[0-9A-F]{3}|[0-9A-F]{6})$"
        return input.range(of: pattern, options: .regularExpression) != nil
    }
}

extension Color {
    static func preview(hex: String, fallback: Color = .gray) -> Color {
        String.isValidHexColor(hex) ? Color(hex: hex) : fallback
    }
    
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let r, g, b: UInt64
        
        switch hex.count {
        case 3:
            (r, g, b) = ((int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6:
            (r, g, b) = (int >> 16, int >> 8 & 0xFF, int & 0xFF)
        default:
            (r, g, b) = (0, 0, 0)
        }
        
        self.init(
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue: Double(b) / 255,
            opacity: 1
        )
    }
}

extension NSColor {
    convenience init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        
        switch hex.count {
        case 3:
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6:
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8:
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            (a, r, g, b) = (255, 0, 0, 0)
        }
        
        self.init(
            srgbRed: CGFloat(r) / 255,
            green: CGFloat(g) / 255,
            blue: CGFloat(b) / 255,
            alpha: CGFloat(a) / 255
        )
    }
}
