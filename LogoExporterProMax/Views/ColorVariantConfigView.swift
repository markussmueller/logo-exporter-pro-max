import SVGView
import SwiftUI

struct ColorVariantConfigView: View {
    @Binding var colorVariants: [ColorVariant]
    @Binding var brandColors: [BrandColor]
    let sourceSVGs: [SourceSVG]
    
    @State private var newForegroundColor = "#000000"
    @State private var newBackgroundColor = "#FFFFFF"
    @State private var newBackgroundIsTransparent = true
    @State private var selectedForegroundBrandColor: BrandColor?
    @State private var selectedBackgroundBrandColor: BrandColor?
    
    @State private var newBrandColorName = ""
    @State private var newBrandColorHex = "#000000"
    
    private var isNewBrandColorValid: Bool {
        String.isValidHexColor(newBrandColorHex)
    }
    
    private var isNewVariantValid: Bool {
        if !String.isValidHexColor(newForegroundColor) {
            return false
        }
        
        if !newBackgroundIsTransparent && !String.isValidHexColor(newBackgroundColor) {
            return false
        }
        
        return true
    }

    private var previewSourceSVG: SourceSVG? {
        sourceSVGs.first(where: { $0.assetRole == .horizontal })
            ?? sourceSVGs.first(where: { $0.assetRole == .vertical })
            ?? sourceSVGs.first(where: { $0.assetRole == .icon })
            ?? sourceSVGs.first
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Brand Colors and Variants")
                .font(.title2.weight(.bold))
                .foregroundStyle(AppGlassPalette.ink)
            
            Text("First define your brand colors, then create color combinations")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            
            VStack(alignment: .leading, spacing: 12) {
                Text("Brand Colors")
                    .font(.headline)
                
                if !brandColors.isEmpty {
                    LazyVGrid(columns: [
                        GridItem(.flexible()),
                        GridItem(.flexible()),
                        GridItem(.flexible())
                    ], spacing: 8) {
                        ForEach(brandColors) { brandColor in
                            BrandColorItemView(
                                brandColor: brandColor,
                                onDelete: {
                                    if let index = brandColors.firstIndex(where: { $0.id == brandColor.id }) {
                                        brandColors.remove(at: index)
                                    }
                                }
                            )
                        }
                    }
                }
                
                HStack(spacing: 12) {
                    TextField("Color name", text: $newBrandColorName)
                        .textFieldStyle(.roundedBorder)
                    
                    HStack(spacing: 8) {
                        Circle()
                            .fill(Color.preview(hex: newBrandColorHex))
                            .frame(width: 24, height: 24)
                            .overlay(Circle().stroke(Color.gray.opacity(0.3), lineWidth: 1))
                        
                        TextField("#FF0000", text: $newBrandColorHex)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 80)
                            .font(.caption.monospaced())
                            .onChange(of: newBrandColorHex) { _, newValue in
                                newBrandColorHex = String.formatHexInput(newValue)
                            }
                    }
                    
                    Button("Add") {
                        let brandColor = BrandColor(
                            name: newBrandColorName.isEmpty ? "Color \(brandColors.count + 1)" : newBrandColorName,
                            hex: newBrandColorHex
                        )
                        brandColors.append(brandColor)
                        newBrandColorName = ""
                        
                        let defaultColors = ["#000000", "#FFFFFF", "#FF0000", "#0000FF", "#00FF00"]
                        let nextIndex = brandColors.count % defaultColors.count
                        newBrandColorHex = defaultColors[nextIndex]
                    }
                    .buttonStyle(PrimaryGlassButtonStyle())
                    .disabled(!isNewBrandColorValid)
                }
                
                Text("Define your brand colors first to use them consistently in variants")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .padding()
            .glassCard(tint: AppGlassPalette.sky.opacity(0.26), cornerRadius: 24)

            if brandColors.count >= 2 {
                ColorCombinationSwatchGrid(
                    colorVariants: $colorVariants,
                    brandColors: brandColors
                )
                .padding()
                .glassCard(tint: AppGlassPalette.peach.opacity(0.2), cornerRadius: 24)
            }

            if let previewSourceSVG {
                HStack(spacing: 20) {
                    VStack {
                        Text("Original")
                            .font(.caption)
                        ZStack {
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .fill(AppGlassPalette.surfaceStrong)

                            TransparentPreviewBackground(tileSize: 12)
                                .opacity(0.92)

                            SVGThumbnailView(url: previewSourceSVG.url)
                                .padding(12)
                        }
                        .frame(width: 120, height: 72)
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .stroke(AppGlassPalette.border.opacity(0.9), lineWidth: 1)
                        )
                        .shadow(color: Color.black.opacity(0.05), radius: 10, x: 0, y: 5)
                    }
                    
                    ForEach(colorVariants.prefix(3)) { variant in
                        VStack {
                            Text(variant.name)
                                .font(.caption)
                                .lineLimit(1)
                            
                            VStack(spacing: 6) {
                                ColorCombinationPreview(
                                    foregroundColor: variant.foregroundColor,
                                    backgroundColor: variant.backgroundColor,
                                    isTransparent: variant.backgroundIsTransparent,
                                    sourceSVGURL: previewSourceSVG.url,
                                    size: 40
                                )
                                
                                VStack(spacing: 2) {
                                    Text("FG: \(variant.foregroundColor)")
                                        .font(.caption2.monospaced())
                                        .foregroundStyle(.secondary)
                                    if !variant.backgroundIsTransparent {
                                        Text("BG: \(variant.backgroundColor)")
                                            .font(.caption2.monospaced())
                                            .foregroundStyle(.secondary)
                                    } else {
                                        Text("Transparent")
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                            .italic()
                                    }
                                }
                            }
                            .frame(width: 80)
                        }
                    }
                }
                .padding(.vertical)
                .padding(.horizontal, 6)
            }
            
            if !colorVariants.isEmpty {
                Text("Color Variants (\(colorVariants.count))")
                    .font(.headline)
                
                LazyVGrid(columns: [
                    GridItem(.flexible()),
                    GridItem(.flexible())
                ], spacing: 12) {
                    ForEach(colorVariants) { variant in
                        ColorVariantRow(
                            variant: variant,
                            previewSourceURL: previewSourceSVG?.url,
                            onUpdate: { updatedVariant in
                                if let index = colorVariants.firstIndex(where: { $0.id == variant.id }) {
                                    colorVariants[index] = updatedVariant
                                }
                            },
                            onDelete: {
                                if let index = colorVariants.firstIndex(where: { $0.id == variant.id }) {
                                    colorVariants.remove(at: index)
                                }
                            }
                        )
                    }
                }
            }
            
            VStack(alignment: .leading, spacing: 12) {
                Text("Add New Variant")
                    .font(.headline)
                
                VStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 6) {
                        Toggle("Foreground-only variant", isOn: $newBackgroundIsTransparent)
                            .toggleStyle(.checkbox)

                        Text("Transparent PNG and SVG versions are always generated automatically for each foreground color. Turn this on only if you want to keep a foreground color without adding a solid background combination.")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Foreground Color")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            
                            if !brandColors.isEmpty {
                                Picker("Foreground Color", selection: $selectedForegroundBrandColor) {
                                    Text("Custom...").tag(nil as BrandColor?)
                                    ForEach(brandColors) { brandColor in
                                        ForegroundColorPickerRow(brandColor: brandColor)
                                            .tag(brandColor as BrandColor?)
                                    }
                                }
                                .pickerStyle(.menu)
                                .onChange(of: selectedForegroundBrandColor) { _, newBrandColor in
                                    if let brandColor = newBrandColor {
                                        newForegroundColor = brandColor.hex
                                    }
                                }
                            }
                            
                            if selectedForegroundBrandColor == nil {
                                HStack(spacing: 8) {
                                    Circle()
                                        .fill(Color.preview(hex: newForegroundColor))
                                        .frame(width: 24, height: 24)
                                        .overlay(Circle().stroke(Color.gray.opacity(0.3), lineWidth: 1))
                                    
                                    TextField("#FF0000", text: $newForegroundColor)
                                        .textFieldStyle(.roundedBorder)
                                        .frame(width: 80)
                                        .font(.caption.monospaced())
                                        .onChange(of: newForegroundColor) { _, newValue in
                                            newForegroundColor = String.formatHexInput(newValue)
                                        }
                                }
                            } else {
                                HStack(spacing: 8) {
                                    Circle()
                                        .fill(Color.preview(hex: newForegroundColor))
                                        .frame(width: 24, height: 24)
                                        .overlay(Circle().stroke(Color.gray.opacity(0.3), lineWidth: 1))
                                    Text(selectedForegroundBrandColor?.name ?? "")
                                        .font(.caption)
                                }
                            }
                        }
                        
                        if !newBackgroundIsTransparent {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Background Color")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                
                                if !brandColors.isEmpty {
                                    Picker("Background Color", selection: $selectedBackgroundBrandColor) {
                                        Text("Custom...").tag(nil as BrandColor?)
                                        ForEach(brandColors) { brandColor in
                                            BackgroundColorPickerRow(brandColor: brandColor)
                                                .tag(brandColor as BrandColor?)
                                        }
                                    }
                                    .pickerStyle(.menu)
                                    .onChange(of: selectedBackgroundBrandColor) { _, newBrandColor in
                                        if let brandColor = newBrandColor {
                                            newBackgroundColor = brandColor.hex
                                        }
                                    }
                                }
                                
                                if selectedBackgroundBrandColor == nil {
                                    HStack(spacing: 8) {
                                        Circle()
                                            .fill(Color.preview(hex: newBackgroundColor))
                                            .frame(width: 24, height: 24)
                                            .overlay(Circle().stroke(Color.gray.opacity(0.3), lineWidth: 1))
                                        
                                        TextField("#FFFFFF", text: $newBackgroundColor)
                                            .textFieldStyle(.roundedBorder)
                                            .frame(width: 80)
                                            .font(.caption.monospaced())
                                            .onChange(of: newBackgroundColor) { _, newValue in
                                                newBackgroundColor = String.formatHexInput(newValue)
                                            }
                                    }
                                } else {
                                    HStack(spacing: 8) {
                                        Circle()
                                            .fill(Color.preview(hex: newBackgroundColor))
                                            .frame(width: 24, height: 24)
                                            .overlay(Circle().stroke(Color.gray.opacity(0.3), lineWidth: 1))
                                        Text(selectedBackgroundBrandColor?.name ?? "")
                                            .font(.caption)
                                    }
                                }
                            }
                        }
                        
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Preview")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            ColorCombinationPreview(
                                foregroundColor: newForegroundColor,
                                backgroundColor: newBackgroundColor,
                                isTransparent: newBackgroundIsTransparent,
                                sourceSVGURL: previewSourceSVG?.url,
                                size: 32
                            )
                        }
                        
                        Button("Add") {
                            let foregroundBrandColorName = selectedForegroundBrandColor?.name
                            let backgroundBrandColorName = selectedBackgroundBrandColor?.name
                            let autoGeneratedName: String
                            
                            if newBackgroundIsTransparent {
                                autoGeneratedName = foregroundBrandColorName ?? "Color \(colorVariants.count + 1)"
                            } else {
                                let fgName = foregroundBrandColorName ?? "Color"
                                let bgName = backgroundBrandColorName ?? "Background"
                                autoGeneratedName = "\(fgName) auf \(bgName)"
                            }
                            
                            let variant = ColorVariant(
                                name: autoGeneratedName,
                                foregroundColor: newForegroundColor,
                                backgroundColor: newBackgroundColor,
                                backgroundIsTransparent: newBackgroundIsTransparent,
                                foregroundColorName: foregroundBrandColorName
                            )
                            colorVariants.append(variant)
                            selectedForegroundBrandColor = nil
                            selectedBackgroundBrandColor = nil
                            newForegroundColor = "#000000"
                            newBackgroundColor = "#FFFFFF"
                        }
                        .buttonStyle(PrimaryGlassButtonStyle())
                        .disabled(!isNewVariantValid)
                    }
                    
                    VStack(alignment: .leading, spacing: 4) {
                        if selectedForegroundBrandColor != nil || selectedBackgroundBrandColor != nil {
                            let foregroundName = selectedForegroundBrandColor?.name ?? "Color"
                            let backgroundName = selectedBackgroundBrandColor?.name ?? "Background"
                            let previewName = newBackgroundIsTransparent ? foregroundName : "\(foregroundName) auf \(backgroundName)"
                            
                            HStack {
                                Text("Preview name:")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                Text(previewName)
                                    .font(.caption2)
                                    .fontWeight(.semibold)
                                    .foregroundStyle(.primary)
                            }
                        }
                        
                        Text("Names are auto-generated: \"Foreground auf Background\" for solid variants, just \"Foreground\" for foreground-only entries. Use brand colors above or enter hex colors with # (e.g., #FF0000).")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding()
            .glassCard(tint: AppGlassPalette.mint.opacity(0.2), cornerRadius: 24)
        }
    }
}

struct ColorCombinationPreview: View {
    let foregroundColor: String
    let backgroundColor: String
    let isTransparent: Bool
    let sourceSVGURL: URL?
    let size: CGFloat
    
    init(
        foregroundColor: String,
        backgroundColor: String,
        isTransparent: Bool,
        sourceSVGURL: URL? = nil,
        size: CGFloat = 20
    ) {
        self.foregroundColor = foregroundColor
        self.backgroundColor = backgroundColor
        self.isTransparent = isTransparent
        self.sourceSVGURL = sourceSVGURL
        self.size = size
    }

    private var previewWidth: CGFloat {
        max(size * 2.2, 44)
    }

    private var previewHeight: CGFloat {
        max(size * 1.35, 28)
    }

    private var cornerRadius: CGFloat {
        max(size * 0.34, 10)
    }
    
    var body: some View {
        ZStack {
            if isTransparent {
                TransparentPreviewBackground(tileSize: max(size / 2.6, 8))
            } else {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(Color.preview(hex: backgroundColor))
            }

            if let sourceSVGURL {
                LiveSVGColorPreview(
                    sourceSVGURL: sourceSVGURL,
                    foregroundColor: foregroundColor,
                    backgroundColor: backgroundColor,
                    isTransparent: isTransparent
                )
                .padding(.horizontal, max(size * 0.26, 8))
                .padding(.vertical, max(size * 0.18, 6))
            } else {
                GenericColorPreviewMark(
                    foregroundColor: foregroundColor,
                    isTransparent: isTransparent
                )
                .padding(.horizontal, max(size * 0.26, 8))
                .padding(.vertical, max(size * 0.18, 6))
            }
        }
        .frame(width: previewWidth, height: previewHeight)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .stroke(Color.gray.opacity(0.4), lineWidth: 1)
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(isTransparent ? "Foreground-only preview" : "Foreground and background preview")
    }
}

struct TransparentPreviewBackground: View {
    let tileSize: CGFloat

    var body: some View {
        GeometryReader { geometry in
            let columns = max(Int(ceil(geometry.size.width / tileSize)), 1)
            let rows = max(Int(ceil(geometry.size.height / tileSize)), 1)

            VStack(spacing: 0) {
                ForEach(0..<rows, id: \.self) { row in
                    HStack(spacing: 0) {
                        ForEach(0..<columns, id: \.self) { column in
                            Rectangle()
                                .fill((row + column).isMultiple(of: 2) ? Color.white : Color.gray.opacity(0.16))
                                .frame(width: tileSize, height: tileSize)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.white)
        }
    }
}

private struct GenericColorPreviewMark: View {
    let foregroundColor: String
    let isTransparent: Bool

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: isTransparent ? "seal" : "seal.fill")
                .font(.system(size: 15, weight: .semibold))
            Text("Aa")
                .font(.system(size: 14, weight: .bold, design: .rounded))
        }
        .foregroundStyle(Color.preview(hex: foregroundColor))
        .minimumScaleFactor(0.7)
        .lineLimit(1)
    }
}

struct LiveSVGColorPreview: View {
    let sourceSVGURL: URL
    let foregroundColor: String
    let backgroundColor: String
    let isTransparent: Bool

    @State private var renderedPreviewURL: URL?

    private var cacheKey: String {
        [
            sourceSVGURL.path,
            foregroundColor.uppercased(),
            backgroundColor.uppercased(),
            isTransparent.description
        ]
        .joined(separator: "|")
    }

    var body: some View {
        SVGThumbnailView(url: renderedPreviewURL ?? sourceSVGURL)
            .scaledToFit()
            .task(id: cacheKey) {
                renderedPreviewURL = await SVGColorPreviewCache.shared.previewURL(
                    for: sourceSVGURL,
                    foregroundColor: foregroundColor,
                    backgroundColor: backgroundColor,
                    isTransparent: isTransparent
                )
            }
    }
}

private actor SVGColorPreviewCache {
    static let shared = SVGColorPreviewCache()

    private var cachedPreviewURLs: [String: URL] = [:]

    func previewURL(
        for sourceSVGURL: URL,
        foregroundColor: String,
        backgroundColor: String,
        isTransparent: Bool
    ) -> URL? {
        let cacheKey = [
            sourceSVGURL.path,
            foregroundColor.uppercased(),
            backgroundColor.uppercased(),
            isTransparent.description
        ]
        .joined(separator: "|")

        if let cachedPreviewURL = cachedPreviewURLs[cacheKey],
           FileManager.default.fileExists(atPath: cachedPreviewURL.path) {
            return cachedPreviewURL
        }

        guard let svgData = try? Data(contentsOf: sourceSVGURL),
              let svgString = Self.decodeSVGString(from: svgData) else {
            return nil
        }

        let previewVariant = Variant(
            svgID: UUID(),
            foregroundColor: .init(hex: foregroundColor, name: nil),
            backgroundColor: isTransparent ? nil : .init(hex: backgroundColor, name: nil),
            backgroundIsTransparent: isTransparent
        )

        let result = SVGColorProcessor(lockForegroundColors: false)
            .applyColorOverrides(svgString: svgString, variant: previewVariant)

        let previewURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("svg-preview-\(UUID().uuidString).svg")

        do {
            try result.svgString.write(to: previewURL, atomically: true, encoding: .utf8)
            cachedPreviewURLs[cacheKey] = previewURL
            return previewURL
        } catch {
            return nil
        }
    }

    private static func decodeSVGString(from data: Data) -> String? {
        if let utf8 = String(data: data, encoding: .utf8) {
            return utf8
        }

        if let utf16 = String(data: data, encoding: .utf16) {
            return utf16
        }

        if let unicode = String(data: data, encoding: .unicode) {
            return unicode
        }

        return nil
    }
}

struct ForegroundColorPickerRow: View {
    let brandColor: BrandColor
    
    var body: some View {
        HStack {
            Circle()
                .fill(Color.preview(hex: brandColor.hex))
                .frame(width: 12, height: 12)
            Text(brandColor.name)
        }
    }
}

struct BackgroundColorPickerRow: View {
    let brandColor: BrandColor
    
    var body: some View {
        HStack {
            Circle()
                .fill(Color.preview(hex: brandColor.hex))
                .frame(width: 12, height: 12)
            Text(brandColor.name)
        }
    }
}

struct BrandColorItemView: View {
    let brandColor: BrandColor
    let onDelete: () -> Void
    
    var body: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(Color.preview(hex: brandColor.hex))
                .frame(width: 20, height: 20)
                .overlay(Circle().stroke(Color.gray.opacity(0.3), lineWidth: 1))
            
            VStack(alignment: .leading, spacing: 2) {
                Text(brandColor.name)
                    .font(.caption)
                    .bold()
                Text(brandColor.hex)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                if let cmyk = brandColor.cmyk {
                    Text("C\(Int(cmyk.c.rounded())) M\(Int(cmyk.m.rounded())) Y\(Int(cmyk.y.rounded())) K\(Int(cmyk.k.rounded()))")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
            
            Spacer()
            
            Button(role: .destructive, action: onDelete) {
                Image(systemName: "trash")
                    .font(.caption2)
            }
            .buttonStyle(.borderless)
        }
        .padding(8)
        .glassCard(tint: AppGlassPalette.sky.opacity(0.16), cornerRadius: 18)
    }
}

struct ColorVariantRow: View {
    let variant: ColorVariant
    let previewSourceURL: URL?
    let onUpdate: (ColorVariant) -> Void
    let onDelete: () -> Void
    
    @State private var isEditing = false
    @State private var editName = ""
    @State private var editForegroundColor = ""
    @State private var editBackgroundColor = ""
    @State private var editBackgroundIsTransparent = true
    
    private var isEditedVariantValid: Bool {
        if !String.isValidHexColor(editForegroundColor) {
            return false
        }
        
        if !editBackgroundIsTransparent && !String.isValidHexColor(editBackgroundColor) {
            return false
        }
        
        return true
    }
    
    var body: some View {
        VStack(spacing: 8) {
            if isEditing {
                VStack(spacing: 8) {
                    TextField("Name", text: $editName)
                        .textFieldStyle(.roundedBorder)
                        .font(.caption)
                    
                    VStack(spacing: 6) {
                        HStack(spacing: 6) {
                            Text("FG:")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .frame(width: 20, alignment: .leading)
                            
                            Circle()
                                .fill(Color.preview(hex: editForegroundColor))
                                .frame(width: 16, height: 16)
                                .overlay(Circle().stroke(Color.gray.opacity(0.3), lineWidth: 0.5))
                            
                            TextField("#FF0000", text: $editForegroundColor)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 70)
                                .font(.caption2.monospaced())
                                .onChange(of: editForegroundColor) { _, newValue in
                                    editForegroundColor = String.formatHexInput(newValue)
                                }
                        }
                        
                        if !editBackgroundIsTransparent {
                            HStack(spacing: 6) {
                                Text("BG:")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .frame(width: 20, alignment: .leading)
                                
                                Circle()
                                    .fill(Color.preview(hex: editBackgroundColor))
                                    .frame(width: 16, height: 16)
                                    .overlay(Circle().stroke(Color.gray.opacity(0.3), lineWidth: 0.5))
                                
                                TextField("#FFFFFF", text: $editBackgroundColor)
                                    .textFieldStyle(.roundedBorder)
                                    .frame(width: 70)
                                    .font(.caption2.monospaced())
                                    .onChange(of: editBackgroundColor) { _, newValue in
                                        editBackgroundColor = String.formatHexInput(newValue)
                                    }
                            }
                        }
                        
                        HStack {
                            Toggle("Foreground-only variant", isOn: $editBackgroundIsTransparent)
                                .toggleStyle(.checkbox)
                                .font(.caption2)
                            Spacer()
                        }
                    }
                    
                    HStack {
                        Button("Cancel") {
                            resetEditingState()
                            isEditing = false
                        }
                        .buttonStyle(SecondaryGlassButtonStyle())
                        .font(.caption2)
                        
                        Button("Save") {
                            let updatedVariant = variant.updated(
                                name: editName.isEmpty ? "Unnamed" : editName,
                                foregroundColor: editForegroundColor,
                                backgroundColor: editBackgroundColor,
                                backgroundIsTransparent: editBackgroundIsTransparent
                            )
                            onUpdate(updatedVariant)
                            isEditing = false
                        }
                        .buttonStyle(PrimaryGlassButtonStyle())
                        .font(.caption2)
                        .disabled(!isEditedVariantValid)
                    }
                }
                .padding(8)
                .glassCard(tint: AppGlassPalette.sky.opacity(0.2), cornerRadius: 18)
            } else {
                HStack {
                    ColorCombinationPreview(
                        foregroundColor: variant.foregroundColor,
                        backgroundColor: variant.backgroundColor,
                        isTransparent: variant.backgroundIsTransparent,
                        sourceSVGURL: previewSourceURL,
                        size: 20
                    )
                    
                    VStack(alignment: .leading, spacing: 2) {
                        Text(variant.name)
                            .font(.caption)
                            .bold()
                        HStack(spacing: 4) {
                            Text("FG:")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                            Text(variant.foregroundColor)
                                .font(.caption2.monospaced())
                                .foregroundStyle(.secondary)
                            if !variant.backgroundIsTransparent {
                                Text("BG:")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                Text(variant.backgroundColor)
                                    .font(.caption2.monospaced())
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    
                    Spacer()
                    
                    Button {
                        initializeEditingState()
                        isEditing = true
                    } label: {
                        Image(systemName: "pencil")
                            .font(.caption)
                    }
                    .buttonStyle(.borderless)
                    
                    Button(role: .destructive, action: onDelete) {
                        Image(systemName: "trash")
                            .font(.caption)
                    }
                    .buttonStyle(.borderless)
                }
                .padding(8)
                .glassCard(tint: AppGlassPalette.mint.opacity(0.14), cornerRadius: 18)
            }
        }
    }
    
    private func initializeEditingState() {
        editName = variant.name
        editForegroundColor = variant.foregroundColor
        editBackgroundColor = variant.backgroundColor
        editBackgroundIsTransparent = variant.backgroundIsTransparent
    }
    
    private func resetEditingState() {
        editName = variant.name
        editForegroundColor = variant.foregroundColor
        editBackgroundColor = variant.backgroundColor
        editBackgroundIsTransparent = variant.backgroundIsTransparent
    }
}
