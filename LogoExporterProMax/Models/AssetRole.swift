import Foundation

enum WordmarkNamingStyle: String, Codable, Sendable {
    case specific
    case generic
}

enum AssetRole: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case icon
    case horizontal
    case vertical
    case pattern1
    case pattern2
    case pattern3
    case pattern4
    
    var id: String { rawValue }

    static var primaryBrandAssets: [AssetRole] {
        [.icon, .horizontal, .vertical]
    }

    static var patternAssets: [AssetRole] {
        [.pattern1, .pattern2, .pattern3, .pattern4]
    }

    var isPrimaryBrandAsset: Bool {
        Self.primaryBrandAssets.contains(self)
    }

    var isPatternAsset: Bool {
        Self.patternAssets.contains(self)
    }

    var isLogo: Bool {
        self == .horizontal || self == .vertical
    }
    
    var displayName: String {
        switch self {
        case .icon: "Icon"
        case .horizontal: "Horizontal"
        case .vertical: "Vertical"
        case .pattern1: "Pattern 1"
        case .pattern2: "Pattern 2"
        case .pattern3: "Pattern 3"
        case .pattern4: "Pattern 4"
        }
    }
    
    var folderComponents: [String] {
        folderComponents(wordmarkNamingStyle: .specific)
    }

    func folderComponents(
        wordmarkNamingStyle: WordmarkNamingStyle = .specific,
        singleLogoPackage: Bool = false
    ) -> [String] {
        switch self {
        case .icon:
            ["01 Logo & Icon", "02 Icon"]
        case .horizontal:
            if singleLogoPackage {
                wordmarkNamingStyle == .generic
                    ? ["01 Logo"]
                    : ["01 Logo", "01 Horizontal"]
            } else {
                wordmarkNamingStyle == .generic
                    ? ["01 Logo & Icon", "01 Logo"]
                    : ["01 Logo & Icon", "01 Logo", "01 Horizontal"]
            }
        case .vertical:
            if singleLogoPackage {
                wordmarkNamingStyle == .generic
                    ? ["01 Logo"]
                    : ["01 Logo", "02 Vertical"]
            } else {
                wordmarkNamingStyle == .generic
                    ? ["01 Logo & Icon", "01 Logo"]
                    : ["01 Logo & Icon", "01 Logo", "02 Vertical"]
            }
        case .pattern1:
            ["03 Patterns", "01 Pattern 1"]
        case .pattern2:
            ["03 Patterns", "02 Pattern 2"]
        case .pattern3:
            ["03 Patterns", "03 Pattern 3"]
        case .pattern4:
            ["03 Patterns", "04 Pattern 4"]
        }
    }
    
    func filenameComponent(wordmarkNamingStyle: WordmarkNamingStyle = .specific) -> String {
        switch self {
        case .icon:
            "icon"
        case .horizontal:
            wordmarkNamingStyle == .generic ? "logo" : "horizontal_logo"
        case .vertical:
            wordmarkNamingStyle == .generic ? "logo" : "vertical_logo"
        case .pattern1:
            "pattern_1"
        case .pattern2:
            "pattern_2"
        case .pattern3:
            "pattern_3"
        case .pattern4:
            "pattern_4"
        }
    }
}
