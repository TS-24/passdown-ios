import SwiftUI

/// "Step n of total" with one segment per step.
struct StepProgressBar: View {
    let step: Int
    let totalSteps: Int

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text("Step \(step) of \(totalSteps)")
                .font(.passdownFootnote)
                .foregroundStyle(Color.muted)
            HStack(spacing: Spacing.xxs) {
                ForEach(1...totalSteps, id: \.self) { index in
                    Capsule()
                        .fill(index <= step ? Color.brand : Color.neutralSoft)
                        .frame(height: Size.progressBarHeight)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Step \(step) of \(totalSteps)"))
    }
}

private struct StepProgressBarGallery: View {
    var body: some View {
        VStack(spacing: Spacing.lg) {
            StepProgressBar(step: 1, totalSteps: 5)
            StepProgressBar(step: 3, totalSteps: 5)
            StepProgressBar(step: 5, totalSteps: 5)
        }
        .padding(Spacing.md)
    }
}

#Preview("Light") { StepProgressBarGallery() }
#Preview("Dark") { StepProgressBarGallery().preferredColorScheme(.dark) }
#Preview("XXXL") { StepProgressBarGallery().dynamicTypeSize(.accessibility5) }
