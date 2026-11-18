import Combine
import Foundation
import OSLog

/// The Activity tab: offers I sent, offers on my listings, and (phase 6) chats.
@MainActor
final class ActivityViewModel: ObservableObject {
    enum Segment: Hashable, CaseIterable {
        case sent, received, chats
    }

    enum SentFilter: Hashable, CaseIterable {
        case all, pending, accepted, closed
    }

    enum LoadState: Equatable {
        case loading, loaded, failed
    }

    @Published var segment: Segment = .sent
    @Published var sentFilter: SentFilter = .all
    @Published private(set) var sent: [OfferSummary] = []
    @Published private(set) var received: [ReceivedListing] = []
    @Published private(set) var chats: [ChatSummary] = []
    @Published private(set) var loadState: LoadState = .loading

    private let offerService: OfferServiceProtocol
    private let chatService: ChatServiceProtocol

    init(offerService: OfferServiceProtocol, chatService: ChatServiceProtocol) {
        self.offerService = offerService
        self.chatService = chatService
    }

    var filteredSent: [OfferSummary] {
        sent.filter { sentFilter.includes($0.offer.status) }
    }

    func load() async {
        if sent.isEmpty && received.isEmpty { loadState = .loading }
        do {
            async let sentOffers = offerService.sentOffers()
            async let receivedListings = offerService.receivedOffersByListing()
            async let chatList = chatService.chats()
            (sent, received, chats) = try await (sentOffers, receivedListings, chatList)
            loadState = .loaded
        } catch {
            Logger.network.error("Loading activity failed: \(error.localizedDescription, privacy: .private)")
            loadState = .failed
        }
    }

    func withdraw(_ offer: OfferSummary) async {
        do {
            try await offerService.withdrawOffer(id: offer.id)
            await load()
        } catch {
            Logger.network.error("Withdrawing an offer failed: \(error.localizedDescription, privacy: .private)")
        }
    }
}

extension ActivityViewModel.SentFilter {
    /// "Closed" covers every way an offer can end without winning.
    func includes(_ status: OfferStatus) -> Bool {
        switch self {
        case .all: true
        case .pending: status == .pending
        case .accepted: status == .accepted
        case .closed: [.closed, .declined, .withdrawn, .unavailable].contains(status)
        }
    }
}
