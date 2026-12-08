import Combine
import Foundation
import OSLog

/// My own profile: stats, and the passed-down exchanges I still haven't rated.
@MainActor
final class ProfileViewModel: ObservableObject {
    @Published private(set) var profile: PublicProfile?
    @Published private(set) var exchangesToRate: [OfferSummary] = []
    @Published private(set) var didFail = false
    /// Offers on my listings waiting for Accept or Decline, newest first, the same order as Activity.
    @Published private(set) var needsResponse: [ActivityItem] = []

    /// How many waiting offers the card shows before "See all".
    static let previewLimit = 3

    var needsResponseCount: Int { needsResponse.count }
    var needsResponsePreview: [ActivityItem] { Array(needsResponse.prefix(Self.previewLimit)) }
    var needsResponseOverflowCount: Int { max(0, needsResponse.count - Self.previewLimit) }

    let user: UserSummary
    private let profileService: PublicProfileServiceProtocol
    private let safetyService: SafetyServiceProtocol
    private let savedSearchService: SavedSearchServiceProtocol
    private let offerService: OfferServiceProtocol

    init(
        user: UserSummary, profileService: PublicProfileServiceProtocol, safetyService: SafetyServiceProtocol,
        savedSearchService: SavedSearchServiceProtocol, offerService: OfferServiceProtocol
    ) {
        self.user = user
        self.profileService = profileService
        self.safetyService = safetyService
        self.savedSearchService = savedSearchService
        self.offerService = offerService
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
        await loadNeedsResponse()
    }

    /// Kept apart from the stats so missing offers never hide the profile.
    private func loadNeedsResponse() async {
        do {
            needsResponse = try await offerService.receivedOffers()
                .filter(\.needsSellerResponse)
                .map(ActivityItem.incoming)
                .sorted { $0.date > $1.date }
        } catch {
            Logger.network.error("Loading offers to answer failed: \(error.localizedDescription, privacy: .private)")
            needsResponse = []
        }
    }

    /// The other person in an exchange: the bidder if I sold, the seller if I bid.
    func ratee(for exchange: OfferSummary) -> UserSummary {
        exchange.bidder.id == user.id ? exchange.listing.seller : exchange.bidder
    }
}
