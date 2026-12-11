import SwiftUI

/// The four steps of the workbench sidebar.
enum WorkbenchStep: Int, CaseIterable, Identifiable {
    case logos = 1
    case colours
    case clearSpace
    case export

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .logos: "Logos"
        case .colours: "Colours"
        case .clearSpace: "Clear space"
        case .export: "Export"
        }
    }
}

struct WorkbenchStepRow: View {
    let step: WorkbenchStep
    let summary: String
    let isCurrent: Bool
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Text("\(step.rawValue)")
                    .font(.caption.weight(.semibold))
                    .monospacedDigit()
                    .frame(width: 20, height: 20)
                    .foregroundStyle(isCurrent ? Color(nsColor: .windowBackgroundColor) : Color.secondary)
                    .background(Circle().fill(isCurrent ? Color.primary : AppGlassPalette.fillStrong))

                Text(step.title)
                    .fontWeight(isCurrent ? .medium : .regular)
                    .foregroundStyle(isCurrent ? Color.primary : Color.secondary)

                Spacer(minLength: 8)

                Text(summary)
                    .font(.callout)
                    .monospacedDigit()
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 8)
            .frame(height: 32)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(isCurrent ? AppGlassPalette.fillStrong : (isHovered ? AppGlassPalette.fill : .clear))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityIdentifier("workbench.step.\(step.rawValue)")
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
    }
}

/// The exact canvas an export produces: logo plus clear space (ratio × logo height) on every side,
/// with the background colour or a checkerboard for transparent files.
struct ExportCanvasPreview: View {
    let sourceSVG: SourceSVG
    let variant: ColorVariant
    let clearSpaceRatio: Double
    var showsGuides: Bool = false
    var showsCanvasEdge: Bool = true

    private var logoSize: CGSize {
        let size = SVGDocumentInspector.dimensions(from: sourceSVG.url)
        return size.width > 0 && size.height > 0 ? size : CGSize(width: 1, height: 1)
    }

    var body: some View {
        GeometryReader { geometry in
            let ratio = max(clearSpaceRatio, 0)
            let logoAspect = logoSize.width / logoSize.height
            // Canvas sides measured in logo heights.
            let canvasWidthUnits = logoAspect + 2 * ratio
            let canvasHeightUnits = 1 + 2 * ratio
            let unit = min(geometry.size.width / canvasWidthUnits, geometry.size.height / canvasHeightUnits)
            let canvas = CGSize(width: canvasWidthUnits * unit, height: canvasHeightUnits * unit)
            let logo = CGSize(width: logoAspect * unit, height: unit)

            ZStack {
                if variant.backgroundIsTransparent {
                    TransparentPreviewBackground(tileSize: max(canvas.height / 14, 6))
                } else {
                    Rectangle().fill(Color.preview(hex: variant.backgroundColor))
                }

                LiveSVGColorPreview(
                    sourceSVGURL: sourceSVG.url,
                    foregroundColor: variant.foregroundColor,
                    backgroundColor: variant.backgroundColor,
                    isTransparent: variant.backgroundIsTransparent
                )
                .frame(width: logo.width, height: logo.height)

                if showsGuides {
                    Rectangle()
                        .strokeBorder(
                            Color.preview(hex: variant.foregroundColor).opacity(0.45),
                            style: StrokeStyle(lineWidth: 1, dash: [4, 4])
                        )
                        .frame(width: logo.width, height: logo.height)
                        .accessibilityHidden(true)
                }
            }
            .frame(width: canvas.width, height: canvas.height)
            .clipped()
            .overlay(
                Rectangle()
                    .strokeBorder(Color.primary.opacity(showsCanvasEdge ? 0.08 : 0), lineWidth: 1)
            )
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(sourceSVG.assetRole.displayName) logo, \(variant.name)")
    }
}

/// One small preview per colour combination, under the large preview.
struct CombinationFilmstrip: View {
    let sourceSVG: SourceSVG
    let variants: [ColorVariant]
    let clearSpaceRatio: Double
    @Binding var selectedVariantID: ColorVariant.ID?

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 10) {
                ForEach(variants) { variant in
                    let isSelected = variant.id == selectedVariantID
                    Button {
                        selectedVariantID = variant.id
                    } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            ExportCanvasPreview(
                                sourceSVG: sourceSVG,
                                variant: variant,
                                clearSpaceRatio: clearSpaceRatio,
                                showsCanvasEdge: false
                            )
                            .padding(6)
                            .frame(width: 140, height: 80)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(AppGlassPalette.fill)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .strokeBorder(Color.accentColor, lineWidth: 2)
                                    .opacity(isSelected ? 1 : 0)
                            )

                            Text(variant.name)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.tail)
                                .frame(width: 140, alignment: .leading)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
    }
}

/// Clear space as a share of the logo height, with what it means in pixels.
struct ClearSpaceControls: View {
    @Binding var ratio: Double
    @Binding var showsGuides: Bool
    let referenceSVG: SourceSVG?

    private let presets: [Double] = [0, 0.25, 0.5, 1]

    private var pixelsAt2000: Int? {
        guard let referenceSVG else { return nil }
        let layout = ExportCanvasLayout.make(
            svgDimensions: SVGDocumentInspector.dimensions(from: referenceSVG.url),
            targetResolution: 2000,
            clearSpaceRatio: ratio
        )
        return Int(layout.clearSpace)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Clear space")
                Spacer()
                Text("\(ratio, format: .number.precision(.fractionLength(2))) × logo height")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }

            Slider(value: $ratio, in: 0...2, step: 0.05)
                .accessibilityLabel("Clear space as a share of logo height")

            HStack(spacing: 6) {
                ForEach(presets, id: \.self) { preset in
                    Button {
                        ratio = preset
                    } label: {
                        Text(preset, format: .number.precision(.fractionLength(preset == 0 ? 0 : 2)))
                            .monospacedDigit()
                            .font(.callout.weight(.medium))
                            .padding(.horizontal, 10)
                            .frame(height: 24)
                            .foregroundStyle(ratio == preset ? Color(nsColor: .windowBackgroundColor) : Color.secondary)
                            .background(Capsule().fill(ratio == preset ? Color.primary : AppGlassPalette.fill))
                    }
                    .buttonStyle(.plain)
                }
            }

            if let pixelsAt2000 {
                Text("At 2000 px on the longest side: \(pixelsAt2000) px on every side.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Toggle("Show clear space in the preview", isOn: $showsGuides)
                .toggleStyle(.checkbox)
        }
    }
}

/// Brand colours as a plain list: swatch, name, hex and print value.
struct BrandColorList: View {
    @Binding var brandColors: [BrandColor]

    var body: some View {
        VStack(spacing: 0) {
            ForEach(brandColors) { color in
                HStack(spacing: 10) {
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(Color.preview(hex: color.hex))
                        .overlay(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .strokeBorder(Color.primary.opacity(0.1), lineWidth: 1)
                        )
                        .frame(width: 20, height: 20)

                    Text(color.name)
                        .fontWeight(.medium)
                        .lineLimit(1)

                    Spacer(minLength: 8)

                    VStack(alignment: .trailing, spacing: 1) {
                        Text(color.hex.uppercased())
                        if let cmyk = color.cmyk {
                            Text("C\(Int(cmyk.c.rounded())) M\(Int(cmyk.m.rounded())) Y\(Int(cmyk.y.rounded())) K\(Int(cmyk.k.rounded()))")
                        } else {
                            Text("No CMYK value")
                                .foregroundStyle(AppGlassPalette.amber)
                        }
                    }
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)

                    Button {
                        brandColors.removeAll { $0.id == color.id }
                    } label: {
                        Image(systemName: "minus.circle")
                            .foregroundStyle(.tertiary)
                    }
                    .buttonStyle(.borderless)
                    .help("Remove \(color.name)")
                    .accessibilityLabel("Remove \(color.name)")
                }
                .padding(.vertical, 7)

                if color.id != brandColors.last?.id {
                    Divider()
                }
            }
        }
    }
}

struct AddBrandColorRow: View {
    @Binding var brandColors: [BrandColor]

    @State private var name = ""
    @State private var hex = "#"

    var body: some View {
        HStack(spacing: 8) {
            TextField("Name", text: $name)
                .textFieldStyle(.roundedBorder)
            TextField("#000000", text: $hex)
                .textFieldStyle(.roundedBorder)
                .font(.body.monospaced())
                .frame(width: 92)
                .onChange(of: hex) { _, newValue in
                    hex = String.formatHexInput(newValue)
                }
            Button("Add") {
                brandColors.append(
                    BrandColor(name: name.isEmpty ? "Colour \(brandColors.count + 1)" : name, hex: hex)
                )
                name = ""
                hex = "#"
            }
            .buttonStyle(SecondaryGlassButtonStyle())
            .disabled(!String.isValidHexColor(hex))
        }
    }
}

struct SidebarSectionLabel: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
    }
}
