import AppKit
import Foundation
import Testing
@testable import LogoExporterProMax

struct ICOWriterTests {
    @Test func writesAnIconFileThatMacOSCanReadWithEverySize() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }

        let pngURLs = try [16, 32, 48].map { size in
            let bitmap = try #require(NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8,
                samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                bytesPerRow: 0, bitsPerPixel: 0
            ))
            let url = folder.appendingPathComponent("favicon-\(size).png")
            try #require(bitmap.representation(using: .png, properties: [:])).write(to: url)
            return url
        }
        let icoURL = folder.appendingPathComponent("favicon.ico")

        #expect(ICOWriter.createICO(from: pngURLs, outputURL: icoURL))

        let data = try Data(contentsOf: icoURL)
        #expect(Array(data.prefix(6)) == [0, 0, 1, 0, 3, 0])
        let image = try #require(NSImage(contentsOf: icoURL))
        let widths = image.representations.map(\.pixelsWide).sorted()
        #expect(widths == [16, 32, 48])
    }
}
