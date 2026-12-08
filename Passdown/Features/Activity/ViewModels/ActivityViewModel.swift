import Combine
import Foundation
import OSLog

/// Activity at a glance: what needs your response, what's waiting on someone else, what's ready for pickup, and what's done.
@MainActor
final class ActivityViewModel: ObservableObject {
    enum LoadState: Equatable {
        case loading, loaded, failed
    }

    @Published private(set) var sections: [ActivitySection] = []
    /// Kept for the sent offer screen, which reads and withdraws from here.
    @Published private(set) var sent: [OfferSummary] = []
    @Published private(set) var loadState: LoadState = .loading

    private let offerService: OfferServiceProtocol
    private let chatService: ChatServiceProtocol

    init(offerService: OfferServiceProtocol, chatService: ChatServiceProtocol) {
        self.offerService = offerService
        self.chatService = chatService
    }

    func load() async {
        if sections.isEmpty { loadState = .loading }
        do {
            async let sentOffers = offerService.sentOffers()
            async let receivedOffers = offerService.receivedOffers()
            async let chatList = chatService.chats()
            let (sent, received, chats) = try await (sentOffers, receivedOffers, chatList)
            self.sent = sent
            sections = Self.sections(from: Self.items(received: received, sent: sent, chats: chats))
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

    /// Accepted offers show up through their chat, so the sent list only adds pending and finished ones.
    static func items(received: [OfferSummary], sent: [OfferSummary], chats: [ChatSummary]) -> [ActivityItem] {
        let needsResponse = received
            .filter(\.needsSellerResponse)
            .map(ActivityItem.incoming)
        let sentItems = sent.filter { $0.offer.status != .accepted }.map(ActivityItem.sent)
        return needsResponse + sentItems + chats.map(ActivityItem.exchange)
    }

    private static func sections(from items: [ActivityItem]) -> [ActivitySection] {
        Dictionary(grouping: items, by: \.status.section)
            .map { kind, items in ActivitySection(kind: kind, items: items.sorted { $0.date > $1.date }) }
            .sorted { $0.kind < $1.kind }
    }
}
