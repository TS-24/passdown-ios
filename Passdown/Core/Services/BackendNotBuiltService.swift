import Foundation

enum BackendError: LocalizedError {
    case notBuiltYet

    var errorDescription: String? {
        String(localized: "This part of Passdown isn't connected yet. Turn on dummy data to try it.")
    }
}

/// Stands in for the Firebase services that don't exist yet, so live mode shows an error state
/// instead of crashing. Dummy-data mode uses `DummyBackend` instead.
struct BackendNotBuiltService: AuthServiceProtocol, ProfileServiceProtocol, ListingServiceProtocol, CampusServiceProtocol, FeedServiceProtocol, PublicProfileServiceProtocol, OfferServiceProtocol, ChatServiceProtocol, CommunityServiceProtocol, SafetyServiceProtocol, SearchServiceProtocol, SavedSearchServiceProtocol {
    func sendEmailCode(to email: String) async throws { throw BackendError.notBuiltYet }
    func verifyEmailCode(email: String, code: String) async throws -> Profile? { throw BackendError.notBuiltYet }
    /// Nobody is signed in, so the app opens on onboarding.
    func currentSession() async -> AuthSession? { nil }
    func signOut() async throws {}

    func currentProfile() async throws -> Profile? { throw BackendError.notBuiltYet }
    func completeProfile(firstName: String, lastInitial: String, classYear: Int?) async throws -> Profile { throw BackendError.notBuiltYet }

    func createListing(_ draft: ListingDraft) async throws -> Listing { throw BackendError.notBuiltYet }
    func updateListing(_ draft: ListingDraft) async throws -> Listing { throw BackendError.notBuiltYet }
    func myListings() async throws -> [Listing] { throw BackendError.notBuiltYet }
    func uploadPhoto(_ data: Data, listingID: UUID) async throws -> String { throw BackendError.notBuiltYet }
    func photoURLs(for storagePaths: [String]) async throws -> [String: URL] { throw BackendError.notBuiltYet }
    func currentCampus() async throws -> Campus { throw BackendError.notBuiltYet }

    func feed(_ request: FeedRequest) async throws -> FeedPage { throw BackendError.notBuiltYet }
    func listing(id: UUID) async throws -> FeedListing { throw BackendError.notBuiltYet }
    func publicProfile(userID: UUID) async throws -> PublicProfile { throw BackendError.notBuiltYet }

    func submitOffer(_ draft: OfferDraft) async throws -> OfferSummary { throw BackendError.notBuiltYet }
    func acceptOffer(id: UUID) async throws -> OfferSummary { throw BackendError.notBuiltYet }
    func declineOffer(id: UUID) async throws { throw BackendError.notBuiltYet }
    func withdrawOffer(id: UUID) async throws { throw BackendError.notBuiltYet }
    func withdrawListing(id: UUID) async throws { throw BackendError.notBuiltYet }
    func sentOffers() async throws -> [OfferSummary] { throw BackendError.notBuiltYet }
    func receivedOffersByListing() async throws -> [ReceivedListing] { throw BackendError.notBuiltYet }
    func receivedOffers() async throws -> [OfferSummary] { throw BackendError.notBuiltYet }
    func offers(forListing listingID: UUID) async throws -> [OfferSummary] { throw BackendError.notBuiltYet }
    func markPassedDown(listingID: UUID) async throws -> PassedDownResult { throw BackendError.notBuiltYet }

    func chats() async throws -> [ChatSummary] { throw BackendError.notBuiltYet }
    func chat(id: UUID) async throws -> ChatSummary { throw BackendError.notBuiltYet }
    func chat(forOffer offerID: UUID) async throws -> ChatSummary { throw BackendError.notBuiltYet }
    func messages(chatID: UUID) -> AsyncThrowingStream<Message, Error> {
        AsyncThrowingStream { $0.finish(throwing: BackendError.notBuiltYet) }
    }
    func send(_ body: String, chatID: UUID) async throws -> Message { throw BackendError.notBuiltYet }

    func sendPhoneCode(to phone: String) async throws { throw BackendError.notBuiltYet }
    func verifyPhoneCode(phone: String, code: String) async throws -> Profile? { throw BackendError.notBuiltYet }
    func completeCommunityProfile(firstName: String, lastInitial: String) async throws -> Profile { throw BackendError.notBuiltYet }
    func completeIdentityCheck(result: IdentityCheckResult) async throws -> Profile { throw BackendError.notBuiltYet }
    func refreshIdentityStatus() async throws -> Profile { throw BackendError.notBuiltYet }
    func setVisibility(_ visibility: ListingVisibility, listingID: UUID) async throws -> Listing { throw BackendError.notBuiltYet }

    func meetupSpots() async throws -> [MeetupSpot] { throw BackendError.notBuiltYet }
    func meetup(chatID: UUID) async throws -> Meetup? { throw BackendError.notBuiltYet }
    func proposeMeetup(chatID: UUID, spotID: UUID, at time: Date) async throws -> Meetup { throw BackendError.notBuiltYet }
    func respondToMeetup(id: UUID, confirm: Bool) async throws -> Meetup { throw BackendError.notBuiltYet }
    func unratedExchanges() async throws -> [OfferSummary] { throw BackendError.notBuiltYet }
    func rate(offerID: UUID, stars: Int, feedback: String) async throws -> PublicProfile { throw BackendError.notBuiltYet }
    func report(_ report: ReportDraft) async throws { throw BackendError.notBuiltYet }

    func search(_ query: String) async throws -> SearchResponse { throw BackendError.notBuiltYet }
    func tradeMatches(for listingID: UUID) async throws -> [TradeMatch] { throw BackendError.notBuiltYet }

    func savedSearches() async throws -> [SavedSearch] { throw BackendError.notBuiltYet }
    func saveSearch(query: String) async throws -> SavedSearch { throw BackendError.notBuiltYet }
    func deleteSavedSearch(id: UUID) async throws { throw BackendError.notBuiltYet }
    func markSeen(id: UUID) async throws { throw BackendError.notBuiltYet }
    func deleteAccount() async throws { throw BackendError.notBuiltYet }
}
