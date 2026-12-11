import Foundation

struct GhostscriptTool {
    static let bundledVersion = "9.56.1"
    
    static let systemSearchPaths = [
        "/opt/homebrew/bin/gs",
        "/usr/local/bin/gs",
        "/usr/bin/gs"
    ]
    
    static let defaultICCSearchDirectories = [
        "/System/Library/ColorSync/Profiles",
        "/Library/ColorSync/Profiles"
    ]
    
    static let preferredCMYKProfiles = [
        "USWebCoatedSWOP.icc",
        "CoatedFOGRA39.icc",
        "JapanColor2001Coated.icc",
        "Generic CMYK Profile.icc"
    ]
    
    static func searchPaths(bundleResourcePath: String?, includeBundled: Bool) -> [String] {
        let bundledPaths: [String]
        if includeBundled, let bundleResourcePath {
            bundledPaths = [bundledExecutablePath(bundleResourcePath: bundleResourcePath)]
        } else {
            bundledPaths = []
        }
        
        return bundledPaths + systemSearchPaths
    }
    
    static func findExecutable(
        in candidatePaths: [String],
        fileManager: FileManager = .default
    ) -> URL? {
        candidatePaths.lazy
            .filter { !$0.isEmpty }
            .map { URL(fileURLWithPath: $0) }
            .first { fileManager.fileExists(atPath: $0.path) }
    }
    
    static func findExecutable(
        bundleResourcePath: String?,
        includeBundled: Bool,
        fileManager: FileManager = .default
    ) -> URL? {
        findExecutable(
            in: searchPaths(bundleResourcePath: bundleResourcePath, includeBundled: includeBundled),
            fileManager: fileManager
        )
    }
    
    static func environment(
        for executableURL: URL,
        bundleResourcePath: String?,
        baseEnvironment: [String: String] = ProcessInfo.processInfo.environment
    ) -> [String: String] {
        guard executableURL.path.contains("Inkscape.app"), let bundleResourcePath else {
            return baseEnvironment
        }
        
        let resourcesPath = bundledResourcesPath(bundleResourcePath: bundleResourcePath)
        var environment = baseEnvironment
        environment["GS_LIB"] = "\(resourcesPath)/share/ghostscript/\(bundledVersion)/lib"
        environment["GS_FONTPATH"] = "\(resourcesPath)/share/fonts"
        environment["GS_RESOURCE_DIR"] = "\(resourcesPath)/share/ghostscript/\(bundledVersion)/Resource"
        return environment
    }
    
    static func preferredCMYKProfile(
        searchDirectories: [String] = defaultICCSearchDirectories,
        fileManager: FileManager = .default
    ) -> String? {
        for directory in searchDirectories where fileManager.fileExists(atPath: directory) {
            guard let contents = try? fileManager.contentsOfDirectory(atPath: directory) else {
                continue
            }
            
            if let profileName = preferredCMYKProfiles.first(where: contents.contains) {
                return "\(directory)/\(profileName)"
            }
        }
        
        return nil
    }
    
    /// Turns an EPS whose brand colours are already CMYK into a PDF. Colours that are
    /// already CMYK are written unchanged; anything still RGB is converted.
    static func convertEPSToCMYKPDF(
        inputURL: URL,
        outputURL: URL,
        bundleResourcePath: String?,
        fileManager: FileManager = .default
    ) -> Bool {
        for includeBundled in [false, true] {
            guard let executableURL = findExecutable(
                bundleResourcePath: bundleResourcePath,
                includeBundled: includeBundled,
                fileManager: fileManager
            ) else {
                continue
            }

            var arguments = basicCMYKArguments(inputURL: inputURL, outputURL: outputURL)
            arguments.insert("-dEPSCrop", at: 0)
            if run(
                executableURL: executableURL,
                arguments: arguments,
                environment: environment(for: executableURL, bundleResourcePath: bundleResourcePath)
            ) {
                return true
            }
        }

        return false
    }

    static func convertPDFToCMYK(
        inputURL: URL,
        outputURL: URL,
        bundleResourcePath: String?,
        fileManager: FileManager = .default
    ) -> Bool {
        guard let executableURL = findExecutable(
            bundleResourcePath: bundleResourcePath,
            includeBundled: false,
            fileManager: fileManager
        ) else {
            return false
        }
        
        let cmykProfile = preferredCMYKProfile(fileManager: fileManager)
        let environment = environment(for: executableURL, bundleResourcePath: bundleResourcePath)
        let didConvert = run(
            executableURL: executableURL,
            arguments: cmykArguments(inputURL: inputURL, outputURL: outputURL, cmykProfile: cmykProfile),
            environment: environment
        )
        
        if didConvert {
            return true
        }
        
        guard cmykProfile != nil else {
            return false
        }
        
        return convertPDFToCMYKBasic(
            inputURL: inputURL,
            outputURL: outputURL,
            bundleResourcePath: bundleResourcePath,
            fileManager: fileManager
        )
    }
    
    static func convertPDFToCMYKBasic(
        inputURL: URL,
        outputURL: URL,
        bundleResourcePath: String?,
        fileManager: FileManager = .default
    ) -> Bool {
        guard let executableURL = findExecutable(
            bundleResourcePath: bundleResourcePath,
            includeBundled: true,
            fileManager: fileManager
        ) else {
            return false
        }
        
        return run(
            executableURL: executableURL,
            arguments: basicCMYKArguments(inputURL: inputURL, outputURL: outputURL),
            environment: environment(for: executableURL, bundleResourcePath: bundleResourcePath)
        )
    }
    
    static func testExecutable(bundleResourcePath: String?, fileManager: FileManager = .default) -> Bool {
        guard let executableURL = findExecutable(
            bundleResourcePath: bundleResourcePath,
            includeBundled: true,
            fileManager: fileManager
        ) else {
            return false
        }
        
        return run(
            executableURL: executableURL,
            arguments: ["--version"],
            environment: environment(for: executableURL, bundleResourcePath: bundleResourcePath)
        )
    }
    
    private static func cmykArguments(
        inputURL: URL,
        outputURL: URL,
        cmykProfile: String?
    ) -> [String] {
        var arguments = baseCMYKArguments(inputURL: inputURL, outputURL: outputURL)
        
        if let cmykProfile {
            arguments.insert(contentsOf: [
                "-sColorConversionStrategy=CMYK",
                "-sDefaultCMYKProfile=\(cmykProfile)"
            ], at: arguments.count - 2)
        } else {
            arguments.insert("-sColorConversionStrategy=CMYK", at: arguments.count - 2)
        }
        
        return arguments
    }
    
    private static func basicCMYKArguments(inputURL: URL, outputURL: URL) -> [String] {
        var arguments = baseCMYKArguments(inputURL: inputURL, outputURL: outputURL)
        arguments.insert("-sColorConversionStrategy=CMYK", at: arguments.count - 2)
        return arguments
    }
    
    private static func baseCMYKArguments(inputURL: URL, outputURL: URL) -> [String] {
        [
            "-q",
            "-dNOPAUSE",
            "-dBATCH",
            "-dSAFER",
            "-sDEVICE=pdfwrite",
            "-dProcessColorModel=/DeviceCMYK",
            "-dConvertRGBImagesToCMYK=true",
            "-dConvertCMYKImagesToRGB=false",
            "-dConvertImagesToIndexed=false",
            "-dAutoRotatePages=/None",
            "-dColorImageResolution=300",
            "-dGrayImageResolution=300",
            "-dMonoImageResolution=1200",
            "-dPDFSETTINGS=/prepress",
            "-sOutputFile=\(outputURL.path)",
            inputURL.path
        ]
    }
    
    private static func run(
        executableURL: URL,
        arguments: [String],
        environment: [String: String]
    ) -> Bool {
        let process = Process()
        process.executableURL = executableURL
        process.arguments = arguments
        process.environment = environment
        // Keep stdout clean: the command-line export prints its JSON report there.
        process.standardOutput = FileHandle.standardError
        
        do {
            try process.run()
            process.waitUntilExit()
            return process.terminationStatus == 0
        } catch {
            return false
        }
    }
    
    private static func bundledExecutablePath(bundleResourcePath: String) -> String {
        "\(bundleResourcePath)/Inkscape.app/Contents/Resources/bin/gs"
    }
    
    private static func bundledResourcesPath(bundleResourcePath: String) -> String {
        "\(bundleResourcePath)/Inkscape.app/Contents/Resources"
    }
}
