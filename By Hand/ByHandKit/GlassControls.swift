import SwiftUI

// The painted surface is 40 pt. Its outer touch target is at least 44 pt.
enum Chrome {
    static let height: CGFloat = 40
    static let spring = Animation.spring(response: 0.34, dampingFraction: 0.79)
    static let accent = Color(red: 200.0 / 255, green: 71.0 / 255, blue: 67.0 / 255) // #C84743
}

extension View {
    @ViewBuilder func liquid(prominent: Bool = false, interactive: Bool = true) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            if prominent {
                self.glassEffect(.regular.tint(Chrome.accent).interactive(interactive), in: Capsule())
            } else {
                self.glassEffect(.regular.interactive(interactive), in: Capsule())
            }
        } else {
            fallbackChrome(prominent)
        }
        #else
        fallbackChrome(prominent)
        #endif
    }

    private func fallbackChrome(_ prominent: Bool) -> some View {
        background {
            if prominent { Capsule().fill(Chrome.accent) }
            else { Capsule().fill(.regularMaterial).background(.white.opacity(0.36), in: Capsule()) }
        }
            .overlay(Capsule().stroke(.white.opacity(0.55), lineWidth: 0.65).allowsHitTesting(false))
            .shadow(color: .black.opacity(0.12), radius: 4, y: 2)
    }

    func deskBar(prominent: Bool = false) -> some View {
        frame(height: Chrome.height)
            .foregroundStyle(prominent ? Color.white : Color.primary)
            .liquid(prominent: prominent)
            .frame(minHeight: 44)
            .contentShape(Capsule())
    }

    @ViewBuilder func morphingGlass(_ key: String, in space: Namespace.ID) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            self.glassEffectID(key, in: space).glassEffectTransition(.matchedGeometry)
        } else { self }
        #else
        self
        #endif
    }

    func deskPress() -> some View { buttonStyle(DewPress()) }
}

// Pressing never adds a glow, outline, context menu or persistent state.
struct DewPress: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reducedMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Rectangle())
            .scaleEffect(configuration.isPressed && !reducedMotion ? 0.96 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.72), value: configuration.isPressed)
    }
}

struct GlassFamily<Content: View>: View {
    let spacing: CGFloat
    let content: () -> Content
    init(spacing: CGFloat = 8, @ViewBuilder content: @escaping () -> Content) {
        self.spacing = spacing
        self.content = content
    }
    var body: some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) { content() }
        } else { content() }
        #else
        content()
        #endif
    }
}

struct DeskIcon: View {
    let symbol: String
    // Keep the painted icon square so its glass background is always circular.
    init(_ symbol: String, _ size: CGFloat = 44) { self.symbol = symbol }
    var body: some View {
        Image(systemName: symbol).font(.system(size: 17, weight: .medium))
            .frame(width: Chrome.height, height: Chrome.height)
            .contentShape(Rectangle())
    }
}

// Use Apple's actual system picker. A nil swatch means "use the original artwork".
struct ColorWell: View {
    let label: String
    @Binding var tone: Pigment?
    let initial: Pigment

    init(_ label: String, tone: Binding<Pigment?>, initial: Pigment = .ocean) {
        self.label = label
        self._tone = tone
        self.initial = initial
    }
    var body: some View {
        ColorPicker(label, selection: Binding(
            get: { (tone ?? initial).color },
            set: { tone = Pigment($0) }
        ), supportsOpacity: false)
        .labelsHidden()
        .accessibilityLabel(label)
        .frame(width: 40, height: 40)
    }
}

struct Swatches: View {
    let label: String
    @Binding var color: Pigment?
    var allowReset = true

    var body: some View {
        HStack(spacing: 4) {
            if allowReset {
                Button { color = nil } label: {
                    Image(systemName: "arrow.counterclockwise").frame(width: 28, height: 33)
                }.accessibilityLabel("Original color")
            }
            ForEach(Pigment.choices, id: \.self) { swatch in
                Button { color = swatch } label: {
                    Circle().fill(swatch.color)
                        .overlay(Circle().stroke(.black.opacity(0.12)))
                        .frame(width: 24, height: 24)
                        .overlay {
                            if color == swatch {
                                Image(systemName: "checkmark").font(.caption.bold())
                                    .foregroundStyle(Color(uiColor: swatch.contrast))
                            }
                        }
                        .frame(minWidth: 24, maxWidth: 39, minHeight: 40)
                }
                .accessibilityLabel(swatch.color.description)
            }
            ColorWell(label, tone: $color)
        }
        .deskPress()
    }
}
