import Combine
import Foundation
import OSLog

/// Trade-friendly listings my item could get me.
@MainActor
final class TradeMatchesViewModel: ObservableObject {
    enum State: Equatable {
        case loading, loaded([TradeMatch]), failed(FailureReason)
    }

    @Published private(set) var state: State = .loading

    let item: FeedListing
    private let searchService: SearchServiceProtocol

    init(item: FeedListing, searchService: SearchServiceProtocol) {
        self.item = item
        self.searchService = searchService
    }

    func load() async {
        do {
            state = .loaded(try await searchService.tradeMatches(for: item.id))
        } catch {
            Logger.network.error("Loading trade matches failed: \(error.localizedDescription, privacy: .private)")
            state = .failed(FailureReason(error))
        }
    }
}
