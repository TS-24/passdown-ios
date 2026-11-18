import Foundation

/// Saved searches (owner only), the plan's `saved-search-alerts` matching, and `delete_account`.
extension DummyBackend: SavedSearchServiceProtocol {
    func savedSearches() async throws -> [SavedSearch] {
        let owner = try requireCurrentUser()
        return savedSearches.filter { $0.userID == owner.id }.sorted { $0.createdAt > $1.createdAt }
    }

    func saveSearch(query: String) async throws -> SavedSearch {
        let owner = try requireCurrentUser()
        let search = SavedSearch(id: UUID(), userID: owner.id, query: query, newMatchCount: 0, createdAt: .now)
        savedSearches.append(search)
        return search
    }

    func deleteSavedSearch(id: UUID) async throws {
        let owner = try requireCurrentUser()
        savedSearches.removeAll { $0.id == id && $0.userID == owner.id }
    }

    func markSeen(id: UUID) async throws {
        let owner = try requireCurrentUser()
        guard let index = savedSearches.firstIndex(where: { $0.id == id && $0.userID == owner.id }) else { throw DummyBackendError.notFound }
        savedSearches[index].newMatchCount = 0
    }

    func deleteAccount() async throws {
        let user = try requireCurrentUser()
        for index in listings.indices where listings[index].ownerID == user.id && listings[index].status == .active {
            listings[index].status = .withdrawn
            settleOffers(touching: [listings[index].id], except: nil)
        }
        for index in offers.indices where offers[index].bidderID == user.id && offers[index].status == .pending {
            offers[index].status = .withdrawn
        }
        savedSearches.removeAll { $0.userID == user.id }
        deletedUserIDs.insert(user.id)
        emails = emails.filter { $0.value != user.id }
        phones = phones.filter { $0.value != user.id }
        currentUserID = nil
    }

    /// A deterministic match per saved search, no AI call per listing: cheap, predictable, testable.
    func countNewMatches(for listing: Listing) {
        for index in savedSearches.indices {
            let search = savedSearches[index]
            guard search.userID != listing.ownerID, let watcher = profiles[search.userID], !deletedUserIDs.contains(watcher.id),
                  isVisible(listing, to: watcher), !isBlocked(listing.ownerID, from: watcher.id) else { continue }
            if DummySearchEngine.matches(listing, intent: DummySearchEngine.parse(search.query, campus: campus)) {
                savedSearches[index].newMatchCount += 1
            }
        }
    }
}
