import SwiftUI

/// Full-screen offer flow: pick your items, add cash, add a note, then review.
struct OfferBuilderView: View {
    @StateObject private var viewModel: OfferBuilderViewModel
    private let onSent: (OfferSummary) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var isReviewing = false

    init(viewModel: @autoclosure @escaping () -> OfferBuilderViewModel, onSent: @escaping (OfferSummary) -> Void) {
        _viewModel = StateObject(wrappedValue: viewModel())
        self.onSent = onSent
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                OfferBuilderForm(viewModel: viewModel)
                    .padding(Spacing.md)
            }
            .background(Color.canvas)
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(Text("Make an offer"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close", systemImage: "xmark") { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button { isReviewing = true } label: { Text("Review offer") }
                    .buttonStyle(.primary)
                    .disabled(!viewModel.canReview)
                    .padding(Spacing.md)
                    .background(.bar)
            }
            .navigationDestination(isPresented: $isReviewing) {
                OfferReviewView(viewModel: viewModel)
            }
            .task { await viewModel.load() }
            .onChange(of: viewModel.sentOffer) { _, sent in
                guard let sent else { return }
                onSent(sent)
                dismiss()
            }
        }
    }
}

private struct OfferBuilderForm: View {
    @ObservedObject var viewModel: OfferBuilderViewModel

    var body: some View {
        let rules = viewModel.contentRules
        VStack(alignment: .leading, spacing: Spacing.lg) {
            if rules.allowsItems {
                OfferStepLine(number: 1, title: "Select your listed items")
                OwnedItemPicker(viewModel: viewModel)
            }
            if rules.allowsCash {
                OfferStepLine(number: rules.allowsItems ? 2 : 1, title: rules.allowsCashOnly ? "Add cash" : "Add cash (optional)")
                CashField(text: $viewModel.cashText)
                NoticeCard.payment
            }
            OfferStepLine(number: stepCount(rules), title: "Add a note")
            NoteField(text: $viewModel.note)
            if let hint = viewModel.validationErrors.first.map(OfferValidationMessage.text) {
                Text(hint)
                    .font(.passdownFootnote)
                    .foregroundStyle(Color.muted)
            }
        }
    }

    private func stepCount(_ rules: OfferContentRules) -> Int {
        1 + (rules.allowsItems ? 1 : 0) + (rules.allowsCash ? 1 : 0)
    }
}

/// A numbered step heading, as in Figma's `step-line`.
struct OfferStepLine: View {
    let number: Int
    let title: LocalizedStringResource

    @ScaledMetric(relativeTo: .headline) private var badgeSize: CGFloat = 28

    var body: some View {
        HStack(spacing: Spacing.xs) {
            Text(number, format: .number)
                .font(.passdownBadge)
                .foregroundStyle(Color.onBrand)
                .frame(width: badgeSize, height: badgeSize)
                .background(Color.brand, in: Circle())
                .accessibilityHidden(true)
            Text(title)
                .font(.passdownHeadline)
                .accessibilityAddTraits(.isHeader)
        }
    }
}

private struct OwnedItemPicker: View {
    @ObservedObject var viewModel: OfferBuilderViewModel

    var body: some View {
        switch viewModel.itemsState {
        case .loading:
            ProgressView().frame(maxWidth: .infinity)
        case .failed:
            NoticeCard(kind: .warning, title: "Couldn't load your listings", message: "You can still offer cash if this listing allows it.")
        case .noneCashOnly:
            NoticeCard(kind: .info, title: "No eligible items", message: "You don't have an active listing to offer. Bidding is open, so you can offer cash instead.")
        case .noneBlocked:
            NoticeCard(kind: .warning, title: "No eligible items", message: "This listing only takes trades. List something first, then offer it here.")
        case .available:
            VStack(spacing: Spacing.xs) {
                ForEach(viewModel.eligibleItems) { item in
                    OwnedItemRow(
                        item: item,
                        photoURL: item.coverPhotoPath.flatMap { viewModel.itemPhotoURLs[$0] },
                        isSelected: viewModel.selectedItemIDs.contains(item.id)
                    ) {
                        viewModel.toggle(item)
                    }
                }
            }
        }
    }
}

private struct OwnedItemRow: View {
    let item: Listing
    let photoURL: URL?
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: Spacing.sm) {
                ListingThumbnail(url: photoURL, category: item.category, tint: item.sortedOptions.first ?? .free)
                    .frame(width: Size.thumbnail, height: Size.thumbnail)
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text(verbatim: item.title).font(.passdownHeadline).foregroundStyle(Color.ink)
                    Text("\(Text(item.condition.displayName)) · Active listing")
                        .font(.passdownFootnote)
                        .foregroundStyle(Color.muted)
                }
                Spacer(minLength: Spacing.xs)
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.passdownTitle2)
                    .foregroundStyle(isSelected ? Color.brand : Color.muted)
                    .accessibilityHidden(true)
            }
            .padding(Spacing.xs)
            .background(isSelected ? Color.brandSoft : Color.surface, in: RoundedRectangle(cornerRadius: Radius.md))
            .overlay {
                RoundedRectangle(cornerRadius: Radius.md).strokeBorder(isSelected ? Color.brand : Color.line, lineWidth: Size.hairline)
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct CashField: View {
    @Binding var text: String

    var body: some View {
        HStack(spacing: Spacing.xs) {
            Text(verbatim: "$")
                .font(.passdownTitle2)
                .foregroundStyle(Color.muted)
                .accessibilityHidden(true)
            TextField(text: $text, prompt: Text(verbatim: "0")) {
                Text("Cash amount in dollars")
            }
            .font(.passdownCashLarge)
            .keyboardType(.numberPad)
            .accessibilityLabel(Text("Cash amount in dollars"))
        }
        .padding(.horizontal, Spacing.md)
        .frame(minHeight: Size.buttonHeight)
        .background(Color.surface, in: RoundedRectangle(cornerRadius: Radius.md))
        .overlay { RoundedRectangle(cornerRadius: Radius.md).strokeBorder(Color.line, lineWidth: Size.hairline) }
    }
}

private struct NoteField: View {
    @Binding var text: String

    var body: some View {
        VStack(alignment: .trailing, spacing: Spacing.xxs) {
            TextField(text: $text, prompt: Text("Lamp works great, can meet tonight."), axis: .vertical) {
                Text("Note to the seller")
            }
            .lineLimit(3...6)
            .textFieldStyle(.passdown)
            .accessibilityLabel(Text("Note to the seller"))
            Text("\(text.count)/\(OfferRules.maxNoteLength)")
                .font(.passdownFootnote)
                .foregroundStyle(text.count > OfferRules.maxNoteLength ? Color.danger : Color.muted)
        }
    }
}

/// Plain-language reasons an offer can't be sent yet.
enum OfferValidationMessage {
    static func text(_ error: OfferValidationError) -> LocalizedStringResource {
        switch error {
        case .emptyOffer: "Add an item or cash to make an offer."
        case .tradeOnlyRequiresItem: "This listing only takes trades. Pick at least one item."
        case .cashOnlyRequiresBid: "Cash on its own needs bidding. Add an item too."
        case .itemsRequireTradeOrBid: "This listing doesn't take items."
        case .biddingClosed: "Bidding has closed on this listing."
        case .itemNotYours, .itemUnavailable: "One of your items isn't available anymore."
        case .cashOutOfRange: "Cash can be up to $10,000."
        case .noteTooLong: "Keep the note to 280 characters."
        case .ownListing: "You can't make an offer on your own listing."
        case .listingUnavailable: "This listing isn't available anymore."
        case .communityCashOnly: "Community members can offer cash, not items."
        case .claimRequiresFree, .buyRequiresSell, .buyMustMatchAskingPrice: "This offer doesn't fit what the seller accepts."
        }
    }
}

#Preview("Light") {
    let backend = DummyBackend()
    OfferBuilderView(
        viewModel: OfferBuilderViewModel(
            listing: FeedListing(listing: PreviewData.fridge, seller: UserSummary(PreviewData.jordan)),
            bidderID: PreviewData.jordan.id,
            offerService: backend,
            listingService: backend
        ),
        onSent: { _ in }
    )
}

#Preview("XXXL, Dark") {
    let backend = DummyBackend()
    OfferBuilderView(
        viewModel: OfferBuilderViewModel(
            listing: FeedListing(listing: PreviewData.monitor, seller: UserSummary(PreviewData.jordan)),
            bidderID: PreviewData.ava.id,
            offerService: backend,
            listingService: backend
        ),
        onSent: { _ in }
    )
    .preferredColorScheme(.dark)
    .dynamicTypeSize(.accessibility5)
}
