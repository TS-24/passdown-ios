import Combine
import Foundation
import OSLog

/// Fetches a listing by ID, for screens opened from a notification or link.
@MainActor
final class ListingLoaderViewModel: ObservableObject {
    enum State: Equatable {
        case loading, loaded(FeedListing), failed
    }

    @Published private(set) var state: State = .loading

    private let listingID: UUID
    private let feedService: FeedServiceProtocol

    init(listingID: UUID, feedService: FeedServiceProtocol) {
        self.listingID = listingID
        self.feedService = feedService
    }

    func load() async {
        do {
            state = .loaded(try await feedService.listing(id: listingID))
        } catch {
            Logger.network.error("Loading a linked listing failed: \(error.localizedDescription, privacy: .private)")
            state = .failed
        }
    }
}
