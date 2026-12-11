import AppKit
import XCTest

final class LogoExporterProMaxExportWorkflowUITests: XCTestCase {
    @MainActor
    func testFullExportWorkflowProducesVerifiedPackageAndCopyableLog() throws {
        let exportFolder = try temporaryDirectory(named: "ui-full-export-output")
        defer { try? FileManager.default.removeItem(at: exportFolder) }

        let app = XCUIApplication()
        app.launchEnvironment["LOGO_EXPORTER_PRO_MAX_UITEST_SCENARIO"] = try encodedScenarioJSON(
            sourceSVGPaths: [
                try fixtureURL(named: "Sample Horizontal.svg").path
            ],
            exportFolderPath: exportFolder.path
        )
        app.launch()

        // Walk the workbench steps in the sidebar; the export button stays visible throughout.
        for step in 2...4 {
            let stepButton = app.buttons["workbench.step.\(step)"]
            XCTAssertTrue(stepButton.waitForExistence(timeout: 5))
            stepButton.tap()
        }

        let exportButton = app.buttons["wizard.export"]
        XCTAssertTrue(exportButton.waitForExistence(timeout: 5))
        exportButton.tap()

        let progressView = app.otherElements["wizard.exportProgressView"]
        XCTAssertTrue(progressView.waitForExistence(timeout: 5))

        let closeButton = app.buttons["wizard.closeExportButton"]
        XCTAssertTrue(closeButton.waitForExistence(timeout: 5))
        waitForEnabled(closeButton, timeout: 90)

        let copyLogButton = app.buttons["wizard.copyLog"]
        XCTAssertTrue(copyLogButton.waitForExistence(timeout: 5))
        copyLogButton.tap()

        let copiedExpectation = expectation(
            for: NSPredicate(format: "label CONTAINS %@", "Copied"),
            evaluatedWith: copyLogButton
        )
        wait(for: [copiedExpectation], timeout: 2)

        let copiedLog = NSPasteboard.general.string(forType: .string) ?? ""
        XCTAssertTrue(copiedLog.contains("Preparing export of 36 files"))
        XCTAssertTrue(copiedLog.contains("No explicit source colors found; applied direct foreground fill override"))
        XCTAssertTrue(copiedLog.contains("Exported JPG from PNG"))
        XCTAssertTrue(copiedLog.contains("Export completed! Processed 36 files"))

        closeButton.tap()
        app.terminate()

        let exportedSVGs = try exportedFiles(in: exportFolder, withExtension: "svg")
        let exportedPNGs = try exportedFiles(in: exportFolder, withExtension: "png")
        let exportedJPGs = try exportedFiles(in: exportFolder, withExtension: "jpg")
        let exportedPDFs = try exportedFiles(in: exportFolder, withExtension: "pdf")

        XCTAssertEqual(exportedSVGs.count, 12)
        XCTAssertEqual(exportedPNGs.count, 12)
        XCTAssertEqual(exportedJPGs.count, 6)
        XCTAssertEqual(exportedPDFs.count, 6)

        let solidSVG = try XCTUnwrap(
            exportedFile(
                in: exportFolder,
                named: "sample_studio_logo_cream_auf_ink_clearspace_rgb.svg"
            )
        )
        let transparentPNG = try XCTUnwrap(
            exportedFile(
                in: exportFolder,
                named: "sample_studio_logo_cream_auf_transparent_no_clearspace_1000px_rgb.png"
            )
        )
        let solidJPG = try XCTUnwrap(
            exportedFile(
                in: exportFolder,
                named: "sample_studio_logo_cream_auf_ink_clearspace_1000px_rgb.jpg"
            )
        )
        let solidPDF = try XCTUnwrap(
            exportedFile(
                in: exportFolder,
                named: "sample_studio_logo_cream_auf_ink_clearspace_cmyk.pdf"
            )
        )

        XCTAssertTrue(FileManager.default.fileExists(atPath: solidSVG.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: transparentPNG.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: solidJPG.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: solidPDF.path))
        XCTAssertTrue(solidSVG.path.contains("/03 SVG/01 Mit Mindestfreiraum/02 Mit Hintergrund/"))
        XCTAssertTrue(transparentPNG.path.contains("/02 PNG/02 Ohne Freiraum/01 Transparenter Hintergrund/"))
        XCTAssertTrue(solidJPG.path.contains("/01 JPG/01 Mit Mindestfreiraum/"))
        XCTAssertTrue(solidPDF.path.contains("/02 Druck (CMYK)/01 PDF/01 Mit Mindestfreiraum/"))

        let solidSVGContents = try String(contentsOf: solidSVG, encoding: .utf8)
        XCTAssertTrue(solidSVGContents.contains("fill=\"#F2EFE6\""))
        XCTAssertTrue(solidSVGContents.contains("fill=\"#1B1B1F\""))
    }

    private func encodedScenarioJSON(sourceSVGPaths: [String], exportFolderPath: String) throws -> String {
        let scenario = LaunchScenario(
            clientName: "Sample Studio",
            currentStep: 1,
            lockSVGForegroundColors: false,
            selectedExportFolderPath: exportFolderPath,
            sourceSVGs: sourceSVGPaths.map {
                SeededSourceSVG(path: $0, assetRole: "horizontal")
            },
            colorVariants: [
                SeededColorVariant(
                    name: "Cream auf Ink",
                    foregroundColor: "#F2EFE6",
                    backgroundColor: "#1B1B1F",
                    backgroundIsTransparent: false,
                    foregroundColorName: "Cream"
                )
            ],
            exportOptions: SeededExportOptions(
                selectedFormats: ["PNG", "JPG", "SVG", "PDF"],
                selectedResolutions: ["1000px"]
            ),
            paddingRatio: 0.1
        )

        let data = try JSONEncoder().encode(scenario)
        return String(decoding: data, as: UTF8.self)
    }

    private func waitForEnabled(_ element: XCUIElement, timeout: TimeInterval) {
        let enabledExpectation = expectation(
            for: NSPredicate(format: "isEnabled == true"),
            evaluatedWith: element
        )
        wait(for: [enabledExpectation], timeout: timeout)
    }

    private func fixtureURL(named name: String) throws -> URL {
        let url = workspaceRootURL()
            .appendingPathComponent("Fixtures", isDirectory: true)
            .appendingPathComponent(name)

        guard FileManager.default.fileExists(atPath: url.path) else {
            throw CocoaError(.fileNoSuchFile)
        }

        return url
    }

    private func workspaceRootURL() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private func temporaryDirectory(named name: String) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(name)-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func exportedFiles(in root: URL, withExtension pathExtension: String) throws -> [URL] {
        let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)
        let files = enumerator?.compactMap { $0 as? URL }.filter {
            $0.pathExtension.lowercased() == pathExtension.lowercased()
        } ?? []
        return files.sorted { $0.path < $1.path }
    }

    private func exportedFile(in root: URL, named filename: String) -> URL? {
        let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)
        return enumerator?
            .compactMap { $0 as? URL }
            .first(where: { $0.lastPathComponent == filename })
    }
}

private struct LaunchScenario: Encodable {
    let clientName: String
    let currentStep: Int
    let lockSVGForegroundColors: Bool
    let selectedExportFolderPath: String
    let sourceSVGs: [SeededSourceSVG]
    let colorVariants: [SeededColorVariant]
    let exportOptions: SeededExportOptions
    let paddingRatio: Double
}

private struct SeededSourceSVG: Encodable {
    let path: String
    let assetRole: String
}

private struct SeededColorVariant: Encodable {
    let name: String
    let foregroundColor: String
    let backgroundColor: String
    let backgroundIsTransparent: Bool
    let foregroundColorName: String?
}

private struct SeededExportOptions: Encodable {
    let selectedFormats: [String]
    let selectedResolutions: [String]
}
