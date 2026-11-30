import SwiftUI

private struct GlassBackground: ViewModifier {
    var cornerRadius: CGFloat
    var opacity: Double

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content.background {
            if #available(macOS 26.0, *) {
                shape.fill(.clear)
                    .glassEffect(.regular, in: shape)
                    .opacity(opacity)
            } else {
                shape.fill(.regularMaterial)
                    .opacity(opacity)
            }
        }
    }
}

extension View {
    /// Applies a panel background whose visibility follows the user's panel opacity setting.
    func glassPanel(cornerRadius: CGFloat = 16, opacity: Double) -> some View {
        modifier(GlassBackground(cornerRadius: cornerRadius, opacity: opacity))
    }

    @ViewBuilder
    func adaptiveGlassButtonStyle(prominent: Bool = false) -> some View {
        if #available(macOS 26.0, *) {
            if prominent {
                buttonStyle(.glassProminent)
            } else {
                buttonStyle(.glass)
            }
        } else if prominent {
            buttonStyle(.borderedProminent)
        } else {
            buttonStyle(.bordered)
        }
    }
}
