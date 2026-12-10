import Combine
import Foundation
import OSLog

/// The campus feed: a debounced search term combined with category, price, and condition filters, in newest-first pages.
@MainActor
final class DiscoverViewModel: ObservableObject {
    enum LoadState: Equatable {
        case loading, loaded, failed
    }

    @Published var filters = FeedFilters() {
        didSet {
            guard filters != oldValue else { return }
            scheduleLoad(after: .zero)
        }
    }
    @Published var searchText = "" {
        didSet {
            guard searchText != oldValue else { return }
            scheduleLoad(after: searchDebounce)
        }
    }
    /// The listing being reported from a card's long-press menu.
    @Published var reportedListing: FeedListing?
    @Published private(set) var items: [FeedListing] = []
    @Published private(set) var loadState: LoadState = .loading
    @Published private(set) var isLoadingMore = false
    @Published private(set) var campus: Campus?
    /// The search Save search kept last, so the button reads "Saved" until the search changes.
    @Published private(set) var savedRequest: FeedRequest?
    @Published var saveSearchFailure: FailureReason?

    /// The reload a filter or search change started; a newer change cancels it.
    private(set) var pendingLoad: Task<Void, Never>?
    private var nextCursor: FeedCursor?
    private let feedService: FeedServiceProtocol
    private let campusService: CampusServiceProtocol
    private let savedSearchService: SavedSearchServiceProtocol
    private let searchDebounce: Duration
    let viewerID: UUID

    /// `request` starts the feed already searched, as a saved search runs again.
    init(
        feedService: FeedServiceProtocol, campusService: CampusServiceProtocol, savedSearchService: SavedSearchServiceProtocol,
        viewerID: UUID, request: FeedRequest = FeedRequest(), searchDebounce: Duration = .milliseconds(300)
    ) {
        self.feedService = feedService
        self.campusService = campusService
        self.savedSearchService = savedSearchService
        self.viewerID = viewerID
        self.searchDebounce = searchDebounce
        _filters = Published(initialValue: request.filters)
        _searchText = Published(initialValue: request.query)
    }

    var hasMore: Bool { nextCursor != nil }

    var isSearching: Bool {
        !trimmedQuery.isEmpty || !filters.isEmpty
    }

    var isCurrentSearchSaved: Bool {
        savedRequest == currentRequest
    }

    private var currentRequest: FeedRequest {
        FeedRequest(filters: filters, query: trimmedQuery)
    }

    func saveSearch() async {
        guard isSearching, !isCurrentSearchSaved else { return }
        let request = currentRequest
        saveSearchFailure = nil
        do {
            _ = try await savedSearchService.saveSearch(request)
            savedRequest = request
        } catch {
            Logger.network.error("Saving the search failed: \(error.localizedDescription, privacy: .private)")
            saveSearchFailure = FailureReason(error)
        }
    }

    /// First page for the current filter and search, replacing what's shown.
    func load() async {
        if items.isEmpty { loadState = .loading }
        await loadCampusIfNeeded()
        do {
            let page = try await feedService.feed(currentRequest)
            guard !Task.isCancelled else { return }
            items = page.items
            nextCursor = page.nextCursor
            loadState = .loaded
        } catch {
            guard !Task.isCancelled else { return }
            Logger.network.error("Loading the feed failed: \(error.localizedDescription, privacy: .private)")
            loadState = .failed
        }
    }

    func loadMore() async {
        guard let nextCursor, !isLoadingMore else { return }
        isLoadingMore = true
        defer { isLoadingMore = false }
        do {
            let page = try await feedService.feed(FeedRequest(filters: filters, query: trimmedQuery, cursor: nextCursor))
            items += page.items
            self.nextCursor = page.nextCursor
        } catch {
            Logger.network.error("Loading more of the feed failed: \(error.localizedDescription, privacy: .private)")
        }
    }

    func loadMoreIfNeeded(after item: FeedListing) async {
        guard item.id == items.last?.id else { return }
        await loadMore()
    }

    func clearSearch() {
        searchText = ""
        filters = FeedFilters()
    }

    private var trimmedQuery: String {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func scheduleLoad(after delay: Duration) {
        pendingLoad?.cancel()
        pendingLoad = Task { [weak self] in
            if delay > .zero {
                do {
                    try await Task.sleep(for: delay)
                } catch {
                    return
                }
            }
            await self?.load()
        }
    }

    /// The campus sets the time zone deadlines are shown in; without it they fall back to the device's.
    private func loadCampusIfNeeded() async {
        guard campus == nil else { return }
        do {
            campus = try await campusService.currentCampus()
        } catch {
            Logger.network.error("Loading the campus failed: \(error.localizedDescription, privacy: .private)")
        }
    }
}
