import SwiftUI

/// A sent offer opened from Activity (bidder side).
struct SentOfferRoute: Hashable {
    let offerID: UUID
}

/// Offers I sent, offers on my listings, and chats. Pushed from Profile, whose stack registers the listing destinations.
struct ActivityView: View {
    @StateObject private var viewModel: ActivityViewModel
    @State private var linkedOffer: SentOfferRoute?
    /// `.task` runs again after popping back, so the link opens only once.
    @State private var didOpenLink = false
    private let linkedOfferID: UUID?

    /// `linkedOfferID` opens that sent offer right away, for a notification or link.
    init(viewModel: @autoclosure @escaping () -> ActivityViewModel, linkedOfferID: UUID? = nil) {
        _viewModel = StateObject(wrappedValue: viewModel())
        self.linkedOfferID = linkedOfferID
    }

    var body: some View {
        VStack(spacing: Spacing.sm) {
            Picker(selection: $viewModel.segment) {
                Text("Sent").tag(ActivityViewModel.Segment.sent)
                Text("Received").tag(ActivityViewModel.Segment.received)
                Text("Chats").tag(ActivityViewModel.Segment.chats)
            } label: {
                Text("Show")
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, Spacing.md)
            ActivityContent(viewModel: viewModel)
                .frame(maxHeight: .infinity)
        }
        .background(Color.canvas)
        .navigationTitle(Text("Activity"))
        .navigationDestination(for: SentOfferRoute.self) { route in
            SentOfferDetailView(offerID: route.offerID, viewModel: viewModel)
        }
        .navigationDestination(item: $linkedOffer) { route in
            SentOfferDetailView(offerID: route.offerID, viewModel: viewModel)
        }
        .task {
            await viewModel.load()
            guard let linkedOfferID, !didOpenLink else { return }
            didOpenLink = true
            viewModel.segment = .sent
            linkedOffer = SentOfferRoute(offerID: linkedOfferID)
        }
    }
}

private struct ActivityContent: View {
    @ObservedObject var viewModel: ActivityViewModel

    var body: some View {
        switch (viewModel.loadState, viewModel.segment) {
        case (.loading, _) where viewModel.sent.isEmpty && viewModel.received.isEmpty:
            ProgressView()
        case (.failed, _) where viewModel.sent.isEmpty && viewModel.received.isEmpty:
            StateView(kind: .error, title: "Couldn't load your activity", message: "Check your connection and try again.", actionTitle: "Retry") {
                Task { await viewModel.load() }
            }
        case (_, .sent):
            SentOffersList(viewModel: viewModel)
        case (_, .received):
            ReceivedList(viewModel: viewModel)
        case (_, .chats):
            ChatList(viewModel: viewModel)
        }
    }
}

private struct SentOffersList: View {
    @ObservedObject var viewModel: ActivityViewModel

    var body: some View {
        VStack(spacing: Spacing.xs) {
            FilterChipBar(chips: ActivityViewModel.SentFilter.allCases.map { FilterChip(value: $0, title: $0.title) }, selection: $viewModel.sentFilter)
            if viewModel.filteredSent.isEmpty {
                StateView(kind: .empty, title: "No offers here", message: "Offers you make keep their final status here.", systemImage: "paperplane")
                    .frame(maxHeight: .infinity)
            } else {
                List(viewModel.filteredSent) { offer in
                    NavigationLink(value: SentOfferRoute(offerID: offer.id)) {
                        StatusListRow(
                            title: Text(verbatim: offer.listing.listing.title),
                            detail: Text(verbatim: offer.bidderStatusText),
                            thumbnail: ListingThumbnail(url: offer.listing.coverPhotoURL, category: offer.listing.listing.category, tint: offer.listing.listing.sortedOptions.first ?? .free),
                            isMuted: ActivityViewModel.SentFilter.closed.includes(offer.offer.status)
                        ) {
                            OfferStatusBadge(status: offer.offer.status)
                        }
                    }
                }
                .refreshable { await viewModel.load() }
            }
        }
    }
}

private struct ReceivedList: View {
    @ObservedObject var viewModel: ActivityViewModel

    var body: some View {
        if viewModel.received.isEmpty {
            StateView(kind: .empty, title: "No offers on your listings yet", message: "Offers, claims, and buy requests show up here.", systemImage: "tray")
        } else {
            List(viewModel.received) { received in
                NavigationLink(value: OfferBoardRoute(listing: received.listing)) {
                    StatusListRow(
                        title: Text(verbatim: received.listing.listing.title),
                        detail: received.pendingCount > 0 ? Text("^[\(received.pendingCount) pending offer](inflect: true)") : Text("No pending offers"),
                        thumbnail: ListingThumbnail(url: received.listing.coverPhotoURL, category: received.listing.listing.category, tint: received.listing.listing.sortedOptions.first ?? .free)
                    ) {
                        if received.listing.listing.status == .reserved {
                            TagBadge("Pending trade", systemImage: "clock", tone: .deadline)
                        }
                    }
                }
            }
            .refreshable { await viewModel.load() }
        }
    }
}

private struct ChatList: View {
    @ObservedObject var viewModel: ActivityViewModel

    var body: some View {
        if viewModel.chats.isEmpty {
            StateView(kind: .empty, title: "No chats yet", message: "When an offer is accepted, your chat opens here.", systemImage: "bubble.left.and.bubble.right")
        } else {
            List(viewModel.chats) { chat in
                NavigationLink(value: ChatRoute.chat(chat.id)) {
                    ChatListRow(chat: chat)
                }
            }
            .refreshable { await viewModel.load() }
        }
    }
}

private struct ChatListRow: View {
    let chat: ChatSummary

    var body: some View {
        HStack(spacing: Spacing.sm) {
            AvatarView(initials: chat.otherPerson.initials)
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(verbatim: chat.otherPerson.displayName).font(.passdownHeadline)
                Text(verbatim: chat.offer.chatContextText)
                    .font(.passdownFootnote)
                    .foregroundStyle(Color.muted)
                if let lastMessage = chat.lastMessage {
                    Text(verbatim: lastMessage.body)
                        .font(.passdownSubheadline)
                        .foregroundStyle(Color.ink)
                        .lineLimit(1)
                }
            }
        }
        .padding(.vertical, Spacing.xxs)
        .accessibilityElement(children: .combine)
    }
}

extension ActivityViewModel.SentFilter {
    var title: Text {
        switch self {
        case .all: Text("All")
        case .pending: Text("Pending")
        case .accepted: Text("Accepted")
        case .closed: Text("Closed")
        }
    }
}

@MainActor
private func previewActivity() -> some View {
    let services = AppServices.dummy()
    return NavigationStack {
        ActivityView(viewModel: ActivityViewModel(offerService: services.offers, chatService: services.chats))
            .listingDestinations(viewer: PreviewData.jordan, services: services)
    }
}

#Preview("Light") { previewActivity() }
#Preview("Dark") { previewActivity().preferredColorScheme(.dark) }
#Preview("XXXL") { previewActivity().dynamicTypeSize(.accessibility5) }
