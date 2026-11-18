import SwiftUI

struct WelcomeView: View {
    let onGetStarted: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.xl) {
                PassdownMark()
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    Text("Pass it down.")
                        .font(.passdownDisplay)
                        .accessibilityAddTraits(.isHeader)
                    Text("Give away, sell, or trade your move-out stuff with verified students on your campus.")
                        .font(.passdownBody)
                        .foregroundStyle(Color.muted)
                }
                VStack(alignment: .leading, spacing: Spacing.md) {
                    WelcomeFeatureRow(systemImage: "camera", title: "Post in under a minute", detail: "A photo, a few taps, and a deadline.")
                    WelcomeFeatureRow(systemImage: "arrow.triangle.2.circlepath", title: "Offer items, cash, or both", detail: "Compare every offer side by side.")
                    WelcomeFeatureRow(systemImage: "checkmark.shield", title: "Verified students only", detail: "Everyone signs in with a school email.")
                }
            }
            .padding(Spacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .safeAreaInset(edge: .bottom) {
            Button("Get started", action: onGetStarted)
                .buttonStyle(.primary)
                .padding(Spacing.md)
        }
        .background(Color.canvas)
        .toolbarVisibility(.hidden, for: .navigationBar)
    }
}

/// The Passdown "P" on a tilted rounded square.
private struct PassdownMark: View {
    @ScaledMetric(relativeTo: .largeTitle) private var side = Size.brandMark

    var body: some View {
        Text(verbatim: "P")
            .font(.passdownDisplay)
            .foregroundStyle(Color.onBrand)
            .frame(width: side, height: side)
            .background(Color.brand, in: RoundedRectangle(cornerRadius: Radius.lg))
            .rotationEffect(.degrees(Size.brandMarkTiltDegrees))
            .accessibilityHidden(true)
    }
}

private struct WelcomeFeatureRow: View {
    let systemImage: String
    let title: LocalizedStringResource
    let detail: LocalizedStringResource

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
            Image(systemName: systemImage)
                .font(.passdownHeadline)
                .foregroundStyle(Color.brand)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(title).font(.passdownHeadline)
                Text(detail).font(.passdownSubheadline).foregroundStyle(Color.muted)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview("Light") { NavigationStack { WelcomeView {} } }
#Preview("Dark") { NavigationStack { WelcomeView {} }.preferredColorScheme(.dark) }
#Preview("XXXL") { NavigationStack { WelcomeView {} }.dynamicTypeSize(.accessibility5) }
