import Foundation

struct ImportedSVGStore {
    private static let cacheFolderName = "LogoExporterProMaxImports"

    static func persistImportedData(
        _ data: Data,
        preferredName: String,
        fileManager: FileManager = .default
    ) throws -> URL {
        let cacheDirectoryURL = try cacheDirectory(fileManager: fileManager)
        let sanitizedBaseName = sanitizedFilename(from: preferredName)

        var candidateURL = cacheDirectoryURL.appendingPathComponent(sanitizedBaseName)
        var suffix = 2

        while fileManager.fileExists(atPath: candidateURL.path) {
            if let existingData = try? Data(contentsOf: candidateURL), existingData == data {
                return candidateURL
            }

            let stem = (sanitizedBaseName as NSString).deletingPathExtension
            candidateURL = cacheDirectoryURL.appendingPathComponent("\(stem)-\(suffix).svg")
            suffix += 1
        }

        try data.write(to: candidateURL, options: .atomic)
        return candidateURL
    }

    static func removeCachedFileIfNeeded(
        at url: URL,
        fileManager: FileManager = .default
    ) {
        guard isManagedCacheURL(url, fileManager: fileManager) else {
            return
        }

        try? fileManager.removeItem(at: url)
    }

    private static func cacheDirectory(fileManager: FileManager) throws -> URL {
        let directoryURL = fileManager.temporaryDirectory.appendingPathComponent(
            cacheFolderName,
            isDirectory: true
        )

        if !fileManager.fileExists(atPath: directoryURL.path) {
            try fileManager.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        }

        return directoryURL
    }

    private static func isManagedCacheURL(
        _ url: URL,
        fileManager: FileManager
    ) -> Bool {
        guard let cacheDirectoryURL = try? cacheDirectory(fileManager: fileManager) else {
            return false
        }

        return url.path.hasPrefix(cacheDirectoryURL.path)
    }

    private static func sanitizedFilename(from preferredName: String) -> String {
        let rawStem = (preferredName as NSString).deletingPathExtension
        let trimmedStem = rawStem.trimmingCharacters(in: .whitespacesAndNewlines)
        let fallbackStem = trimmedStem.isEmpty ? "imported-asset" : trimmedStem

        let invalidCharacters = CharacterSet(charactersIn: "/:\\?%*|\"<>")
        let cleanedStem = fallbackStem
            .components(separatedBy: invalidCharacters)
            .joined(separator: "-")

        let finalStem = cleanedStem.isEmpty ? "imported-asset" : cleanedStem
        return finalStem + ".svg"
    }
}
