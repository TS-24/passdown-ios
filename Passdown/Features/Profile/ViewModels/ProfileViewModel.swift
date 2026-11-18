import Combine
import Foundation
import OSLog

/// My own profile: stats, and the passed-down exchanges I still haven't rated.
@MainActor
final class ProfileViewModel: ObservableObject {
    @Published private(set) var profile: PublicProfile?
    @Published private(set) var exchangesToRate: [OfferSummary] = []
    @Published private(set) var didFail = false

    let user: UserSummary
    private let profileService: PublicProfileServiceProtocol
    private let safetyService: SafetyServiceProtocol
    private let savedSearchService: SavedSearchServiceProtocol

    init(user: UserSummary, profileService: PublicProfileServiceProtocol, safetyService: SafetyServiceProtocol, savedSearchService: SavedSearchServiceProtocol) {
        self.user = user
        self.profileService = profileService
        self.safetyService = safetyService
        self.savedSearchService = savedSearchService
    }

    /// True once the account is gone; the screen then signs out.
    func deleteAccount() async -> Bool {
        do {
            try await savedSearchService.deleteAccount()
            return true
        } catch {
            Logger.network.error("Deleting the account failed: \(error.localizedDescription, privacy: .private)")
            didFail = true
            return false
        }
    }

    func load() async {
        didFail = false
        do {
            async let stats = profileService.publicProfile(userID: user.id)
            async let unrated = safetyService.unratedExchanges()
            (profile, exchangesToRate) = try await (stats, unrated)
        } catch {
            Logger.network.error("Loading my profile failed: \(error.localizedDescription, privacy: .private)")
            didFail = true
        }
    }

    /// The other person in an exchange: the bidder if I sold, the seller if I bid.
    func ratee(for exchange: OfferSummary) -> UserSummary {
        exchange.bidder.id == user.id ? exchange.listing.seller : exchange.bidder
    }
}
