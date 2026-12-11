import Foundation

/// Headless export for agents and scripts. No window opens.
///
///     LogoExporterProMax.app/Contents/MacOS/LogoExporterProMax export --config job.json
///
/// The job file is JSON (see `Job`). A JSON report goes to stdout, progress lines to stderr.
/// Exit code 0 means every planned file was written; 1 means the job failed or files are missing;
/// 2 means the job file is invalid.
enum CommandLineExport {
    struct Job: Decodable {
        struct Logo: Decodable {
            let path: String
            /// icon, horizontal, vertical, pattern1 … pattern4
            let role: AssetRole
        }

        struct Color: Decodable {
            let name: String
            let hex: String
            /// Print value from the brand guide, in percent.
            let cmyk: CMYKColor?
        }

        struct Combination: Decodable {
            /// A brand colour name, or a hex value such as "#1A1A1A".
            let foreground: String
            /// Leave out for a foreground-only (transparent) variant.
            let background: String?
        }

        /// Used in file names. May be left out when `brandFile` is given; the brand name is used then.
        let clientName: String?
        /// Path to a brand file (JSON, see the README). Its colours (with print values)
        /// and its logo clear space are used; `brandColors` and `clearSpaceRatio` here win over it.
        let brandFile: String?
        /// Folder the package is written into. Created if missing.
        let output: String
        let logos: [Logo]
        let brandColors: [Color]?
        let combinations: [Combination]
        /// Clear space on each side as a share of the logo height, for example 0.25.
        /// Default: the brand file's value, else 0.25.
        let clearSpaceRatio: Double?
        /// PNG, JPG, SVG, PDF. Default all four.
        let formats: [ExportFormat]?
        /// Longest side in pixels: 1000, 2000, 4000. Default [2000].
        let resolutions: [Int]?
        let webAndSocialAssets: Bool?
        /// "german" (default) or "english": language of folder names.
        let language: ExportLanguage?
        /// Keep the logo's own colours instead of recolouring it. Default false.
        let lockForegroundColors: Bool?
    }

    struct Report: Encodable {
        var ok: Bool
        var output: String
        var plannedFiles: Int
        var writtenFiles: Int
        var files: [String]
        var warnings: [String]
        var errors: [String]
    }

    static let usage = """
    Logo Exporter Pro Max: command-line export

    Usage:
      LogoExporterProMax export --config <job.json>     run an export, print a JSON report
      LogoExporterProMax export --config -              read the job from stdin
      LogoExporterProMax export --example               print an example job file
      LogoExporterProMax export --help
      LogoExporterProMax brand-file <brand.json>        show the colours, clear space and logos
                                                  a brand file holds

    A job can name a brand file ("brandFile": "/path/brand.json"). Its colours, print
    values and clear space are then used, and "combinations" refer to its colour names.

    Exit codes: 0 all files written · 1 export failed or files missing · 2 invalid job
    """

    static let exampleJob = """
    {
      "clientName": "Example Client",
      "output": "/absolute/path/to/output-folder",
      "logos": [
        { "path": "/absolute/path/logo-horizontal.svg", "role": "horizontal" },
        { "path": "/absolute/path/icon.svg", "role": "icon" }
      ],
      "brandColors": [
        { "name": "Ink", "hex": "#1A1A1A", "cmyk": { "c": 0, "m": 0, "y": 0, "k": 90 } },
        { "name": "Paper", "hex": "#F4F1EA", "cmyk": { "c": 2, "m": 3, "y": 7, "k": 0 } }
      ],
      "combinations": [
        { "foreground": "Ink", "background": "Paper" },
        { "foreground": "Paper", "background": "Ink" },
        { "foreground": "Ink" }
      ],
      "clearSpaceRatio": 0.25,
      "formats": ["PNG", "JPG", "SVG", "PDF"],
      "resolutions": [2000],
      "webAndSocialAssets": true,
      "language": "german",
      "lockForegroundColors": false
    }
    """

    /// Returns an exit code when the process was started as a command-line export, otherwise nil.
    static func runIfRequested(arguments: [String]) -> Int32? {
        if arguments.count > 1, arguments[1] == "brand-file" {
            return describeBrandFile(arguments: Array(arguments.dropFirst(2)))
        }

        guard arguments.count > 1, arguments[1] == "export" else {
            return nil
        }

        let options = Array(arguments.dropFirst(2))
        if options.isEmpty || options.contains("--help") || options.contains("-h") {
            print(usage)
            return options.isEmpty ? 2 : 0
        }
        if options.contains("--example") {
            print(exampleJob)
            return 0
        }

        guard let configIndex = options.firstIndex(of: "--config"), configIndex + 1 < options.count else {
            writeError("Missing --config <job.json>.\n\n\(usage)")
            return 2
        }

        let configPath = options[configIndex + 1]
        let jobData: Data
        if configPath == "-" {
            jobData = FileHandle.standardInput.readDataToEndOfFile()
        } else {
            guard let data = FileManager.default.contents(atPath: (configPath as NSString).expandingTildeInPath) else {
                writeError("Cannot read job file: \(configPath)")
                return 2
            }
            jobData = data
        }

        let job: Job
        do {
            job = try JSONDecoder().decode(Job.self, from: jobData)
        } catch {
            writeError("Invalid job file: \(describe(error))")
            return 2
        }

        let report = run(job)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        if let data = try? encoder.encode(report), let text = String(data: data, encoding: .utf8) {
            print(text)
        }

        if report.ok {
            return 0
        }
        return report.plannedFiles == 0 && report.writtenFiles == 0 ? 2 : 1
    }

    static func run(_ job: Job, fileManager: FileManager = .default) -> Report {
        let outputURL = URL(fileURLWithPath: (job.output as NSString).expandingTildeInPath)
        var report = Report(
            ok: false,
            output: outputURL.path,
            plannedFiles: 0,
            writtenFiles: 0,
            files: [],
            warnings: [],
            errors: []
        )

        // Validate everything before writing anything.
        var errors: [String] = []

        var brandFile: BrandFileImport?
        if let brandFilePath = job.brandFile {
            let path = (brandFilePath as NSString).expandingTildeInPath
            do {
                brandFile = try BrandFileImport.load(contentsOf: URL(fileURLWithPath: path))
            } catch {
                errors.append("Cannot read brand file \(brandFilePath): \(error.localizedDescription)")
            }
        }

        let clientName = (job.clientName ?? brandFile?.brandName ?? "").trimmingCharacters(in: .whitespaces)
        if clientName.isEmpty {
            errors.append("clientName is empty.")
        }
        if job.logos.isEmpty {
            errors.append("logos is empty.")
        }
        if job.combinations.isEmpty {
            errors.append("combinations is empty.")
        }

        var sourceSVGs: [SourceSVG] = []
        for logo in job.logos {
            let path = (logo.path as NSString).expandingTildeInPath
            guard fileManager.fileExists(atPath: path) else {
                errors.append("Logo file not found: \(logo.path)")
                continue
            }
            guard path.lowercased().hasSuffix(".svg") else {
                errors.append("Logo is not an SVG file: \(logo.path)")
                continue
            }
            sourceSVGs.append(SourceSVG(url: URL(fileURLWithPath: path), assetRole: logo.role))
        }

        // The job's own colours come first, so they win over the brand file's on a name clash.
        var brandColors: [BrandColor] = []
        for color in job.brandColors ?? [] {
            let hex = String.formatHexInput(color.hex)
            guard String.isValidHexColor(hex) else {
                errors.append("Brand colour \(color.name) has an invalid hex value: \(color.hex)")
                continue
            }
            if let cmyk = color.cmyk, !cmyk.isValid {
                errors.append("Brand colour \(color.name) has a CMYK value outside 0–100.")
                continue
            }
            brandColors.append(BrandColor(name: color.name, hex: hex, cmyk: color.cmyk))
        }
        if let brandFile {
            let jobColorNames = Set(brandColors.map { $0.name.lowercased() })
            brandColors += brandFile.brandColors.filter { !jobColorNames.contains($0.name.lowercased()) }
        }

        func resolve(_ reference: String) -> (hex: String, name: String?)? {
            if let brandColor = brandColors.first(where: { $0.name.caseInsensitiveCompare(reference) == .orderedSame }) {
                return (brandColor.hex, brandColor.name)
            }
            let hex = String.formatHexInput(reference)
            guard reference.hasPrefix("#"), String.isValidHexColor(hex) else {
                return nil
            }
            let match = brandColors.first {
                PrintColorMapper.normalizedHex($0.hex) == PrintColorMapper.normalizedHex(hex)
            }
            return (hex, match?.name)
        }

        var colorVariants: [ColorVariant] = []
        for combination in job.combinations {
            guard let foreground = resolve(combination.foreground) else {
                errors.append("Unknown foreground colour: \(combination.foreground)")
                continue
            }
            let foregroundName = foreground.name ?? foreground.hex

            if let backgroundReference = combination.background {
                guard let background = resolve(backgroundReference) else {
                    errors.append("Unknown background colour: \(backgroundReference)")
                    continue
                }
                colorVariants.append(
                    ColorVariant(
                        name: "\(foregroundName) auf \(background.name ?? background.hex)",
                        foregroundColor: foreground.hex,
                        backgroundColor: background.hex,
                        backgroundIsTransparent: false,
                        foregroundColorName: foregroundName
                    )
                )
            } else {
                colorVariants.append(
                    ColorVariant(
                        name: foregroundName,
                        foregroundColor: foreground.hex,
                        backgroundIsTransparent: true,
                        foregroundColorName: foregroundName
                    )
                )
            }
        }

        var resolutions: Set<ExportResolution> = []
        for pixels in job.resolutions ?? [2000] {
            guard let resolution = ExportResolution.allCases.first(where: { $0.pixels == pixels }) else {
                errors.append("Unsupported resolution \(pixels). Use 1000, 2000 or 4000.")
                continue
            }
            resolutions.insert(resolution)
        }

        let clearSpaceRatio = job.clearSpaceRatio ?? brandFile?.clearSpaceRatio ?? 0.25
        if clearSpaceRatio < 0 || clearSpaceRatio > 2 {
            errors.append("clearSpaceRatio must be between 0 and 2.")
        }

        let formats = Set(job.formats ?? ExportFormat.allCases)
        let needsInkscape = !formats.isDisjoint(with: [.png, .jpg, .pdf]) || clearSpaceRatio > 0
        if needsInkscape, InkscapeTool.findExecutable() == nil {
            errors.append("Inkscape is not installed. Install it with: brew install --cask inkscape")
        }

        guard errors.isEmpty else {
            report.errors = errors
            return report
        }

        do {
            try fileManager.createDirectory(at: outputURL, withIntermediateDirectories: true)
        } catch {
            report.errors = ["Cannot create output folder: \(outputURL.path)"]
            return report
        }

        let exportOptions = ExportOptions(
            selectedFormats: formats,
            selectedResolutions: resolutions,
            includeWebAndSocialAssets: job.webAndSocialAssets ?? true,
            exportLanguage: job.language ?? .german
        )
        let plan = ExportPlanner.buildPlan(
            sourceSVGs: sourceSVGs,
            colorVariants: colorVariants,
            exportOptions: exportOptions,
            paddingRatio: clearSpaceRatio,
            exportRoot: outputURL
        )
        report.plannedFiles = plan.jobCount

        let messages = MessageCollector()
        let exporter = AssetExporter(
            clientName: clientName,
            lockForegroundColors: job.lockForegroundColors ?? false,
            exportLanguage: exportOptions.exportLanguage,
            singleLogoPackage: sourceSVGs.count == 1 && sourceSVGs.first?.assetRole.isLogo == true,
            bundleResourcePath: Bundle.main.resourcePath,
            brandCMYKByHex: BrandColor.cmykByHex(brandColors),
            logger: { message in
                messages.add(message)
                writeError(message)
            }
        )

        let filesBefore = Set(listFiles(in: outputURL, fileManager: fileManager))
        let startedAt = Date()
        _ = ExportSessionRunner.run(
            plan: plan,
            exporter: exporter,
            logger: { message in writeError(message) },
            progress: { _ in }
        )

        let written = listFiles(in: outputURL, fileManager: fileManager).filter { relativePath in
            if !filesBefore.contains(relativePath) {
                return true
            }
            let attributes = try? fileManager.attributesOfItem(atPath: outputURL.appendingPathComponent(relativePath).path)
            let modified = attributes?[.modificationDate] as? Date
            return (modified ?? .distantPast) >= startedAt.addingTimeInterval(-1)
        }

        report.files = written.sorted()
        report.writtenFiles = written.count
        let collected = messages.all
        report.errors = unique(collected.filter { $0.contains("❌") })
        report.warnings = unique(collected.filter { $0.contains("⚠️") })
        if report.writtenFiles < report.plannedFiles {
            report.errors.append("Only \(report.writtenFiles) of \(report.plannedFiles) planned files were written.")
        }
        report.ok = report.errors.isEmpty
        return report
    }

    // MARK: - Brand file summary

    private struct BrandFileSummary: Encodable {
        struct Color: Encodable {
            let name: String
            let hex: String
            let cmyk: CMYKColor?
        }

        let brandName: String?
        let clearSpaceRatio: Double?
        let colors: [Color]
        let colorsWithoutPrintValue: [String]
        let logos: [BrandFileImport.LogoAsset]
    }

    private static func describeBrandFile(arguments: [String]) -> Int32 {
        guard let path = arguments.first, !path.hasPrefix("--") else {
            writeError("Missing brand file.\n\n\(usage)")
            return 2
        }

        do {
            let brandFile = try BrandFileImport.load(
                contentsOf: URL(fileURLWithPath: (path as NSString).expandingTildeInPath)
            )
            let summary = BrandFileSummary(
                brandName: brandFile.brandName,
                clearSpaceRatio: brandFile.clearSpaceRatio,
                colors: brandFile.brandColors.map { .init(name: $0.name, hex: $0.hex, cmyk: $0.cmyk) },
                colorsWithoutPrintValue: brandFile.brandColors.filter { color in
                    PrintColorMapper.cmyk(
                        forHex: color.hex,
                        brandCMYKByHex: BrandColor.cmykByHex(brandFile.brandColors)
                    ) == nil
                }.map(\.name),
                logos: brandFile.logoAssets
            )
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .withoutEscapingSlashes]
            print(String(decoding: try encoder.encode(summary), as: UTF8.self))
            return 0
        } catch {
            writeError("Cannot read brand file \(path): \(error.localizedDescription)")
            return 2
        }
    }

    // MARK: - Scripted launch scenario

    /// A launch scenario that asks for "export, then quit" runs here, without a window.
    /// The window route depended on SwiftUI showing a window, which does not happen reliably
    /// for a process started in the background, so the export never began.
    static func runLaunchScenarioIfRequested(
        scenario: AppLaunchScenario? = .current,
        fileManager: FileManager = .default
    ) -> Int32? {
        guard let scenario,
              scenario.shouldAutoStartExport,
              scenario.shouldExitAfterExport,
              let exportFolderPath = scenario.selectedExportFolderPath else {
            return nil
        }

        let exportRoot = URL(fileURLWithPath: exportFolderPath)
        let sourceSVGs = scenario.resolvedSourceSVGs(fileManager: fileManager)
        let colorVariants = scenario.resolvedColorVariants()
        let exportOptions = scenario.exportOptions ?? ExportOptions()
        let paddingRatio = scenario.paddingRatio ?? 0.1
        let wordmarkRoles = Set(sourceSVGs.map(\.assetRole).filter(\.isLogo))

        try? fileManager.createDirectory(at: exportRoot, withIntermediateDirectories: true)

        let plan = ExportPlanner.buildPlan(
            sourceSVGs: sourceSVGs,
            colorVariants: colorVariants,
            exportOptions: exportOptions,
            paddingRatio: paddingRatio,
            exportRoot: exportRoot
        )
        let messages = MessageCollector()
        messages.add("Preparing export of \(plan.jobCount) files...")

        let exporter = AssetExporter(
            clientName: scenario.clientName ?? "",
            lockForegroundColors: scenario.lockSVGForegroundColors ?? false,
            wordmarkNamingStyle: wordmarkRoles.count == 1 ? .generic : .specific,
            exportLanguage: exportOptions.exportLanguage,
            singleLogoPackage: sourceSVGs.count == 1 && sourceSVGs.first?.assetRole.isLogo == true,
            bundleResourcePath: Bundle.main.resourcePath,
            brandCMYKByHex: BrandColor.cmykByHex(scenario.resolvedBrandColors()),
            logger: { message in messages.add(message) }
        )

        let processedCount = ExportSessionRunner.run(
            plan: plan,
            exporter: exporter,
            logger: { message in messages.add(message) },
            progress: { _ in }
        )
        messages.add(
            ExportSessionRunner.completionMessage(
                processedCount: processedCount,
                userColorVariants: colorVariants
            )
        )

        if let markerURL = scenario.completionMarkerURL {
            let marker = AppLaunchScenario.ExportCompletionMarker(
                processedCount: processedCount,
                totalFiles: plan.jobCount,
                log: messages.all
            )
            try? fileManager.createDirectory(
                at: markerURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            if let data = try? JSONEncoder().encode(marker) {
                try? data.write(to: markerURL)
            }
        }

        return 0
    }

    // MARK: - Helpers

    private final class MessageCollector: @unchecked Sendable {
        private let lock = NSLock()
        private var messages: [String] = []

        func add(_ message: String) {
            lock.lock()
            messages.append(message)
            lock.unlock()
        }

        var all: [String] {
            lock.lock()
            defer { lock.unlock() }
            return messages
        }
    }

    private static func unique(_ messages: [String]) -> [String] {
        var seen: Set<String> = []
        return messages.filter { seen.insert($0).inserted }
    }

    private static func listFiles(in root: URL, fileManager: FileManager) -> [String] {
        guard let enumerator = fileManager.enumerator(
            at: root,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        let rootPath = root.standardizedFileURL.path
        var files: [String] = []
        for case let url as URL in enumerator {
            guard (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else {
                continue
            }
            let path = url.standardizedFileURL.path
            if path.hasPrefix(rootPath + "/") {
                files.append(String(path.dropFirst(rootPath.count + 1)))
            }
        }
        return files
    }

    private static func writeError(_ message: String) {
        FileHandle.standardError.write(Data((message + "\n").utf8))
    }

    private static func describe(_ error: Error) -> String {
        guard let decodingError = error as? DecodingError else {
            return error.localizedDescription
        }

        func path(_ context: DecodingError.Context) -> String {
            let keys = context.codingPath.map { $0.intValue.map { "[\($0)]" } ?? $0.stringValue }
            return keys.isEmpty ? "top level" : keys.joined(separator: ".")
        }

        switch decodingError {
        case .keyNotFound(let key, let context):
            return "missing \"\(key.stringValue)\" at \(path(context))"
        case .typeMismatch(_, let context), .valueNotFound(_, let context), .dataCorrupted(let context):
            return "\(context.debugDescription) at \(path(context))"
        @unknown default:
            return error.localizedDescription
        }
    }
}
