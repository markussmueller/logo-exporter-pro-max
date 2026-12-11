import SwiftUI

/// Starts the window app, or runs a headless export when called as
/// `LogoExporterProMax export --config <file>` (see `CommandLineExport`).
@main
enum AppEntry {
    static func main() {
        if let exitCode = CommandLineExport.runIfRequested(arguments: CommandLine.arguments) {
            exit(exitCode)
        }
        if let exitCode = CommandLineExport.runLaunchScenarioIfRequested() {
            exit(exitCode)
        }

        LogoExporterProMaxApp.main()
    }
}

struct LogoExporterProMaxApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .defaultSize(width: 1280, height: 820)
        .windowResizability(.contentMinSize)
    }
}
