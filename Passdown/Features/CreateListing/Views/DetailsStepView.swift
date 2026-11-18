import SwiftUI

struct DetailsStepView: View {
    @ObservedObject var viewModel: CreateListingViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.lg) {
            CreateStepHeader(title: "What shape is it in?", subtitle: "Honest details mean fewer surprises at pickup.")
            VStack(spacing: Spacing.xs) {
                ForEach(ItemCondition.allCases, id: \.self) { condition in
                    SelectableRow(
                        title: Text(condition.displayName),
                        subtitle: Text(condition.detail),
                        isSelected: viewModel.draft.condition == condition
                    ) {
                        viewModel.draft.condition = condition
                    }
                }
            }
            SectionLabel("Description (optional)")
            DescriptionEditor(text: $viewModel.draft.description)
        }
    }
}

private struct DescriptionEditor: View {
    @Binding var text: String

    var body: some View {
        VStack(alignment: .trailing, spacing: Spacing.xxs) {
            TextField(text: $text, axis: .vertical) { Text("Size, quirks, what's included…") }
                .textFieldStyle(.passdown)
                .lineLimit(4...10)
                .accessibilityLabel(Text("Description"))
                .onChange(of: text) { _, newValue in
                    if newValue.count > ListingValidator.maxDescriptionLength {
                        text = String(newValue.prefix(ListingValidator.maxDescriptionLength))
                    }
                }
            Text("\(text.count) of \(ListingValidator.maxDescriptionLength)")
                .font(.passdownFootnote)
                .foregroundStyle(Color.muted)
        }
    }
}

private extension ItemCondition {
    var detail: LocalizedStringResource {
        switch self {
        case .likeNew: "Barely used, no marks."
        case .good: "Used, works well, light wear."
        case .fair: "Works, but shows its age."
        }
    }
}
