import AppKit
import SwiftUI
import UniformTypeIdentifiers
import Foundation

struct ContentView: View {
    @State private var sourceSVGs: [SourceSVG] = []
    @State private var colorVariants: [ColorVariant] = []
    @State private var brandColors: [BrandColor] = []
    @State private var paddingRatio: Double = 0.1
    @State private var exportOptions = ExportOptions()
    @State private var selectedExportFolder: URL?
    @State private var clientName: String = ""
    @State private var currentStep: Int = 1
    @State private var lockSVGForegroundColors: Bool = false // New option to skip color processing
    
    @State private var isExporting = false
    @State private var exportProgress: Double = 0
    @State private var exportLog: [String] = []
    @State private var didPrepareInitialState = false
    @State private var didAutoStartLaunchScenarioExport = false
    @State private var brandFileImportMessage: String?
    @State private var brandFileImportFailed = false
    @State private var selectedLogoID: SourceSVG.ID?
    @State private var selectedVariantID: ColorVariant.ID?
    @State private var showsClearSpaceGuides = true
    @State private var isShowingCustomCombinations = false
    @State private var isShowingPatternSources = false
    
    private let preferencesStore = AppPreferencesStore()
    private let launchScenario = AppLaunchScenario.current
    private var importedLiveTextSVGs: [SourceSVG] { sourceSVGs.filter(\.containsLiveText) }
    private var importedLiveTextRolesDescription: String {
        importedLiveTextSVGs.map(\.assetRole.displayName).joined(separator: ", ")
    }
    private var wordmarkNamingStyle: WordmarkNamingStyle {
        let uploadedWordmarkRoles = Set(
            sourceSVGs
                .map(\.assetRole)
                .filter { $0 == .horizontal || $0 == .vertical }
        )
        return uploadedWordmarkRoles.count == 1 ? .generic : .specific
    }
    private var hasPatternSources: Bool {
        sourceSVGs.contains { $0.assetRole.isPatternAsset }
    }

    var body: some View {
        NavigationStack {
            HStack(spacing: 0) {
                sidebar
                    .frame(width: 360)
                    .background(Color(nsColor: .underPageBackgroundColor).opacity(0.35))

                Divider()

                mainArea
                    .frame(minWidth: 520, maxWidth: .infinity, maxHeight: .infinity)
            }
            .background(AppGlassBackground())
            .navigationTitle(clientDisplayName)
            .sheet(isPresented: $isShowingCustomCombinations) {
                VStack(spacing: 0) {
                    ScrollView {
                        ColorVariantConfigView(colorVariants: $colorVariants, brandColors: $brandColors, sourceSVGs: sourceSVGs)
                            .padding(20)
                    }
                    Divider()
                    HStack {
                        Spacer()
                        Button("Done") { isShowingCustomCombinations = false }
                            .buttonStyle(PrimaryGlassButtonStyle())
                            .keyboardShortcut(.defaultAction)
                    }
                    .padding(16)
                }
                .frame(minWidth: 860, minHeight: 640)
            }
            .sheet(isPresented: $isExporting) {
                ExportProgressView(
                    isExporting: $isExporting,
                    exportProgress: $exportProgress,
                    exportLog: $exportLog,
                    totalFiles: estimatedFileCount
                )
            }
            .onAppear {
                guard !didPrepareInitialState else {
                    return
                }
                
                didPrepareInitialState = true
                restorePersistedState()
                applyLaunchScenarioIfNeeded()
                
                // Avoid background tool probes when the app is hosted by XCTest.
                if !isRunningTests {
                    Task(priority: .background) {
                        let gsWorking = testBundledGhostscript()
                        await MainActor.run {
                            if gsWorking {
                                exportLog.append("✅ Ghostscript ready for CMYK conversion")
                            } else {
                                exportLog.append("⚠️ Ghostscript test failed - CMYK conversion may not work")
                            }
                        }
                    }
                }

                if launchScenario?.shouldAutoStartExport == true && !didAutoStartLaunchScenarioExport {
                    didAutoStartLaunchScenarioExport = true
                    Task { @MainActor in
                        startExport()
                    }
                }
            }
            .onChange(of: colorVariants) { _, _ in
                if shouldPersistPreferences {
                    preferencesStore.saveColorVariants(colorVariants)
                }
            }
            .onChange(of: brandColors) { _, _ in
                if shouldPersistPreferences {
                    preferencesStore.saveBrandColors(brandColors)
                }
            }
            .onChange(of: selectedExportFolder) { _, _ in
                if shouldPersistPreferences {
                    preferencesStore.saveSelectedExportFolder(selectedExportFolder)
                }
            }
            .onChange(of: lockSVGForegroundColors) { _, _ in
                if shouldPersistPreferences {
                    preferencesStore.saveLockSVGForegroundColors(lockSVGForegroundColors)
                }
            }
        }
    }
    
    // MARK: - Workbench

    private var clientDisplayName: String {
        let name = clientName.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? "Logo Exporter Pro Max" : name
    }

    private var currentWorkbenchStep: WorkbenchStep {
        WorkbenchStep(rawValue: currentStep) ?? .logos
    }

    private var logoSources: [SourceSVG] {
        let order: [AssetRole] = [.horizontal, .vertical, .icon]
        return sourceSVGs
            .filter { !$0.assetRole.isPatternAsset }
            .sorted { (order.firstIndex(of: $0.assetRole) ?? 9) < (order.firstIndex(of: $1.assetRole) ?? 9) }
    }

    private var selectedLogo: SourceSVG? {
        logoSources.first { $0.id == selectedLogoID } ?? logoSources.first
    }

    private var selectedVariant: ColorVariant? {
        colorVariants.first { $0.id == selectedVariantID } ?? colorVariants.first
    }

    private var canExport: Bool {
        !sourceSVGs.isEmpty && !colorVariants.isEmpty && !hasInvalidColorVariants
    }

    private func summary(for step: WorkbenchStep) -> String {
        switch step {
        case .logos: "\(sourceSVGs.count)"
        case .colours: "\(colorVariants.count)"
        case .clearSpace: paddingRatio.formatted(.number.precision(.fractionLength(2)))
        case .export: "\(estimatedFileCount)"
        }
    }

    private var sidebar: some View {
        VStack(spacing: 0) {
            brandHeader
                .padding(16)

            Divider()

            VStack(spacing: 2) {
                ForEach(WorkbenchStep.allCases) { step in
                    WorkbenchStepRow(
                        step: step,
                        summary: summary(for: step),
                        isCurrent: step == currentWorkbenchStep
                    ) {
                        currentStep = step.rawValue
                    }
                }
            }
            .padding(8)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    stepControls
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                if hasInvalidColorVariants {
                    Text("Fix incomplete or invalid hex values before exporting.")
                        .font(.callout)
                        .foregroundStyle(.red)
                }
                Button {
                    exportTapped()
                } label: {
                    Text("Export \(estimatedFileCount) files")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(PrimaryGlassButtonStyle())
                .disabled(!canExport)
                .accessibilityIdentifier("wizard.export")
            }
            .padding(16)
        }
    }

    private var brandHeader: some View {
        HStack(spacing: 10) {
            Text(String(clientDisplayName.prefix(1)).uppercased())
                .font(.callout.weight(.bold))
                .foregroundStyle(Color(nsColor: .windowBackgroundColor))
                .frame(width: 32, height: 32)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.primary))

            VStack(alignment: .leading, spacing: 1) {
                Text(clientName.trimmingCharacters(in: .whitespaces).isEmpty ? "No client yet" : clientName)
                    .fontWeight(.semibold)
                    .lineLimit(1)
                Text("\(brandColors.count) colours")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 8)

            Button("Brand file…") { importBrandFile() }
                .buttonStyle(SecondaryGlassButtonStyle())
                .help("Import colours and clear space from a brand file")
                .accessibilityIdentifier("wizard.importBrandFile")
        }
    }

    @ViewBuilder
    private var stepControls: some View {
        switch currentWorkbenchStep {
        case .logos:
            VStack(alignment: .leading, spacing: 6) {
                SidebarSectionLabel("Client")
                TextField("Client name, used in file names", text: $clientName)
                    .textFieldStyle(.roundedBorder)
                    .accessibilityIdentifier("wizard.clientNameField")
            }

            if let brandFileImportMessage {
                Text(brandFileImportMessage)
                    .font(.callout)
                    .foregroundStyle(brandFileImportFailed ? AppGlassPalette.amber : Color.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("wizard.importBrandFile.message")
            }

            SidebarSectionLabel("Logo files")
            AssetRoleDropAreaView(assetRole: .horizontal, items: $sourceSVGs)
            AssetRoleDropAreaView(assetRole: .vertical, items: $sourceSVGs)
            AssetRoleDropAreaView(assetRole: .icon, items: $sourceSVGs)

            if !importedLiveTextSVGs.isEmpty {
                Label(
                    "\(importedLiveTextRolesDescription) \(importedLiveTextSVGs.count == 1 ? "contains" : "contain") live text. For Illustrator-safe PDFs, outline the text (Type › Create Outlines) and export the SVG again.",
                    systemImage: "exclamationmark.triangle"
                )
                .font(.callout)
                .foregroundStyle(AppGlassPalette.amber)
                .fixedSize(horizontal: false, vertical: true)
            }

            DisclosureGroup("Pattern sources for cover photos", isExpanded: $isShowingPatternSources) {
                VStack(spacing: 10) {
                    AssetRoleDropAreaView(assetRole: .pattern1, items: $sourceSVGs)
                    AssetRoleDropAreaView(assetRole: .pattern2, items: $sourceSVGs)
                    AssetRoleDropAreaView(assetRole: .pattern3, items: $sourceSVGs)
                    AssetRoleDropAreaView(assetRole: .pattern4, items: $sourceSVGs)
                }
                .padding(.top, 8)
            }

            Toggle("Keep the logo's own colours", isOn: $lockSVGForegroundColors)
                .toggleStyle(.checkbox)
                .help("Only backgrounds change; the SVG colours stay exactly as uploaded.")

        case .colours:
            if lockSVGForegroundColors {
                Label("The logo keeps its own colours. Only backgrounds change.", systemImage: "lock")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            if brandColors.count >= 2 {
                ColorCombinationSwatchGrid(
                    colorVariants: $colorVariants,
                    brandColors: brandColors,
                    tileSize: 28,
                    labelWidth: 86,
                    spacing: 7
                )
            } else {
                Text("Add at least two brand colours, or import a brand file, to pick combinations.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            SidebarSectionLabel("Brand colours")
            BrandColorList(brandColors: $brandColors)
            AddBrandColorRow(brandColors: $brandColors)

            Button("Custom combinations…") { isShowingCustomCombinations = true }
                .buttonStyle(SecondaryGlassButtonStyle())
                .help("Colours outside the brand list, or a logo colour without a background")

        case .clearSpace:
            ClearSpaceControls(
                ratio: $paddingRatio,
                showsGuides: $showsClearSpaceGuides,
                referenceSVG: selectedLogo
            )

        case .export:
            ExportOptionsView(exportOptions: $exportOptions)

            VStack(alignment: .leading, spacing: 6) {
                SidebarSectionLabel("Save to")
                HStack {
                    Text(selectedExportFolder?.path(percentEncoded: false) ?? "No folder chosen")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer(minLength: 8)
                    Button(selectedExportFolder == nil ? "Choose…" : "Change…") { selectExportFolder() }
                        .buttonStyle(SecondaryGlassButtonStyle())
                }
            }
        }
    }

    @ViewBuilder
    private var mainArea: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                if logoSources.count > 1 {
                    Picker("Logo", selection: Binding(
                        get: { selectedLogo?.id },
                        set: { selectedLogoID = $0 }
                    )) {
                        ForEach(logoSources) { source in
                            Text(source.assetRole.displayName).tag(Optional(source.id))
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                } else if let selectedLogo {
                    Text(selectedLogo.assetRole.displayName)
                        .fontWeight(.medium)
                }
                Spacer()
                if let selectedVariant {
                    Text(selectedVariant.name)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 16)
            .frame(height: 48)

            Divider()

            if let selectedLogo, let selectedVariant {
                ExportCanvasPreview(
                    sourceSVG: selectedLogo,
                    variant: selectedVariant,
                    clearSpaceRatio: paddingRatio,
                    showsGuides: showsClearSpaceGuides
                )
                .padding(32)
                .background(AppGlassPalette.fill.opacity(0.6))
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                Divider()

                CombinationFilmstrip(
                    sourceSVG: selectedLogo,
                    variants: colorVariants,
                    clearSpaceRatio: paddingRatio,
                    selectedVariantID: Binding(
                        get: { selectedVariant.id },
                        set: { selectedVariantID = $0 }
                    )
                )
            } else {
                emptyPreview
            }
        }
    }

    private var emptyPreview: some View {
        VStack(spacing: 8) {
            Image(systemName: "square.dashed")
                .font(.system(size: 32, weight: .light))
                .foregroundStyle(.tertiary)
            Text(sourceSVGs.isEmpty ? "Drop a logo SVG in the sidebar to start." : "Pick a colour combination to see the logo here.")
                .foregroundStyle(.secondary)
            Text(sourceSVGs.isEmpty ? "Or import a brand file first for the colours and clear space." : "Colours › click a tile in the grid.")
                .font(.callout)
                .foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func exportTapped() {
        if selectedExportFolder == nil {
            selectExportFolder()
        }
        guard selectedExportFolder != nil else { return }
        startExport()
    }

    private var hasInvalidColorVariants: Bool {
        colorVariants.contains(where: hasInvalidHexValues)
    }
    
    private var shouldPersistPreferences: Bool {
        launchScenario == nil
    }
    
    private var isRunningTests: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }
    
    private func hasInvalidHexValues(in variant: ColorVariant) -> Bool {
        if !String.isValidHexColor(variant.foregroundColor) {
            return true
        }
        
        if !variant.backgroundIsTransparent && !String.isValidHexColor(variant.backgroundColor) {
            return true
        }
        
        return false
    }
    
    private var estimatedFileCount: Int {
        ExportPlanner.estimatedFileCount(
            sourceSVGs: sourceSVGs,
            colorVariants: colorVariants,
            exportOptions: exportOptions,
            paddingRatio: paddingRatio
        )
    }

    // MARK: - Brand file import
    private func importBrandFile() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.json]
        panel.title = "Import Brand File"
        panel.message = "Choose a brand file (JSON)."

        guard panel.runModal() == .OK, let url = panel.url else {
            return
        }

        applyBrandFile(at: url)
    }

    func applyBrandFile(at url: URL) {
        do {
            let brandFile = try BrandFileImport.load(contentsOf: url)
            let colorCountBefore = brandColors.count
            brandColors = brandFile.merging(into: brandColors)
            let addedColors = brandColors.count - colorCountBefore

            var parts = ["\(brandFile.brandColors.count) colours (\(addedColors) new)"]
            if let clearSpaceRatio = brandFile.clearSpaceRatio {
                paddingRatio = clearSpaceRatio
                parts.append("clear space \(Int((clearSpaceRatio * 100).rounded()))%")
            }
            if clientName.trimmingCharacters(in: .whitespaces).isEmpty, let brandName = brandFile.brandName {
                clientName = brandName
            }

            let withoutPrintValue = brandFile.brandColors.filter { color in
                PrintColorMapper.cmyk(
                    forHex: color.hex,
                    brandCMYKByHex: BrandColor.cmykByHex(brandFile.brandColors)
                ) == nil
            }
            var message = "Imported \(parts.joined(separator: ", ")) from \(brandFile.brandName ?? url.lastPathComponent)."
            if !withoutPrintValue.isEmpty {
                message += " No print value for: \(withoutPrintValue.map(\.name).joined(separator: ", "))."
            }
            brandFileImportMessage = message
            brandFileImportFailed = false
        } catch {
            brandFileImportMessage = "Import failed: \(error.localizedDescription)"
            brandFileImportFailed = true
        }
    }

    // MARK: - Folder Selection
    private func selectExportFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.title = "Select Export Folder"
        panel.message = "Choose where to save your exported logo files"
        
        if panel.runModal() == .OK {
            selectedExportFolder = panel.url
        }
    }
    
    private func restorePersistedState() {
        colorVariants = preferencesStore.loadColorVariants()
        brandColors = preferencesStore.loadBrandColors()
        selectedExportFolder = preferencesStore.loadSelectedExportFolder()
        lockSVGForegroundColors = preferencesStore.loadLockSVGForegroundColors()
    }
    
    private func applyLaunchScenarioIfNeeded() {
        guard let launchScenario else {
            return
        }
        
        if let clientName = launchScenario.clientName {
            self.clientName = clientName
        }
        
        if let currentStep = launchScenario.currentStep {
            self.currentStep = min(max(currentStep, 1), 4)
        }
        
        if let lockSVGForegroundColors = launchScenario.lockSVGForegroundColors {
            self.lockSVGForegroundColors = lockSVGForegroundColors
        }
        
        if let paddingRatio = launchScenario.paddingRatio {
            self.paddingRatio = paddingRatio
        }
        
        let seededSourceSVGs = launchScenario.resolvedSourceSVGs()
        if !seededSourceSVGs.isEmpty {
            sourceSVGs = seededSourceSVGs
        }
        
        let seededColorVariants = launchScenario.resolvedColorVariants()
        if !seededColorVariants.isEmpty {
            colorVariants = seededColorVariants
        }
        
        let seededBrandColors = launchScenario.resolvedBrandColors()
        if !seededBrandColors.isEmpty {
            brandColors = seededBrandColors
        }
        
        if let exportOptions = launchScenario.exportOptions {
            self.exportOptions = exportOptions
        }
        
        if let selectedExportFolderPath = launchScenario.selectedExportFolderPath {
            let exportFolderURL = URL(fileURLWithPath: selectedExportFolderPath, isDirectory: true)
            try? FileManager.default.createDirectory(at: exportFolderURL, withIntermediateDirectories: true)
            selectedExportFolder = exportFolderURL
        }
    }
    
    @MainActor
    private func finishExport(
        currentProgress: Int,
        userColorVariants: [ColorVariant],
        securityToken: Bool,
        exportRoot: URL
    ) {
        if securityToken {
            exportRoot.stopAccessingSecurityScopedResource()
        }


        let completionMessage = ExportSessionRunner.completionMessage(
            processedCount: currentProgress,
            userColorVariants: userColorVariants
        )
        exportLog.append(completionMessage)

        if let completionMarkerURL = launchScenario?.completionMarkerURL {
            writeCompletionMarker(
                to: completionMarkerURL,
                processedCount: currentProgress,
                totalFiles: estimatedFileCount,
                log: exportLog
            )
        }

        if launchScenario?.shouldExitAfterExport == true {
            // `terminate` can be held back by AppKit (seen with the app left idle after a
            // finished scripted export), which leaves whoever launched the app waiting forever.
            // The export is complete and the marker is written, so leave directly.
            exit(0)
        }
    }

    // MARK: - Helper Functions
    func getSVGDimensions(from url: URL) -> CGSize {
        SVGDocumentInspector.dimensions(from: url)
    }

    // MARK: - Export logic
    func startExport() {
        guard let exportRoot = selectedExportFolder else {
            exportLog.append("❌ No export folder selected")
            return
        }
        
        guard !hasInvalidColorVariants else {
            exportLog = ["❌ Fix incomplete or invalid color hex values before exporting."]
            return
        }
        
        let securityToken = exportRoot.startAccessingSecurityScopedResource()
        isExporting = true
        exportProgress = 0
        let plan = ExportPlanner.buildPlan(
            sourceSVGs: sourceSVGs,
            colorVariants: colorVariants,
            exportOptions: exportOptions,
            paddingRatio: paddingRatio,
            exportRoot: exportRoot
        )
        exportLog = ["Preparing export of \(plan.jobCount) files..."]
        let userColorVariants = colorVariants
        let exporter = AssetExporter(
            clientName: clientName,
            lockForegroundColors: lockSVGForegroundColors,
            wordmarkNamingStyle: wordmarkNamingStyle,
            exportLanguage: exportOptions.exportLanguage,
            singleLogoPackage: sourceSVGs.count == 1 && sourceSVGs.first?.assetRole.isLogo == true,
            bundleResourcePath: Bundle.main.resourcePath,
            brandCMYKByHex: BrandColor.cmykByHex(brandColors),
            logger: { message in
                Task { @MainActor in
                    exportLog.append(message)
                }
            }
        )
        
        Task.detached(priority: .userInitiated) { [self, plan, exporter, userColorVariants, securityToken, exportRoot] in
            let currentProgress = ExportSessionRunner.run(
                plan: plan,
                exporter: exporter,
                logger: { message in
                    Task { @MainActor in
                        exportLog.append(message)
                    }
                },
                progress: { progress in
                    Task { @MainActor in
                        exportProgress = Double(progress)
                    }
                }
            )
            await self.finishExport(
                currentProgress: currentProgress,
                userColorVariants: userColorVariants,
                securityToken: securityToken,
                exportRoot: exportRoot
            )
        }
    }
    
    func testBundledGhostscript() -> Bool {
        GhostscriptTool.testExecutable(bundleResourcePath: Bundle.main.resourcePath)
    }

    // MARK: - SVG Color Analysis for Debugging Complex SVGs
    func analyzeSVGColors(from url: URL) -> SVGColorAnalysis? {
        SVGDocumentInspector.analyzeColors(from: url)
    }

    private func writeCompletionMarker(
        to url: URL,
        processedCount: Int,
        totalFiles: Int,
        log: [String]
    ) {
        let marker = AppLaunchScenario.ExportCompletionMarker(
            processedCount: processedCount,
            totalFiles: totalFiles,
            log: log
        )

        guard let data = try? JSONEncoder().encode(marker) else {
            return
        }

        try? FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try? data.write(to: url)
    }
}

#Preview {
    ContentView()
}
