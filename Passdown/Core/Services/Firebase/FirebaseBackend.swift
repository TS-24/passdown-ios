import FirebaseAuth
import FirebaseCore
import FirebaseFirestore

enum FirebaseServiceError: LocalizedError {
    case notSignedIn, missingProfile, malformedDocument

    var errorDescription: String? {
        switch self {
        case .notSignedIn: String(localized: "Please sign in again.")
        case .missingProfile, .malformedDocument: String(localized: "Something went wrong. Please try again.")
        }
    }
}

/// The Firebase-backed services, all built from one FirebaseApp: the live project or the local emulators.
struct FirebaseBackend: Sendable {
    let auth: FirebaseAuthService
    let profile: FirebaseProfileService
    let listing: FirebaseListingService
    let campus: FirebaseCampusService
    let feed: FirebaseFeedService
    let publicProfiles: FirebasePublicProfileService
    let offers: FirebaseOfferService
    let chats: FirebaseChatService
    let safety: FirebaseSafetyService
    let search: FirebaseSearchService
    let savedSearches: FirebaseSavedSearchService
    let community: FirebaseCommunityService

    init(app: FirebaseApp) {
        let auth = Auth.auth(app: app)
        let firestore = Firestore.firestore(app: app)
        campus = FirebaseCampusService(auth: auth, firestore: firestore)
        profile = FirebaseProfileService(auth: auth, firestore: firestore, campuses: campus)
        self.auth = FirebaseAuthService(auth: auth, campuses: campus, profiles: profile)
        listing = FirebaseListingService(auth: auth, firestore: firestore)
        let blocks = FirebaseBlockList(auth: auth, firestore: firestore)
        feed = FirebaseFeedService(firestore: firestore, campuses: campus, profiles: profile, listings: listing, blocks: blocks)
        publicProfiles = FirebasePublicProfileService(firestore: firestore, campuses: campus, profiles: profile)
        offers = FirebaseOfferService(
            auth: auth, firestore: firestore, profiles: profile, listings: listing, feed: feed, publicProfiles: publicProfiles,
            blocks: blocks
        )
        chats = FirebaseChatService(auth: auth, firestore: firestore, profiles: profile, offers: offers, blocks: blocks)
        safety = FirebaseSafetyService(
            auth: auth, firestore: firestore, campuses: campus, profiles: profile, publicProfiles: publicProfiles, offers: offers,
            blocks: blocks
        )
        search = FirebaseSearchService(auth: auth, firestore: firestore, campuses: campus, feed: feed, blocks: blocks)
        savedSearches = FirebaseSavedSearchService(auth: auth, firestore: firestore, campuses: campus, blocks: blocks)
        community = FirebaseCommunityService(
            auth: auth, firestore: firestore, campuses: campus, profiles: profile, authService: self.auth
        )
    }

    /// The live project, configured from GoogleService-Info.plist.
    static func production() -> FirebaseBackend {
        FirebaseApp.configure()
        guard let app = FirebaseApp.app() else { preconditionFailure("FirebaseApp.configure() creates the default app") }
        return FirebaseBackend(app: app)
    }

    /// `demo-` projects only ever talk to emulators, so nothing here can reach production.
    static let emulatorProjectID = "demo-passdown"
    private static let emulatorHost = "127.0.0.1"
    private static let authEmulatorPort = 9099
    private static let firestoreEmulatorPort = 8080

    /// The local Auth and Firestore emulators: `firebase emulators:start --only auth,firestore --project demo-passdown`.
    static func emulators(appName: String = "emulators") -> FirebaseBackend {
        if let app = FirebaseApp.app(name: appName) { return FirebaseBackend(app: app) }
        let options = FirebaseOptions(googleAppID: "1:1:ios:1", gcmSenderID: "1")
        options.projectID = emulatorProjectID
        options.apiKey = "demo-api-key"
        FirebaseApp.configure(name: appName, options: options)
        guard let app = FirebaseApp.app(name: appName) else { preconditionFailure("FirebaseApp.configure(name:) creates the app") }
        Auth.auth(app: app).useEmulator(withHost: emulatorHost, port: authEmulatorPort)
        let firestore = Firestore.firestore(app: app)
        let settings = firestore.settings
        settings.host = "\(emulatorHost):\(firestoreEmulatorPort)"
        settings.isSSLEnabled = false
        settings.cacheSettings = MemoryCacheSettings()
        firestore.settings = settings
        return FirebaseBackend(app: app)
    }
}

extension DocumentSnapshot {
    /// Decodes an app model with its own CodingKeys, after swapping in the fields Firestore keeps
    /// elsewhere: document IDs, and app UUIDs for Firebase user IDs.
    func decoded<Model: Decodable>(as type: Model.Type, replacing replacements: [String: Any]) throws -> Model {
        guard var fields = data() else { throw FirebaseServiceError.malformedDocument }
        fields.merge(replacements) { _, replacement in replacement }
        return try Firestore.Decoder().decode(Model.self, from: fields)
    }
}
