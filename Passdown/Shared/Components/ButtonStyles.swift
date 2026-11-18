import SwiftUI

/// Full-width brand capsule for the one main action on a screen.
struct PrimaryButtonStyle: ButtonStyle {
    var isLoading = false

    func makeBody(configuration: Configuration) -> some View {
        CapsuleButtonBody(
            configuration: configuration,
            isLoading: isLoading,
            foreground: .onBrand,
            background: .brand
        )
    }
}

/// Full-width soft capsule for the supporting action next to a primary one.
struct SecondaryButtonStyle: ButtonStyle {
    var isLoading = false

    func makeBody(configuration: Configuration) -> some View {
        CapsuleButtonBody(
            configuration: configuration,
            isLoading: isLoading,
            foreground: .brand,
            background: .brandSoft
        )
    }
}

extension ButtonStyle where Self == PrimaryButtonStyle {
    static var primary: PrimaryButtonStyle { PrimaryButtonStyle() }

    static func primary(isLoading: Bool) -> PrimaryButtonStyle { PrimaryButtonStyle(isLoading: isLoading) }
}

extension ButtonStyle where Self == SecondaryButtonStyle {
    static var secondary: SecondaryButtonStyle { SecondaryButtonStyle() }

    static func secondary(isLoading: Bool) -> SecondaryButtonStyle { SecondaryButtonStyle(isLoading: isLoading) }
}

private struct CapsuleButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let isLoading: Bool
    let foreground: Color
    let background: Color

    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        configuration.label
            .font(.passdownHeadline)
            .multilineTextAlignment(.center)
            .opacity(isLoading ? 0 : 1)
            .overlay {
                if isLoading {
                    ProgressView().tint(foreground)
                }
            }
            .padding(.horizontal, Spacing.lg)
            .padding(.vertical, Spacing.sm)
            .frame(maxWidth: .infinity, minHeight: Size.buttonHeight)
            .foregroundStyle(isEnabled ? foreground : Color.muted)
            .background(isEnabled ? background : Color.neutralSoft, in: Capsule())
            .opacity(configuration.isPressed ? Opacity.pressed : 1)
            .contentShape(Capsule())
            .allowsHitTesting(!isLoading)
            .accessibilityValue(isLoading ? Text("Loading") : Text(verbatim: ""))
    }
}

private struct ButtonStyleGallery: View {
    var body: some View {
        VStack(spacing: Spacing.sm) {
            Button("Continue") {}.buttonStyle(.primary)
            Button("Continue") {}.buttonStyle(.primary(isLoading: true))
            Button("Continue") {}.buttonStyle(.primary).disabled(true)
            Button("Save draft") {}.buttonStyle(.secondary)
            Button("Save draft") {}.buttonStyle(.secondary(isLoading: true))
            Button("Save draft") {}.buttonStyle(.secondary).disabled(true)
        }
        .padding(Spacing.md)
    }
}

#Preview("Light") { ButtonStyleGallery() }
#Preview("Dark") { ButtonStyleGallery().preferredColorScheme(.dark) }
#Preview("XXXL") { ButtonStyleGallery().dynamicTypeSize(.accessibility5) }
