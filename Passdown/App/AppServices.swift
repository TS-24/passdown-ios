import Foundation
import OSLog

/// The services the running app talks to: Firebase, or in-memory dummy data for trying the UI
/// without a backend (`USE_DUMMY_DATA = YES` in Config/Debug.xcconfig).
struct AppServices: Sendable {
    let auth: any AuthServiceProtocol
    let profile: any ProfileServiceProtocol
    let listing: any ListingServiceProtocol
    let campus: any CampusServiceProtocol
    let feed: any FeedServiceProtocol
    let publicProfiles: any PublicProfileServiceProtocol
    let offers: any OfferServiceProtocol
    let chats: any ChatServiceProtocol
    let notifications: any NotificationServiceProtocol
    let community: any CommunityServiceProtocol
    let safety: any SafetyServiceProtocol
    let search: any SearchServiceProtocol
    let savedSearches: any SavedSearchServiceProtocol
    /// AI search needs a server to hold the model's API key, which the free Firebase plan doesn't have.
    let isAISearchAvailable: Bool

    /// One instance for the app's lifetime, so every screen sees the same dummy data.
    static let shared: AppServices = {
        let launchArguments = ProcessInfo.processInfo.arguments
        let useDummyData = usesDummyData(
            infoValue: Bundle.main.object(forInfoDictionaryKey: "UseDummyData") as? String,
            launchArguments: launchArguments
        )
        guard useDummyData else { return live(firebase: firebaseBackend(launchArguments: launchArguments)) }
        Logger.app.notice("Using dummy data; Firebase is not contacted")
        return dummy()
    }()

    static let forceDummyDataArgument = "-dummyData"
    /// Debug builds only: live mode against `firebase emulators:start` instead of the real project.
    static let firebaseEmulatorsArgument = "-firebaseEmulators"

    static func usesDummyData(infoValue: String?, launchArguments: [String]) -> Bool {
        if launchArguments.contains(forceDummyDataArgument) { return true }
        #if DEBUG
        // Asking for the emulators means live mode, so demos don't need the xcconfig changed.
        if launchArguments.contains(firebaseEmulatorsArgument) { return false }
        #endif
        return infoValue == "YES"
    }

    static func dummy() -> AppServices {
        let backend = DummyBackend()
        return AppServices(
            auth: backend,
            profile: backend,
            listing: backend,
            campus: backend,
            feed: backend,
            publicProfiles: backend,
            offers: backend,
            chats: backend,
            notifications: NotificationService(),
            community: backend,
            safety: backend,
            search: backend,
            savedSearches: backend,
            isAISearchAvailable: true
        )
    }

    static func live(firebase: FirebaseBackend) -> AppServices {
        let notBuilt = BackendNotBuiltService()
        return AppServices(
            auth: firebase.auth,
            profile: firebase.profile,
            listing: firebase.listing,
            campus: firebase.campus,
            feed: firebase.feed,
            publicProfiles: firebase.publicProfiles,
            offers: firebase.offers,
            chats: firebase.chats,
            notifications: NotificationService(),
            community: notBuilt,
            safety: notBuilt,
            search: notBuilt,
            savedSearches: notBuilt,
            isAISearchAvailable: false
        )
    }

    /// Only live mode reads GoogleService-Info.plist, so dummy mode and tests run without it.
    private static func firebaseBackend(launchArguments: [String]) -> FirebaseBackend {
        #if DEBUG
        if launchArguments.contains(firebaseEmulatorsArgument) {
            Logger.app.notice("Using the local Firebase emulators")
            return .emulators()
        }
        #endif
        return .production()
    }
}
