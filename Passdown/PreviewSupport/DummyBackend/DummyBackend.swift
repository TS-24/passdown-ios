import Foundation

enum DummyBackendError: LocalizedError {
    case notSignedIn, notFound

    var errorDescription: String? {
        switch self {
        case .notSignedIn: String(localized: "Please sign in again.")
        case .notFound: String(localized: "That isn't available anymore.")
        }
    }
}

/// An in-memory stand-in for the whole backend, used when `USE_DUMMY_DATA = YES`.
/// Every service shares this one actor, so what one screen changes the others see.
/// Each service lives in its own `DummyBackend+<Service>.swift` extension.
actor DummyBackend {
    var campus: Campus
    var profiles: [UUID: Profile]
    var emails: [String: UUID]
    var invites: [String: DummyInvite]
    /// Invites each student created, by UTC month, as the rules count them.
    var inviteQuotas: [UUID: DummyInviteQuota] = [:]
    var listings: [Listing]
    var photoURLs: [String: URL]
    var offers: [Offer]
    var chats: [Chat]
    var messages: [Message]
    /// Open message streams by chat, so a sent message reaches every screen showing that chat.
    var messageListeners: [UUID: [UUID: AsyncThrowingStream<Message, Error>.Continuation]] = [:]
    /// Chats where the other person has already sent their one canned reply this launch.
    var repliedChatIDs: Set<UUID> = []
    var ratings: [Rating]
    var reports: [ReportDraft] = []
    /// Blocker to blocked. A block hides both people from each other everywhere.
    var blocks: [UUID: Set<UUID>] = [:]
    /// Exchanges completed before the seeded story, so seeded ratings have counts to match.
    var priorExchangeCounts: [UUID: Int]
    var savedSearches: [SavedSearch]
    var deletedUserIDs: Set<UUID> = []
    var currentUserID: UUID?
    /// Signed up but not confirmed yet. Dummy inboxes confirm the moment the student checks.
    var unconfirmedEmail: String?

    init(seed: DummySeed = .make()) {
        campus = seed.campus
        profiles = Dictionary(uniqueKeysWithValues: seed.profiles.map { ($0.id, $0) })
        emails = seed.emails
        invites = Dictionary(uniqueKeysWithValues: seed.invites.map { ($0.code, $0) })
        listings = seed.listings
        photoURLs = seed.photoURLs
        offers = seed.offers
        chats = seed.chats
        ratings = seed.ratings
        priorExchangeCounts = seed.priorExchangeCounts
        savedSearches = seed.savedSearches
        messages = seed.messages
        currentUserID = seed.signedInUserID
    }

    func requireCurrentUser() throws -> Profile {
        guard let currentUserID, let profile = profiles[currentUserID] else { throw DummyBackendError.notSignedIn }
        return profile
    }

    func summary(of userID: UUID) -> UserSummary? {
        guard var summary = profiles[userID].map(UserSummary.init) else { return nil }
        summary.rating = averageRating(for: userID).average
        return summary
    }

    func listingIndex(_ id: UUID) throws -> Int {
        guard let index = listings.firstIndex(where: { $0.id == id }) else { throw DummyBackendError.notFound }
        return index
    }

    func feedListing(_ listing: Listing) -> FeedListing? {
        guard let seller = summary(of: listing.ownerID) else { return nil }
        return FeedListing(
            listing: listing,
            seller: seller,
            coverPhotoURL: listing.coverPhotoPath.flatMap { photoURLs[$0] },
            responseCount: pendingCount(on: listing.id)
        )
    }
}

// MARK: - Auth and profile

extension DummyBackend: AuthServiceProtocol {
    /// Any password works. A known email signs straight in; a new school email confirms first. Other
    /// emails only sign in, since community members join through an invite.
    func signIn(email: String, password: String) async throws -> SignInResult {
        if let userID = emails[email] {
            currentUserID = userID
            return .signedIn(profiles[userID])
        }
        guard Self.isSchoolEmail(email) else { throw AuthError.domainNotAllowed }
        unconfirmedEmail = email
        return .needsEmailVerification
    }

    /// Any school address works, not just the seeded campus's domain.
    static func isSchoolEmail(_ email: String) -> Bool {
        let domain = email.lowercased().split(separator: "@").last.map(String.init) ?? ""
        return email.contains("@") && domain.hasSuffix(".edu") && domain.count > ".edu".count
    }

    func resendVerificationEmail() async throws {}

    /// Any password works here, so there's nothing to reset.
    func sendPasswordReset(email: String) async throws {}

    func checkEmailVerification() async throws -> SignInResult {
        guard let unconfirmedEmail else { throw DummyBackendError.notSignedIn }
        let userID = emails[unconfirmedEmail] ?? UUID()
        emails[unconfirmedEmail] = userID
        currentUserID = userID
        self.unconfirmedEmail = nil
        return .signedIn(profiles[userID])
    }

    func currentSession() async -> AuthSession? {
        guard let currentUserID else { return nil }
        return AuthSession(userID: currentUserID, email: emails.first { $0.value == currentUserID }?.key)
    }

    func signOut() async throws {
        currentUserID = nil
    }
}

extension DummyBackend: ProfileServiceProtocol {
    func currentProfile() async throws -> Profile? {
        currentUserID.flatMap { profiles[$0] }
    }

    func completeProfile(firstName: String, lastInitial: String, classYear: Int?) async throws -> Profile {
        guard let currentUserID else { throw DummyBackendError.notSignedIn }
        let profile = Profile(
            id: currentUserID,
            campusID: campus.id,
            role: .student,
            firstName: firstName,
            lastInitial: lastInitial,
            classYear: classYear,
            verification: .student
        )
        profiles[currentUserID] = profile
        return profile
    }
}

// MARK: - Listings and campus

extension DummyBackend: ListingServiceProtocol {
    func createListing(_ draft: ListingDraft) async throws -> Listing {
        let owner = try requireCurrentUser()
        guard owner.role == .student else { throw CommunityError.studentsOnly }
        var listing = Listing(draft: draft, ownerID: owner.id, campusID: campus.id)
        listing.visibility = draft.visibility ?? .campusOnly
        listings.insert(listing, at: 0)
        countNewMatches(for: listing)
        return listing
    }

    func updateListing(_ draft: ListingDraft) async throws -> Listing {
        let index = try listingIndex(draft.listingID)
        let existing = listings[index]
        var updated = Listing(draft: draft, ownerID: existing.ownerID, campusID: existing.campusID, createdAt: existing.createdAt)
        updated.visibility = draft.visibility ?? existing.visibility
        updated.status = existing.status
        listings[index] = updated
        return updated
    }

    func myListings() async throws -> [Listing] {
        let owner = try requireCurrentUser()
        return listings.filter { $0.ownerID == owner.id }.sorted { $0.createdAt > $1.createdAt }
    }

    func uploadPhoto(_ data: Data, listingID: UUID) async throws -> String {
        let owner = try requireCurrentUser()
        let fileName = "\(UUID().uuidString.lowercased()).jpg"
        let file = URL.temporaryDirectory.appending(path: fileName)
        try data.write(to: file)
        let path = "\(owner.id.uuidString.lowercased())/\(listingID.uuidString.lowercased())/\(fileName)"
        photoURLs[path] = file
        return path
    }

    func photoURLs(for storagePaths: [String]) async throws -> [String: URL] {
        photoURLs.filter { storagePaths.contains($0.key) }
    }

    func deletePhotos(paths: [String]) async throws {
        for path in paths { photoURLs[path] = nil }
    }
}

extension DummyBackend: CampusServiceProtocol {
    func currentCampus() async throws -> Campus {
        campus
    }
}
