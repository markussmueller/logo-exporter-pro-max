import Foundation

struct AppLaunchScenario: Decodable, Sendable {
    struct ExportCompletionMarker: Codable, Sendable {
        let processedCount: Int
        let totalFiles: Int
        let log: [String]
    }

    struct SeededSourceSVG: Decodable, Sendable {
        let path: String
        let assetRole: AssetRole
        
        func resolved(fileManager: FileManager = .default) -> SourceSVG? {
            let url = URL(fileURLWithPath: path)
            guard fileManager.fileExists(atPath: url.path) else {
                return nil
            }
            
            return SourceSVG(url: url, assetRole: assetRole)
        }
    }
    
    struct SeededColorVariant: Decodable, Sendable {
        let name: String
        let foregroundColor: String
        let backgroundColor: String?
        let backgroundIsTransparent: Bool
        let foregroundColorName: String?
        
        func resolved() -> ColorVariant {
            ColorVariant(
                name: name,
                foregroundColor: foregroundColor,
                backgroundColor: backgroundColor ?? "#FFFFFF",
                backgroundIsTransparent: backgroundIsTransparent,
                foregroundColorName: foregroundColorName
            )
        }
    }
    
    struct SeededBrandColor: Decodable, Sendable {
        let name: String
        let hex: String
        let cmyk: CMYKColor?

        func resolved() -> BrandColor {
            BrandColor(name: name, hex: hex, cmyk: cmyk)
        }
    }
    
    let clientName: String?
    let currentStep: Int?
    let lockSVGForegroundColors: Bool?
    let selectedExportFolderPath: String?
    let sourceSVGs: [SeededSourceSVG]?
    let colorVariants: [SeededColorVariant]?
    let brandColors: [SeededBrandColor]?
    let exportOptions: ExportOptions?
    let paddingRatio: Double?
    let autoStartExport: Bool?
    let exitAfterExport: Bool?
    let completionMarkerPath: String?
    
    static var current: AppLaunchScenario? {
        fromEnvironment(ProcessInfo.processInfo.environment)
    }
    
    static func fromEnvironment(_ environment: [String: String]) -> AppLaunchScenario? {
        guard let scenarioJSON = environment["LOGO_EXPORTER_PRO_MAX_UITEST_SCENARIO"],
              let scenarioData = scenarioJSON.data(using: .utf8) else {
            return nil
        }
        
        return try? JSONDecoder().decode(Self.self, from: scenarioData)
    }
    
    func resolvedSourceSVGs(fileManager: FileManager = .default) -> [SourceSVG] {
        (sourceSVGs ?? []).compactMap { $0.resolved(fileManager: fileManager) }
    }
    
    func resolvedColorVariants() -> [ColorVariant] {
        (colorVariants ?? []).map { $0.resolved() }
    }
    
    func resolvedBrandColors() -> [BrandColor] {
        (brandColors ?? []).map { $0.resolved() }
    }

    var shouldAutoStartExport: Bool {
        autoStartExport == true
    }

    var shouldExitAfterExport: Bool {
        exitAfterExport == true
    }

    var completionMarkerURL: URL? {
        guard let completionMarkerPath else {
            return nil
        }

        return URL(fileURLWithPath: completionMarkerPath)
    }
}
