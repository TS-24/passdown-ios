import SwiftUI

/// One offer, seen by the seller from the Offer Board: what's offered, the note, who sent it, Accept or Decline.
struct OfferDetailView: View {
    let offerID: UUID
    @ObservedObject var viewModel: OfferBoardViewModel
    /// From the board, an accepted offer pops back under the Accepted screen. Opened alone, it stays put.
    var popsOnAccept = true
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Group {
            if let offer = viewModel.offers.first(where: { $0.id == offerID }) {
                ScrollView {
                    OfferDetailContent(offer: offer, actionError: viewModel.actionError)
                        .padding(Spacing.md)
                }
                .safeAreaInset(edge: .bottom) {
                    if offer.offer.status == .pending {
                        decisionBar(for: offer)
                    }
                }
            } else {
                StateView(kind: .empty, title: "This offer is gone", message: "It was withdrawn or settled.", systemImage: "tray")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.canvas)
        .navigationTitle(Text("Offer details"))
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { viewModel.dismissActionError() }
        // Once accepted, this offer is settled: pop back under the Accepted screen so closing it, or
        // opening the chat, starts from the board.
        .onChange(of: viewModel.acceptedOffer) { _, accepted in
            if accepted != nil && popsOnAccept { dismiss() }
        }
    }

    private func decisionBar(for offer: OfferSummary) -> some View {
        HStack(spacing: Spacing.xs) {
            Button {
                Task {
                    await viewModel.decline(offer)
                    dismiss()
                }
            } label: {
                Text("Decline")
            }
            .buttonStyle(.secondary)
            Button {
                Task { await viewModel.accept(offer) }
            } label: {
                Text("Accept offer")
            }
            .buttonStyle(.primary)
            .disabled(!viewModel.canAccept(offer))
        }
        .padding(Spacing.md)
        .background(.bar)
    }
}

private struct OfferDetailContent: View {
    let offer: OfferSummary
    let actionError: OfferError?

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            VerificationBadge(level: offer.bidder.verification)
            Text("\(offer.bidder.firstName) offers \(offer.contentText)")
                .passdownTitleStyle()
                .accessibilityAddTraits(.isHeader)
            if !offer.equationTerms.isEmpty {
                OfferEquationView(terms: offer.equationTerms)
            }
            ForEach(offer.items) { item in
                NavigationLink(value: item) {
                    Label { Text("Open \(item.listing.title) details") } icon: { Image(systemName: "chevron.right") }
                        .labelStyle(.titleAndIcon)
                        .font(.passdownSubheadlineEmphasized)
                        .foregroundStyle(Color.brand)
                        .frame(minHeight: Size.minTapTarget)
                }
            }
            if !offer.offer.note.isEmpty {
                NoteCard(label: "\(offer.bidder.firstName) wrote", note: offer.offer.note)
            }
            NavigationLink(value: offer.bidder) {
                UserSummaryRow(user: offer.bidder)
            }
            .buttonStyle(.plain)
            if let actionError {
                errorNotice(actionError)
            } else if offer.hasUnavailableItem {
                NoticeCard(kind: .danger, title: "Trade item unavailable", message: "An item in this offer was reserved or withdrawn, so it can't be accepted.")
            } else if !offer.items.isEmpty {
                NoticeCard(kind: .warning, title: "Offer item availability checked", message: "If another trade wins first, this offer becomes unavailable.")
            }
        }
    }

    private func errorNotice(_ error: OfferError) -> NoticeCard {
        switch error {
        case .alreadyAccepted: NoticeCard(kind: .danger, title: "Offer already accepted", message: "You've already accepted another offer on this listing.")
        case .itemUnavailable: NoticeCard(kind: .danger, title: "Trade item unavailable", message: "An item in this offer was reserved or withdrawn, so it can't be accepted.")
        case .alreadyPending, .notReserved, .invalid: NoticeCard(kind: .danger, message: "That didn't work. Please try again.")
        }
    }
}

/// The seller's "it's a match" screen after accepting.
struct AcceptedView: View {
    let offer: OfferSummary
    let onOpenChat: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ResultScreen(
            tone: .success,
            systemImage: "checkmark",
            title: Text(verbatim: offer.matchTitle),
            message: Text(verbatim: offer.reservedMessage),
            accessory: {
                VStack(spacing: Spacing.sm) {
                    TagBadge("Offer accepted", systemImage: "checkmark", tone: .brand)
                    OfferEquationView(terms: [.item(offer.listing)] + offer.equationTerms, joiner: .swap)
                }
            },
            actions: {
                Button {
                    dismiss()
                    onOpenChat()
                } label: {
                    Text("Open chat with \(offer.bidder.firstName)")
                }
                .buttonStyle(.primary)
                Button { dismiss() } label: { Text("Back to offers") }
                    .buttonStyle(.secondary)
            }
        )
    }
}

@MainActor
private func previewBoard() -> OfferBoardViewModel {
    OfferBoardViewModel(listing: FeedListing(listing: PreviewData.fridge, seller: UserSummary(PreviewData.jordan)), offerService: DummyBackend())
}

#Preview("Light") {
    let viewModel = previewBoard()
    NavigationStack {
        OfferDetailView(offerID: DummySeed.Offers.marcusLampOnFridge, viewModel: viewModel)
            .task { await viewModel.load() }
    }
}

#Preview("Dark") {
    let viewModel = previewBoard()
    NavigationStack {
        OfferDetailView(offerID: DummySeed.Offers.samOttomanOnFridge, viewModel: viewModel)
            .task { await viewModel.load() }
    }
    .preferredColorScheme(.dark)
}

#Preview("XXXL") {
    let viewModel = previewBoard()
    NavigationStack {
        OfferDetailView(offerID: DummySeed.Offers.marcusLampOnFridge, viewModel: viewModel)
            .task { await viewModel.load() }
    }
    .dynamicTypeSize(.accessibility5)
}
