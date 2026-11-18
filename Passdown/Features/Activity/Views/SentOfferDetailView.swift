import SwiftUI

/// An offer I sent: what I offered, its status, and Withdraw while it's pending.
struct SentOfferDetailView: View {
    let offerID: UUID
    @ObservedObject var viewModel: ActivityViewModel
    @State private var isConfirmingWithdraw = false

    var body: some View {
        Group {
            if let offer = viewModel.sent.first(where: { $0.id == offerID }) {
                ScrollView {
                    SentOfferContent(offer: offer)
                        .padding(Spacing.md)
                }
                .safeAreaInset(edge: .bottom) {
                    switch offer.offer.status {
                    case .pending:
                        Button { isConfirmingWithdraw = true } label: { Text("Withdraw offer") }
                            .buttonStyle(.secondary)
                            .padding(Spacing.md)
                            .background(.bar)
                    case .accepted:
                        NavigationLink(value: ChatRoute.offer(offer.id)) {
                            Text("Open chat with \(offer.listing.seller.firstName)")
                        }
                        .buttonStyle(.primary)
                        .padding(Spacing.md)
                        .background(.bar)
                    case .closed, .declined, .withdrawn, .unavailable:
                        EmptyView()
                    }
                }
                .confirmationDialog(Text("Withdraw this offer?"), isPresented: $isConfirmingWithdraw, titleVisibility: .visible) {
                    Button("Withdraw offer", role: .destructive) {
                        Task { await viewModel.withdraw(offer) }
                    }
                } message: {
                    Text("\(offer.listing.seller.firstName) won't see it on their Offer Board anymore.")
                }
            } else {
                StateView(kind: .empty, title: "This offer is gone", message: "Pull to refresh your activity.", systemImage: "tray")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.canvas)
        .navigationTitle(Text("Your offer"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct SentOfferContent: View {
    let offer: OfferSummary

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            OfferStatusBadge(status: offer.offer.status)
            Text("Your \(Text(kindTitle)) for")
                .font(.passdownSubheadline)
                .foregroundStyle(Color.muted)
            NavigationLink(value: offer.listing) {
                ListingSummaryRow(item: offer.listing, subtitle: Text(verbatim: offer.listing.seller.displayName))
            }
            .buttonStyle(.plain)
            if !offer.equationTerms.isEmpty {
                OfferEquationView(terms: offer.equationTerms)
            }
            if !offer.offer.note.isEmpty {
                NoteCard(label: "You wrote", note: offer.offer.note)
            }
            statusNotice
        }
    }

    private var kindTitle: LocalizedStringResource {
        switch offer.offer.kind {
        case .claim: "claim"
        case .buy: "buy request"
        case .offer: "offer"
        }
    }

    private var statusNotice: NoticeCard {
        let seller = offer.listing.seller.firstName
        return switch offer.offer.status {
        case .pending: NoticeCard(kind: .info, message: "\(seller) will compare it with the others. You'll see the result here.")
        case .accepted: NoticeCard(kind: .payment, title: "Accepted", message: "\(seller) accepted. Plan a public meetup and pay in person only after you meet.")
        case .closed: NoticeCard(kind: .warning, message: "\(seller) chose another offer.")
        case .declined: NoticeCard(kind: .warning, message: "\(seller) declined this offer.")
        case .withdrawn: NoticeCard(kind: .info, message: "You withdrew this offer.")
        case .unavailable: NoticeCard(kind: .warning, message: "An item you offered went to another trade, so this offer can't be accepted.")
        }
    }
}

@MainActor
private func previewSent(_ offerID: UUID) -> some View {
    let backend = DummyBackend()
    let viewModel = ActivityViewModel(offerService: backend, chatService: backend)
    return NavigationStack {
        SentOfferDetailView(offerID: offerID, viewModel: viewModel)
            .task { await viewModel.load() }
    }
}

#Preview("Pending, Light") { previewSent(DummySeed.Offers.jordanMonitorOnBookshelf) }
#Preview("Accepted, Dark") { previewSent(DummySeed.Offers.jordanClaimOnFan).preferredColorScheme(.dark) }
#Preview("Closed, XXXL") { previewSent(DummySeed.Offers.jordanCashOnCushion).dynamicTypeSize(.accessibility5) }
