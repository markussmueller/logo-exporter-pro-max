import Foundation

enum InkscapeExportArea: String, Sendable {
    case drawing = "--export-area-drawing"
    case page = "--export-area-page"
}

struct InkscapeTool {
    struct LaunchCommand: Equatable {
        let executableURL: URL
        let arguments: [String]
    }

    static let defaultSearchPaths = [
        "/Applications/Inkscape.app/Contents/MacOS/inkscape",
        "/opt/homebrew/bin/inkscape",
        "/usr/local/bin/inkscape",
    ]
    
    static let installationGuidance = [
        "❌ Inkscape not found. Please install Inkscape:",
        "   1. Download from: https://inkscape.org/release/",
        "   2. Install to /Applications/Inkscape.app",
        "   3. Or install via Homebrew: brew install --cask inkscape",
        "💡 Restart the app after installing Inkscape"
    ]
    
    static func findExecutable(
        in candidatePaths: [String] = defaultSearchPaths,
        fileManager: FileManager = .default
    ) -> URL? {
        candidatePaths.lazy
            .filter { !$0.isEmpty }
            .map { URL(fileURLWithPath: $0) }
            .filter { fileManager.fileExists(atPath: $0.path) }
            .map { normalizeExecutableURL($0, fileManager: fileManager) }
            .first
    }
    
    static func exportPDF(
        svgURL: URL,
        pdfURL: URL,
        executableURL: URL? = nil,
        fileManager: FileManager = .default
    ) -> Bool {
        runExport(
            executableURL: executableURL ?? findExecutable(fileManager: fileManager),
            arguments: [
                svgURL.path,
                "--export-type=pdf",
                "--export-filename=\(pdfURL.path)",
                InkscapeExportArea.drawing.rawValue
            ],
            expectedOutputURL: pdfURL,
            fileManager: fileManager
        )
    }
    
    /// Vector EPS with plain-text colour operators, so print colours can be set exactly.
    static func exportEPS(
        svgURL: URL,
        epsURL: URL,
        executableURL: URL? = nil,
        fileManager: FileManager = .default
    ) -> Bool {
        runExport(
            executableURL: executableURL ?? findExecutable(fileManager: fileManager),
            arguments: [
                svgURL.path,
                "--export-type=eps",
                "--export-ps-level=3",
                "--export-filename=\(epsURL.path)",
                InkscapeExportArea.page.rawValue
            ],
            expectedOutputURL: epsURL,
            fileManager: fileManager
        )
    }

    static func exportPNG(
        svgURL: URL,
        pngURL: URL,
        width: Int? = nil,
        height: Int? = nil,
        area: InkscapeExportArea = .page,
        executableURL: URL? = nil,
        fileManager: FileManager = .default
    ) -> Bool {
        guard width != nil || height != nil else {
            return false
        }

        var arguments = [
            svgURL.path,
            "--export-type=png",
            "--export-filename=\(pngURL.path)",
        ]

        if let width {
            arguments.append("--export-width=\(width)")
        }
        if let height {
            arguments.append("--export-height=\(height)")
        }
        arguments.append(area.rawValue)

        return runExport(
            executableURL: executableURL ?? findExecutable(fileManager: fileManager),
            arguments: arguments,
            expectedOutputURL: pngURL,
            fileManager: fileManager
        )
    }

    static func exportPlainSVG(
        svgURL: URL,
        outputURL: URL,
        area: InkscapeExportArea = .drawing,
        executableURL: URL? = nil,
        fileManager: FileManager = .default
    ) -> Bool {
        runExport(
            executableURL: executableURL ?? findExecutable(fileManager: fileManager),
            arguments: [
                svgURL.path,
                "--export-type=svg",
                "--export-plain-svg",
                "--export-filename=\(outputURL.path)",
                area.rawValue
            ],
            expectedOutputURL: outputURL,
            fileManager: fileManager
        )
    }
    
    private static func runExport(
        executableURL: URL?,
        arguments: [String],
        expectedOutputURL: URL,
        fileManager: FileManager
    ) -> Bool {
        guard let executableURL else {
            return false
        }

        let launchCommand = makeLaunchCommand(
            executableURL: executableURL,
            arguments: arguments,
            fileManager: fileManager
        )
        let process = Process()
        process.executableURL = launchCommand.executableURL
        process.arguments = launchCommand.arguments
        // Keep stdout clean: the command-line export prints its JSON report there.
        process.standardOutput = FileHandle.standardError
        
        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            return false
        }
        
        guard process.terminationStatus == 0 else {
            return false
        }
        
        return fileManager.fileExists(atPath: expectedOutputURL.path)
    }

    static func makeLaunchCommand(
        executableURL: URL,
        arguments: [String],
        fileManager: FileManager = .default
    ) -> LaunchCommand {
        let resolvedExecutableURL = normalizeExecutableURL(executableURL, fileManager: fileManager)
        return LaunchCommand(
            executableURL: resolvedExecutableURL,
            arguments: arguments
        )
    }

    private static func normalizeExecutableURL(
        _ executableURL: URL,
        fileManager: FileManager
    ) -> URL {
        let resolvedExecutableURL = executableURL.resolvingSymlinksInPath()

        guard let wrappedExecutableURL = wrappedExecutableURL(
            from: resolvedExecutableURL,
            fileManager: fileManager
        ) else {
            return resolvedExecutableURL
        }

        return wrappedExecutableURL.resolvingSymlinksInPath()
    }

    private static func wrappedExecutableURL(
        from executableURL: URL,
        fileManager: FileManager
    ) -> URL? {
        guard fileManager.fileExists(atPath: executableURL.path),
              let scriptContents = try? String(contentsOf: executableURL, encoding: .utf8),
              scriptContents.contains("exec") else {
            return nil
        }

        let pattern = #"exec\s+['"]([^'"]+)['"]\s+"\$@""#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(
                in: scriptContents,
                range: NSRange(location: 0, length: scriptContents.utf16.count)
              ),
              match.numberOfRanges > 1,
              let range = Range(match.range(at: 1), in: scriptContents) else {
            return nil
        }

        return URL(fileURLWithPath: String(scriptContents[range]))
    }
}
