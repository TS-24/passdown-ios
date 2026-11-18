import SwiftUI

/// Full-screen outcome: a big symbol in a soft orbit, a title, a message, and actions pinned to the bottom.
struct ResultScreen<Accessory: View, Actions: View>: View {
    enum Tone {
        case success, danger
    }

    let tone: Tone
    let systemImage: String
    let title: Text
    var message: Text?
    @ViewBuilder let accessory: () -> Accessory
    @ViewBuilder let actions: () -> Actions

    var body: some View {
        ScrollView {
            VStack(spacing: Spacing.xl) {
                orbit
                VStack(spacing: Spacing.sm) {
                    title
                        .passdownTitleStyle()
                        .accessibilityAddTraits(.isHeader)
                    if let message {
                        message
                            .font(.passdownBody)
                            .foregroundStyle(Color.muted)
                    }
                }
                .multilineTextAlignment(.center)
                accessory()
            }
            .padding(Spacing.md)
            .frame(maxWidth: .infinity)
        }
        .defaultScrollAnchor(.center)
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: Spacing.sm, content: actions)
                .padding(Spacing.md)
        }
        .background(Color.canvas)
    }

    private var orbit: some View {
        ZStack {
            Circle()
                .fill(tone.softTint)
                .frame(width: Size.resultIcon, height: Size.resultIcon)
            Image(systemName: systemImage)
                .font(.passdownDisplay)
                .foregroundStyle(tone.tint)
        }
        .accessibilityHidden(true)
    }
}

extension ResultScreen where Accessory == EmptyView {
    init(tone: Tone, systemImage: String, title: Text, message: Text? = nil, @ViewBuilder actions: @escaping () -> Actions) {
        self.init(tone: tone, systemImage: systemImage, title: title, message: message, accessory: { EmptyView() }, actions: actions)
    }
}

private extension ResultScreen.Tone {
    var tint: Color {
        switch self {
        case .success: .brand
        case .danger: .danger
        }
    }

    var softTint: Color {
        switch self {
        case .success: .brandSoft
        case .danger: .dangerSoft
        }
    }
}

private struct SuccessResultPreview: View {
    var body: some View {
        ResultScreen(
            tone: .success,
            systemImage: "checkmark",
            title: Text("Ready for a new home"),
            message: Text("Your mini fridge is live. We'll let you know when offers come in.")
        ) {
            Button("View listing") {}.buttonStyle(.primary)
            Button("Back to Discover") {}.buttonStyle(.secondary)
        }
    }
}

private struct DangerResultPreview: View {
    var body: some View {
        ResultScreen(
            tone: .danger,
            systemImage: "flag",
            title: Text("Report sent"),
            message: Text("Thanks for keeping Passdown safe. You won't see this account again.")
        ) {
            Button("Done") {}.buttonStyle(.primary)
        }
    }
}

#Preview("Success, Light") { SuccessResultPreview() }
#Preview("Success, Dark") { SuccessResultPreview().preferredColorScheme(.dark) }
#Preview("Success, XXXL") { SuccessResultPreview().dynamicTypeSize(.accessibility5) }
#Preview("Danger, Light") { DangerResultPreview() }
#Preview("Danger, Dark") { DangerResultPreview().preferredColorScheme(.dark) }
#Preview("Danger, XXXL") { DangerResultPreview().dynamicTypeSize(.accessibility5) }
