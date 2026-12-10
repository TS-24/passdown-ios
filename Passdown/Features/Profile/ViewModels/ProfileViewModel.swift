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
    /// A swipe-to-Decline that didn't go through; the offer stays on the card.
    @Published private(set) var declineFailed = false
    /// Why Delete account didn't go through; kept apart from the stats error.
    @Published private(set) var deleteAccountFailure: AuthError?

    /// Whether the card is opened past its first few offers ("Show 2 more").
    @Published private(set) var showsAllNeedsResponse = false

    /// How many waiting offers the card shows before "Show more".
    static let previewLimit = 3

    var needsResponseCount: Int { needsResponse.count }
    var visibleNeedsResponse: [ActivityItem] {
        showsAllNeedsResponse ? needsResponse : Array(needsResponse.prefix(Self.previewLimit))
    }
    var hiddenNeedsResponseCount: Int { needsResponse.count - visibleNeedsResponse.count }

    func toggleShowsAllNeedsResponse() {
        showsAllNeedsResponse.toggle()
    }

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
    func deleteAccount(password: String) async -> Bool {
        deleteAccountFailure = nil
        do {
            try await savedSearchService.deleteAccount(password: password)
            return true
        } catch {
            Logger.network.error("Deleting the account failed: \(error.localizedDescription, privacy: .private)")
            deleteAccountFailure = AuthError(error)
            return false
        }
    }

    func load() async {
        didFail = false
        do {
            profile = try await profileService.publicProfile(userID: user.id)
        } catch {
            Logger.network.error("Loading my profile failed: \(error.localizedDescription, privacy: .private)")
            didFail = true
        }
        await loadExchangesToRate()
        await loadNeedsResponse()
    }

    /// Kept apart from the stats, which live mode has before it has ratings.
    private func loadExchangesToRate() async {
        do {
            exchangesToRate = try await safetyService.unratedExchanges()
        } catch {
            Logger.network.error("Loading exchanges to rate failed: \(error.localizedDescription, privacy: .private)")
            exchangesToRate = []
        }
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

    /// Declines a waiting offer straight from the card, then refreshes so it leaves.
    func decline(_ item: ActivityItem) async {
        guard case .receivedOffer(let offer) = item.destination else { return }
        declineFailed = false
        do {
            try await offerService.declineOffer(id: offer.id)
        } catch {
            Logger.network.error("Declining from Profile failed: \(error.localizedDescription, privacy: .private)")
            declineFailed = true
            return
        }
        await loadNeedsResponse()
    }

    /// The other person in an exchange: the bidder if I sold, the seller if I bid.
    func ratee(for exchange: OfferSummary) -> UserSummary {
        exchange.bidder.id == user.id ? exchange.listing.seller : exchange.bidder
    }
}
