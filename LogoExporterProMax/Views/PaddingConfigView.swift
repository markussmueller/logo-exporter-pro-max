import SwiftUI

struct PaddingConfigView: View {
    @Binding var paddingRatio: Double
    let sourceSVGs: [SourceSVG]
    let colorVariants: [ColorVariant]

    private let presetRatios: [Double] = [0.0, 0.25, 0.5, 1.0]
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Clear Space Presets")
                .font(.title2.weight(.bold))
                .foregroundStyle(AppGlassPalette.ink)
            
            Text("Define how much clear space should surround your logos")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            
            if sourceSVGs.first != nil, let firstVariant = colorVariants.first {
                HStack(spacing: 16) {
                    ForEach(presetRatios, id: \.self) { ratio in
                        Button {
                            paddingRatio = ratio
                        } label: {
                            VStack(spacing: 12) {
                                Text("\(Int(ratio * 100))%")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(AppGlassPalette.ink)

                                ZStack {
                                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                                        .fill(firstVariant.backgroundIsTransparent ? Color.white.opacity(0.32) : Color.preview(hex: firstVariant.backgroundColor))
                                        .frame(width: 108, height: 108)

                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .fill(Color.preview(hex: firstVariant.foregroundColor))
                                        .frame(
                                            width: max(36, 88 - (ratio * 38)),
                                            height: max(36, 88 - (ratio * 38))
                                        )
                                }
                                .overlay(
                                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                                        .stroke(
                                            ratio == paddingRatio ? AppGlassPalette.primary : Color.white.opacity(0.28),
                                            lineWidth: ratio == paddingRatio ? 2.5 : 1
                                        )
                                )

                                Text(ratioLabel(for: ratio))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(14)
                            .glassCard(
                                tint: ratio == paddingRatio
                                    ? AppGlassPalette.sky.opacity(0.34)
                                    : AppGlassPalette.sky.opacity(0.16),
                                cornerRadius: 22
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical)
            }
            
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Clear Space Ratio:")
                        .font(.headline)
                        .foregroundStyle(AppGlassPalette.ink)
                    Spacer()
                    Text("\(Int(paddingRatio * 100))%")
                        .font(.headline)
                        .foregroundStyle(AppGlassPalette.primary)
                }
                
                Slider(value: $paddingRatio, in: 0...2, step: 0.05) {
                    Text("Padding")
                } minimumValueLabel: {
                    Text("0%")
                        .font(.caption)
                } maximumValueLabel: {
                    Text("200%")
                        .font(.caption)
                }
                
                Text("This ratio determines how much clear space surrounds your logo relative to the logo size.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding()
            .glassCard(tint: AppGlassPalette.sky.opacity(0.22), cornerRadius: 24)
        }
    }

    private func ratioLabel(for ratio: Double) -> String {
        switch ratio {
        case 0:
            return "Edge to edge"
        case 0.25:
            return "Tight"
        case 0.5:
            return "Balanced"
        case 1:
            return "Generous"
        default:
            return "Custom"
        }
    }
}
