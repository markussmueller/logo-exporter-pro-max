import Foundation

enum WebExportAppearance: CaseIterable, Sendable, Equatable {
    case lightMode
    case darkMode

    var filenameComponent: String {
        switch self {
        case .lightMode:
            "light-mode"
        case .darkMode:
            "dark-mode"
        }
    }

    var displayName: String {
        switch self {
        case .lightMode:
            "light mode"
        case .darkMode:
            "dark mode"
        }
    }
}

enum WebCoverResolution: Sendable, Equatable {
    case upload
    case master2x
    case master4x
}

enum WebExportKind: Sendable, Equatable {
    case faviconAdaptiveSVG
    case faviconSVG(WebExportAppearance)
    case faviconPNG(WebExportAppearance, size: Int)
    case faviconICO
    case safariPinnedTabSVG
    case appleTouchIcon(size: Int)
    case webclip(size: Int)
    case manifestIcon(size: Int, maskable: Bool)
    case socialProfile(WebExportAppearance)
    case openGraph(WebExportAppearance)
    case websiteManifest
    case websiteHeadSnippet
    case facebookCover(WebCoverResolution)
    case linkedInProfileCover(WebCoverResolution)
    case linkedInPageCover(WebCoverResolution)

    var folderComponents: [String] {
        switch self {
        case .faviconAdaptiveSVG, .faviconSVG, .faviconPNG, .faviconICO, .safariPinnedTabSVG:
            ["02 Web & Social", "01 Favicons"]
        case .appleTouchIcon, .webclip, .manifestIcon:
            ["02 Web & Social", "02 App Icons"]
        case .socialProfile:
            ["02 Web & Social", "03 Profile Images"]
        case .openGraph:
            ["02 Web & Social", "04 Open Graph"]
        case .websiteManifest, .websiteHeadSnippet:
            ["02 Web & Social", "05 Website Snippet"]
        case .facebookCover, .linkedInProfileCover, .linkedInPageCover:
            ["02 Web & Social", "06 Cover Photos"]
        }
    }

    var filename: String {
        switch self {
        case .faviconAdaptiveSVG:
            "favicon.svg"
        case .faviconSVG(let appearance):
            "favicon-\(appearance.filenameComponent).svg"
        case .faviconPNG(let appearance, let size):
            "favicon-\(appearance.filenameComponent)-\(size)x\(size).png"
        case .faviconICO:
            "favicon.ico"
        case .safariPinnedTabSVG:
            "safari-pinned-tab.svg"
        case .appleTouchIcon(let size):
            size == 180 ? "apple-touch-icon.png" : "apple-touch-icon-\(size)x\(size).png"
        case .webclip(let size):
            "webclip-\(size)x\(size).png"
        case .manifestIcon(let size, let maskable):
            maskable
                ? "android-chrome-maskable-\(size)x\(size).png"
                : "android-chrome-\(size)x\(size).png"
        case .socialProfile(let appearance):
            "social_profile_\(appearance.filenameComponent)_1080x1080.png"
        case .openGraph(let appearance):
            "og_image_\(appearance.filenameComponent)_1200x630.png"
        case .websiteManifest:
            "site.webmanifest"
        case .websiteHeadSnippet:
            "website-head-snippet.html"
        case .facebookCover(let resolution):
            switch resolution {
            case .upload:
                "facebook_cover_851x315.png"
            case .master2x:
                "facebook_cover_master_2x_1702x630.png"
            case .master4x:
                "facebook_cover_master_4x_3404x1260.png"
            }
        case .linkedInProfileCover(let resolution):
            switch resolution {
            case .upload:
                "linkedin_profile_cover_1584x396.png"
            case .master2x:
                "linkedin_profile_cover_master_2x_3168x792.png"
            case .master4x:
                "linkedin_profile_cover_master_4x_6336x1584.png"
            }
        case .linkedInPageCover(let resolution):
            switch resolution {
            case .upload:
                "linkedin_page_cover_4200x700.png"
            case .master2x:
                "linkedin_page_cover_master_2x_8400x1400.png"
            case .master4x:
                "linkedin_page_cover_master_4x_16800x2800.png"
            }
        }
    }
}

struct WebExportJob: Sendable, Equatable {
    let svg: SourceSVG
    let variant: Variant
    let exportRoot: URL
    let kind: WebExportKind
    let lightModeVariant: Variant?
    let darkModeVariant: Variant?
    let supportingSVGs: [SourceSVG]

    init(
        svg: SourceSVG,
        variant: Variant,
        exportRoot: URL,
        kind: WebExportKind,
        lightModeVariant: Variant? = nil,
        darkModeVariant: Variant? = nil,
        supportingSVGs: [SourceSVG] = []
    ) {
        self.svg = svg
        self.variant = variant
        self.exportRoot = exportRoot
        self.kind = kind
        self.lightModeVariant = lightModeVariant
        self.darkModeVariant = darkModeVariant
        self.supportingSVGs = supportingSVGs
    }
}
