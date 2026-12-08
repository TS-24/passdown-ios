import Foundation
import OSLog

/// The services the running app talks to: Supabase, or in-memory dummy data for trying the UI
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

    /// One instance for the app's lifetime, so every screen sees the same dummy data.
    static let shared: AppServices = {
        let useDummyData = usesDummyData(
            infoValue: Bundle.main.object(forInfoDictionaryKey: "UseDummyData") as? String,
            launchArguments: ProcessInfo.processInfo.arguments
        )
        guard useDummyData else { return live() }
        Logger.app.notice("Using dummy data; Supabase is not contacted")
        return dummy()
    }()

    static let forceDummyDataArgument = "-dummyData"

    /// UI tests drive the real local stack (Mailpit codes, seeded users) unless they ask for dummy data.
    static func usesDummyData(infoValue: String?, launchArguments: [String]) -> Bool {
        if launchArguments.contains(forceDummyDataArgument) { return true }
        guard !launchArguments.contains(where: { $0.hasPrefix("-uiTest") }) else { return false }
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
            savedSearches: backend
        )
    }

    static func live() -> AppServices {
        let notBuilt = BackendNotBuiltService()
        return AppServices(
            auth: AuthService(),
            profile: ProfileService(),
            listing: ListingService(),
            campus: CampusService(),
            feed: notBuilt,
            publicProfiles: notBuilt,
            offers: notBuilt,
            chats: notBuilt,
            notifications: NotificationService(),
            community: notBuilt,
            safety: notBuilt,
            search: notBuilt,
            savedSearches: notBuilt
        )
    }
}
