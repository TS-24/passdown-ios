import Combine
import Foundation
import OSLog

/// My saved searches, their new matches, and whether alerts can reach me.
@MainActor
final class SavedSearchesViewModel: ObservableObject {
    enum LoadState: Equatable {
        case loading, loaded, failed(FailureReason)
    }

    @Published private(set) var searches: [SavedSearch] = []
    @Published private(set) var loadState: LoadState = .loading
    @Published private(set) var notificationAuthorization: NotificationAuthorization = .notDetermined
    /// Why the last delete didn't go through, shown above the list.
    @Published private(set) var actionFailure: FailureReason?

    private let savedSearchService: SavedSearchServiceProtocol
    private let notificationService: NotificationServiceProtocol

    init(savedSearchService: SavedSearchServiceProtocol, notificationService: NotificationServiceProtocol) {
        self.savedSearchService = savedSearchService
        self.notificationService = notificationService
    }

    /// Matches keep counting here even when alerts can't reach the phone.
    var showsAlertsOffBanner: Bool {
        notificationAuthorization == .denied
    }

    func load() async {
        if searches.isEmpty { loadState = .loading }
        notificationAuthorization = await notificationService.authorization()
        do {
            searches = try await savedSearchService.savedSearches()
            loadState = .loaded
        } catch {
            Logger.network.error("Loading saved searches failed: \(error.localizedDescription, privacy: .private)")
            loadState = .failed(FailureReason(error))
        }
    }

    func delete(_ search: SavedSearch) async {
        actionFailure = nil
        do {
            try await savedSearchService.deleteSavedSearch(id: search.id)
            searches.removeAll { $0.id == search.id }
        } catch {
            Logger.network.error("Deleting a saved search failed: \(error.localizedDescription, privacy: .private)")
            actionFailure = FailureReason(error)
        }
    }

    /// Clears the new-match count and returns the query to run again.
    func rerun(_ search: SavedSearch) async -> String {
        do {
            try await savedSearchService.markSeen(id: search.id)
            if let index = searches.firstIndex(where: { $0.id == search.id }) {
                searches[index].newMatchCount = 0
            }
        } catch {
            Logger.network.error("Marking a saved search seen failed: \(error.localizedDescription, privacy: .private)")
        }
        return search.query
    }
}
