import SwiftUI

/// Flat, quiet surfaces: hairlines and light fills instead of glass, tints and shadows.
/// The names stay from the glass theme so every screen picks up the new look.
enum AppGlassPalette {
    static let sky = Color.primary
    static let mint = Color.primary
    static let peach = Color.primary
    static let ink = Color.primary
    static let primary = Color.accentColor
    static let secondary = Color.secondary
    static let amber = Color(nsColor: .systemOrange)
    static let surface = Color.primary.opacity(0.05)
    static let surfaceStrong = Color.primary.opacity(0.07)
    static let border = Color.primary.opacity(0.08)
    static let shadow = Color.clear
    static let fill = Color.primary.opacity(0.045)
    static let fillStrong = Color.primary.opacity(0.08)
    static let hairline = Color.primary.opacity(0.1)
}

struct AppGlassBackground: View {
    var body: some View {
        Color(nsColor: .windowBackgroundColor)
            .ignoresSafeArea()
    }
}

/// The one dark action per view.
struct PrimaryGlassButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .padding(.horizontal, 16)
            .padding(.vertical, 9)
            .foregroundStyle(Color(nsColor: .windowBackgroundColor))
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Color.primary.opacity(isEnabled ? (configuration.isPressed ? 0.78 : 0.9) : 0.25))
            )
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct SecondaryGlassButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.medium))
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .foregroundStyle(isEnabled ? Color.primary : Color.secondary)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Color.primary.opacity(configuration.isPressed ? 0.11 : 0.06))
            )
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// A light grouping fill. No border, no shadow, no tint.
private struct GlassCardModifier: ViewModifier {
    let cornerRadius: CGFloat

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(AppGlassPalette.fill)
            )
    }
}

extension View {
    func glassCard(tint: Color = .clear, cornerRadius: CGFloat = 10) -> some View {
        modifier(GlassCardModifier(cornerRadius: min(cornerRadius, 10)))
    }
}
