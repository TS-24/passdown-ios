import SwiftUI

struct OptionsStepView: View {
    @ObservedObject var viewModel: CreateListingViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.lg) {
            CreateStepHeader(title: "How can people get it?", subtitle: "Give it away free, or mix Sell, Trade, and Bid.")
            OptionGrid(selection: viewModel.draft.options, canSelect: viewModel.canSelect, toggle: viewModel.toggle)
            if viewModel.showsPriceField {
                SectionLabel("Asking price")
                PriceField(text: $viewModel.priceText)
                ForEach(viewModel.errors(for: .options), id: \.self) { error in
                    FieldErrorText(error: error)
                }
                NoticeCard.payment
            }
            if viewModel.draft.options.contains(.trade) || viewModel.draft.options.contains(.bid) {
                SectionLabel("What would you take in trade? (optional)")
                TextField(
                    "Desk items, lighting, a mini fridge…",
                    text: Binding(get: { viewModel.draft.tradeInterests ?? "" }, set: { viewModel.draft.tradeInterests = $0 })
                )
                .textFieldStyle(.passdown)
                .accessibilityLabel(Text("What would you take in trade?"))
            }
            // An edit leaves who can see it to the listing's Visibility screen, which also closes
            // community offers when sharing stops.
            if !viewModel.isEditing {
                SectionLabel("Who can see it?")
                SelectableRow(
                    title: Text("Campus Only"),
                    subtitle: Text("Verified students on your campus"),
                    isSelected: (viewModel.draft.visibility ?? .campusOnly) == .campusOnly
                ) { viewModel.draft.visibility = .campusOnly }
                SelectableRow(
                    title: Text("Campus + Community"),
                    subtitle: Text("Students and verified local members, who can claim or offer cash"),
                    isSelected: viewModel.draft.visibility == .campusPlusCommunity
                ) { viewModel.draft.visibility = .campusPlusCommunity }
            }
        }
    }
}

private struct OptionGrid: View {
    let selection: Set<ExchangeOption>
    let canSelect: (ExchangeOption) -> Bool
    let toggle: (ExchangeOption) -> Void

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: Size.optionTileMinWidth), spacing: Spacing.xs)], spacing: Spacing.xs) {
            ForEach(ExchangeOption.allCases, id: \.self) { option in
                OptionTile(option: option, isSelected: selection.contains(option)) {
                    toggle(option)
                }
                .disabled(!canSelect(option))
            }
        }
    }
}

private struct OptionTile: View {
    let option: ExchangeOption
    let isSelected: Bool
    let action: () -> Void

    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: Spacing.xs) {
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text(option.displayName)
                        .font(.passdownHeadline)
                        .foregroundStyle(isSelected ? option.tint : Color.ink)
                    Text(option.detail)
                        .font(.passdownFootnote)
                        .foregroundStyle(isSelected ? option.tint : Color.muted)
                }
                Spacer(minLength: 0)
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .imageScale(.large)
                    .foregroundStyle(isSelected ? option.tint : Color.muted)
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, minHeight: Size.minTapTarget, alignment: .topLeading)
            .padding(Spacing.sm)
            .background(isSelected ? option.softTint : Color.surface, in: RoundedRectangle(cornerRadius: Radius.md))
            .overlay {
                RoundedRectangle(cornerRadius: Radius.md).strokeBorder(isSelected ? option.tint : Color.line, lineWidth: Size.hairline)
            }
            .contentShape(RoundedRectangle(cornerRadius: Radius.md))
        }
        .buttonStyle(.plain)
        .opacity(isEnabled ? 1 : Opacity.muted)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct PriceField: View {
    @Binding var text: String

    var body: some View {
        HStack(spacing: Spacing.xs) {
            Text(verbatim: "$")
                .font(.passdownHeadline)
                .foregroundStyle(Color.muted)
                .accessibilityHidden(true)
            TextField(text: $text) { Text("30") }
                .keyboardType(.numberPad)
                .accessibilityLabel(Text("Price"))
        }
        .padding(.horizontal, Spacing.md)
        .frame(minHeight: Size.buttonHeight)
        .font(.passdownBody)
        .background(Color.surface, in: RoundedRectangle(cornerRadius: Radius.sm))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.sm).strokeBorder(Color.line, lineWidth: Size.hairline)
        }
    }
}

private extension ExchangeOption {
    var detail: LocalizedStringResource {
        switch self {
        case .free: "Give it away"
        case .sell: "Set an asking price"
        case .trade: "Swap for other items"
        case .bid: "Take offers until a deadline"
        }
    }
}

@MainActor
private func previewViewModel(options: Set<ExchangeOption>) -> CreateListingViewModel {
    let viewModel = CreateListingViewModel(
        ownerID: PreviewData.jordanID,
        listingService: MockListingService(),
        campusService: MockCampusService(),
        imageProcessor: PassthroughImageProcessor(),
        draftStore: InMemoryListingDraftStore()
    )
    options.forEach(viewModel.toggle)
    return viewModel
}

#Preview("Empty, Light") { ScrollView { OptionsStepView(viewModel: previewViewModel(options: [])).padding(Spacing.md) } }
#Preview("Missing price, Dark") {
    ScrollView { OptionsStepView(viewModel: previewViewModel(options: [.sell, .trade, .bid])).padding(Spacing.md) }
        .preferredColorScheme(.dark)
}
#Preview("Free only, XXXL") {
    ScrollView { OptionsStepView(viewModel: previewViewModel(options: [.free])).padding(Spacing.md) }
        .dynamicTypeSize(.accessibility5)
}
