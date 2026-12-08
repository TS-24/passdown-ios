import SwiftUI

/// The offer's last step: what you're offering for what, your note, then Submit.
struct OfferReviewView: View {
    @ObservedObject var viewModel: OfferBuilderViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.md) {
                Text("Your offer for")
                    .font(.passdownSubheadline)
                    .foregroundStyle(Color.muted)
                ListingSummaryRow(item: viewModel.listing, subtitle: Text(verbatim: viewModel.listing.seller.displayName))
                Text("Offer equation")
                    .font(.passdownTitle2)
                    .accessibilityAddTraits(.isHeader)
                OfferEquationView(terms: terms)
                if !viewModel.note.isEmpty {
                    NoteCard(label: "Your note", note: viewModel.note)
                }
                NoticeCard(kind: .info, message: "\(viewModel.listing.seller.firstName) chooses the offer that works best, not necessarily the highest cash amount.")
                if let error = viewModel.submitError {
                    NoticeCard(kind: .danger, title: "Couldn't send your offer", message: "\(error.localizedDescription)")
                }
            }
            .padding(Spacing.md)
        }
        .background(Color.canvas)
        .navigationTitle(Text("Review offer"))
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            Button {
                Task { await viewModel.submit() }
            } label: {
                Text("Submit offer")
            }
            .buttonStyle(.primary(isLoading: viewModel.isSubmitting))
            .padding(Spacing.md)
            .background(.bar)
        }
    }

    private var terms: [OfferEquationView.Term] {
        let items = viewModel.selectedItems.map { item in
            OfferEquationView.Term.item(FeedListing(
                listing: item,
                seller: viewModel.listing.seller,
                coverPhotoURL: item.coverPhotoPath.flatMap { viewModel.itemPhotoURLs[$0] }
            ))
        }
        return items + (viewModel.cashDollars > 0 ? [.cash(viewModel.cashDollars)] : [])
    }
}

/// A quoted note: "Marcus wrote" / "Your note".
struct NoteCard: View {
    let label: LocalizedStringResource
    let note: String

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            Text(label)
                .font(.passdownBadge)
                .foregroundStyle(Color.muted)
            Text(verbatim: "“\(note)”")
                .font(.passdownBody)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Spacing.md)
        .overlay { RoundedRectangle(cornerRadius: Radius.md).strokeBorder(Color.line, lineWidth: Size.hairline) }
        .accessibilityElement(children: .combine)
    }
}

#Preview("Light") {
    let backend = DummyBackend()
    NavigationStack {
        OfferReviewView(viewModel: OfferBuilderViewModel(
            listing: FeedListing(listing: PreviewData.fridge, seller: UserSummary(PreviewData.jordan)),
            bidderID: PreviewData.ava.id,
            offerService: backend,
            listingService: backend
        ))
    }
}

#Preview("XXXL, Dark") {
    NoteCard(label: "Marcus wrote", note: "Lamp works great, can meet tonight.")
        .padding(Spacing.md)
        .preferredColorScheme(.dark)
        .dynamicTypeSize(.accessibility5)
}
