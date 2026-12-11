import SwiftUI

/// Every foreground/background pair of the brand colours as a tile:
/// the tile is the background, the dot is the logo colour.
/// One click adds the pair as a colour variant, a second click removes it.
struct ColorCombinationSwatchGrid: View {
    @Binding var colorVariants: [ColorVariant]
    let brandColors: [BrandColor]

    var tileSize: CGFloat = 44
    var labelWidth: CGFloat = 96
    var spacing: CGFloat = 10

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("Combinations")
                    .font(.headline)
                Spacer()
                Text("\(selectedCount) selected")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }

            Text("Tile = background, dot = logo colour. Click a tile to add or remove that pair.")
                .font(.caption)
                .foregroundStyle(.secondary)

            VStack(alignment: .leading, spacing: spacing) {
                HStack(spacing: spacing) {
                    Text("Logo ↓")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .frame(width: labelWidth, alignment: .leading)

                    ForEach(brandColors) { background in
                        Capsule()
                            .fill(Color.preview(hex: background.hex))
                            .overlay(Capsule().strokeBorder(Color.primary.opacity(0.15), lineWidth: 0.5))
                            .frame(width: 16, height: 6)
                            .frame(width: tileSize)
                            .help(background.name)
                            .accessibilityLabel("Background \(background.name)")
                    }
                }

                ForEach(brandColors) { foreground in
                    HStack(spacing: spacing) {
                        Text(foreground.name)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                            .frame(width: labelWidth, alignment: .leading)

                        ForEach(brandColors) { background in
                            if isSameColor(foreground.hex, background.hex) {
                                Color.clear
                                    .frame(width: tileSize, height: tileSize)
                                    .accessibilityHidden(true)
                            } else {
                                ColorPairSwatchTile(
                                    foregroundHex: foreground.hex,
                                    backgroundHex: background.hex,
                                    title: "\(foreground.name) auf \(background.name)",
                                    isSelected: matchingVariantIndex(foreground, background) != nil,
                                    size: tileSize
                                ) {
                                    toggle(foreground, on: background)
                                }
                            }
                        }
                    }
                }
            }
            .padding(.top, 4)
        }
    }

    private var selectedCount: Int {
        var count = 0
        for foreground in brandColors {
            for background in brandColors where !isSameColor(foreground.hex, background.hex) {
                if matchingVariantIndex(foreground, background) != nil {
                    count += 1
                }
            }
        }
        return count
    }

    private func matchingVariantIndex(_ foreground: BrandColor, _ background: BrandColor) -> Int? {
        colorVariants.firstIndex { variant in
            !variant.backgroundIsTransparent
                && isSameColor(variant.foregroundColor, foreground.hex)
                && isSameColor(variant.backgroundColor, background.hex)
        }
    }

    private func toggle(_ foreground: BrandColor, on background: BrandColor) {
        if let index = matchingVariantIndex(foreground, background) {
            colorVariants.remove(at: index)
        } else {
            colorVariants.append(
                ColorVariant(
                    name: "\(foreground.name) auf \(background.name)",
                    foregroundColor: foreground.hex,
                    backgroundColor: background.hex,
                    backgroundIsTransparent: false,
                    foregroundColorName: foreground.name
                )
            )
        }
    }

    private func isSameColor(_ lhs: String, _ rhs: String) -> Bool {
        lhs.uppercased() == rhs.uppercased()
    }
}

private struct ColorPairSwatchTile: View {
    let foregroundHex: String
    let backgroundHex: String
    let title: String
    let isSelected: Bool
    let size: CGFloat
    let action: () -> Void

    @State private var isHovered = false

    private var cornerRadius: CGFloat { size * 0.24 }

    var body: some View {
        Button(action: action) {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(Color.preview(hex: backgroundHex))
                .overlay(
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.1), lineWidth: 1)
                )
                .overlay(
                    Circle()
                        .fill(Color.preview(hex: foregroundHex))
                        .frame(width: size * 0.3, height: size * 0.3)
                )
                .frame(width: size, height: size)
                .overlay(
                    RoundedRectangle(cornerRadius: cornerRadius + 3, style: .continuous)
                        .strokeBorder(AppGlassPalette.primary, lineWidth: 2)
                        .padding(-4)
                        .opacity(isSelected ? 1 : 0)
                )
                .scaleEffect(isHovered && !isSelected ? 1.04 : 1)
                .animation(.easeOut(duration: 0.15), value: isHovered)
                .animation(.easeOut(duration: 0.15), value: isSelected)
                .contentShape(Rectangle())
        }
        .buttonStyle(SwatchPressStyle())
        .onHover { isHovered = $0 }
        .help(title)
        .accessibilityLabel(title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct SwatchPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
    }
}
