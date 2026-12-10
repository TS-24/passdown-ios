import Foundation

/// Saved searches (owner only), counted as listings are posted, and account deletion.
extension DummyBackend: SavedSearchServiceProtocol {
    func savedSearches() async throws -> [SavedSearch] {
        let owner = try requireCurrentUser()
        return savedSearches.filter { $0.userID == owner.id }.sorted { $0.createdAt > $1.createdAt }
    }

    func saveSearch(_ request: FeedRequest) async throws -> SavedSearch {
        let owner = try requireCurrentUser()
        let search = SavedSearch(
            id: UUID(), userID: owner.id, query: request.query, filters: request.filters, newMatchCount: 0, createdAt: .now, lastCheckedAt: .now
        )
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

    /// Any password works, as in sign-in.
    func deleteAccount(password: String) async throws {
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
        for code in invites.keys where invites[code]?.inviterID == user.id && invites[code]?.redeemedBy == nil {
            invites[code] = nil
        }
        currentUserID = nil
    }

    /// The same match Discover runs for the saved words and filters.
    func countNewMatches(for listing: Listing) {
        for index in savedSearches.indices {
            let search = savedSearches[index]
            guard search.userID != listing.ownerID, let watcher = profiles[search.userID], !deletedUserIDs.contains(watcher.id),
                  isVisible(listing, to: watcher), !isBlocked(listing.ownerID, from: watcher.id) else { continue }
            if search.request.matches(listing) {
                savedSearches[index].newMatchCount += 1
            }
        }
    }
}
