import SwiftUI

struct ExportOptionsView: View {
    @Binding var exportOptions: ExportOptions
    
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 8) {
                SidebarSectionLabel("Formats")
                ForEach(ExportFormat.allCases) { format in
                    Toggle(isOn: formatBinding(for: format)) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(format.rawValue)
                            Text(formatDescription(for: format))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .toggleStyle(.checkbox)
                }
            }

            if exportOptions.selectedFormats.contains(.png) || exportOptions.selectedFormats.contains(.jpg) {
                VStack(alignment: .leading, spacing: 8) {
                    SidebarSectionLabel("PNG and JPG sizes")
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())],
                              alignment: .leading, spacing: 6) {
                        ForEach(ExportResolution.allCases) { resolution in
                            Toggle(resolution.rawValue, isOn: resolutionBinding(for: resolution))
                                .toggleStyle(.checkbox)
                                .monospacedDigit()
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                SidebarSectionLabel("Web and social")
                Toggle(isOn: $exportOptions.includeWebAndSocialAssets) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Add the 02 Web & Social pack")
                        Text("Favicons, touch and web-app icons, manifest, profile, OG and cover images.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .toggleStyle(.checkbox)
            }

            VStack(alignment: .leading, spacing: 8) {
                SidebarSectionLabel("Folder and file names")
                Picker("Folder and file names", selection: $exportOptions.exportLanguage) {
                    ForEach(ExportLanguage.allCases) { language in
                        Text(language.displayName).tag(language)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }
        }
    }

    private func formatBinding(for format: ExportFormat) -> Binding<Bool> {
        Binding(
            get: { exportOptions.selectedFormats.contains(format) },
            set: { isSelected in
                if isSelected {
                    exportOptions.selectedFormats.insert(format)
                } else {
                    exportOptions.selectedFormats.remove(format)
                }
            }
        )
    }

    private func resolutionBinding(for resolution: ExportResolution) -> Binding<Bool> {
        Binding(
            get: { exportOptions.selectedResolutions.contains(resolution) },
            set: { isSelected in
                if isSelected {
                    exportOptions.selectedResolutions.insert(resolution)
                } else {
                    exportOptions.selectedResolutions.remove(resolution)
                }
            }
        )
    }
    
    private func formatDescription(for format: ExportFormat) -> String {
        switch format {
        case .png:
            return "Screens, with transparency."
        case .jpg:
            return "Solid backgrounds only; transparent ones go to PNG."
        case .svg:
            return "Scalable, for the web."
        case .pdf:
            return "For print. Solid backgrounds only; transparent ones go to SVG."
        }
    }
}
