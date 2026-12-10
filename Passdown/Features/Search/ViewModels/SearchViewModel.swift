import Combine
import Foundation
import OSLog

/// Plain-language search: one query, then on-device chips that narrow the results without a new search.
@MainActor
final class SearchViewModel: ObservableObject {
    enum Chip: Hashable, CaseIterable {
        case willTrade, under20, pickupThisWeek, freeOnly
    }

    enum State: Equatable {
        case idle, loading, loaded(SearchResponse), failed(FailureReason)
    }

    static let suggestions = ["free or cheap furniture", "a bookshelf I can trade my lamp for", "cheap mini fridge near North Campus this week"]

    @Published var query: String
    @Published var activeChips: Set<Chip> = []
    @Published private(set) var state: State = .idle
    @Published private(set) var isSaved = false
    /// Why the last Save search didn't stick, shown under the button.
    @Published private(set) var saveFailure: FailureReason?

    private let searchService: SearchServiceProtocol
    private let savedSearchService: SavedSearchServiceProtocol?
    private let now: () -> Date

    init(query: String = "", searchService: SearchServiceProtocol, savedSearchService: SavedSearchServiceProtocol? = nil, now: @escaping () -> Date = Date.init) {
        self.query = query
        self.searchService = searchService
        self.savedSearchService = savedSearchService
        self.now = now
    }

    /// Keeps these words so new matches get counted on Saved searches.
    func saveSearch() async {
        guard let savedSearchService, !isSaved, !trimmedQuery.isEmpty else { return }
        saveFailure = nil
        do {
            _ = try await savedSearchService.saveSearch(FeedRequest(query: trimmedQuery))
            isSaved = true
        } catch {
            Logger.network.error("Saving the search failed: \(error.localizedDescription, privacy: .private)")
            saveFailure = FailureReason(error)
        }
    }

    var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The returned set narrowed by the active chips, on device: chips never trigger a new search.
    var visibleResults: [SearchResult] {
        guard case .loaded(let response) = state else { return [] }
        return response.results.filter { result in activeChips.allSatisfy { $0.keeps(result.listing.listing, now: now()) } }
    }

    func search() async {
        guard !trimmedQuery.isEmpty else { return }
        state = .loading
        do {
            state = .loaded(try await searchService.search(trimmedQuery))
        } catch {
            Logger.network.error("Search failed: \(error.localizedDescription, privacy: .private)")
            state = .failed(FailureReason(error))
        }
    }

    func toggle(_ chip: Chip) {
        if activeChips.contains(chip) {
            activeChips.remove(chip)
        } else {
            activeChips.insert(chip)
        }
    }

    /// "Best match" is the unfiltered, ranked list.
    func clearChips() {
        activeChips = []
    }
}

extension SearchViewModel.Chip {
    private static let pickupWindow: TimeInterval = 7 * 86_400
    static let underPriceDollars = 20

    /// Under $20 counts Free listings and leaves out listings with no price at all.
    func keeps(_ listing: Listing, now: Date) -> Bool {
        switch self {
        case .willTrade: listing.options.contains(.trade)
        case .under20: listing.options.contains(.free) || (listing.priceDollars.map { $0 <= Self.underPriceDollars } ?? false)
        case .pickupThisWeek: listing.availableUntil.timeIntervalSince(now) <= Self.pickupWindow
        case .freeOnly: listing.options.contains(.free)
        }
    }
}
