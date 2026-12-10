import Foundation
import Testing
@testable import Passdown

@MainActor
struct AppServicesTests {
    @Test(arguments: [
        (infoValue: "YES" as String?, launchArguments: [String](), expected: true),
        (infoValue: nil, launchArguments: [], expected: false),
        (infoValue: "", launchArguments: [], expected: false),
        (infoValue: "NO", launchArguments: [], expected: false),
        (infoValue: "YES", launchArguments: ["-uiTestSignedOut"], expected: true),
        (infoValue: "NO", launchArguments: ["-uiTestSignedOut"], expected: false),
        (infoValue: "NO", launchArguments: ["-dummyData"], expected: true),
        (infoValue: "YES", launchArguments: ["-dummyData", "-uiTestDiscardDrafts"], expected: true),
        (infoValue: "YES", launchArguments: ["-firebaseEmulators"], expected: false),
        (infoValue: "NO", launchArguments: ["-dummyData", "-firebaseEmulators"], expected: true),
    ])
    func usesDummyDataWhenEnabledOrForced(infoValue: String?, launchArguments: [String], expected: Bool) {
        #expect(AppServices.usesDummyData(infoValue: infoValue, launchArguments: launchArguments) == expected)
    }

    /// Building the services makes no network calls, so this needs no emulator.
    @Test func liveUsesFirebaseServices() {
        let services = AppServices.live(firebase: .emulators(appName: "app-services-tests"))

        #expect(services.auth is FirebaseAuthService)
        #expect(services.profile is FirebaseProfileService)
        #expect(services.listing is FirebaseListingService)
        #expect(services.campus is FirebaseCampusService)
        #expect(services.feed is FirebaseFeedService)
        #expect(services.publicProfiles is FirebasePublicProfileService)
        #expect(services.offers is FirebaseOfferService)
        #expect(services.chats is FirebaseChatService)
        #expect(services.safety is FirebaseSafetyService)
        #expect(services.search is FirebaseSearchService)
        #expect(services.savedSearches is FirebaseSavedSearchService)
        #expect(services.community is FirebaseCommunityService)
    }

    @Test func aiSearchShowsOnlyOnDummyData() {
        #expect(AppServices.dummy().isAISearchAvailable)
        #expect(!AppServices.live(firebase: .emulators(appName: "app-services-tests")).isAISearchAvailable)
    }

    @Test func dummySessionStartsSignedIn() async {
        let services = AppServices.dummy()
        let session = SessionViewModel(authService: services.auth, profileService: services.profile)

        await session.restore()

        #expect(session.state == .signedIn(PreviewData.jordan))
    }

    @Test func dummyListingsCoverEveryRowState() async throws {
        let listings = try await AppServices.dummy().listing.myListings()
        let statuses = Set(listings.map(\.status))

        #expect(statuses.isSuperset(of: [.active, .reserved, .passedDown]))
        #expect(listings.contains { $0.status == .active && $0.isExpired(now: .now) })
        #expect(listings.contains { $0.status == .active && !$0.isExpired(now: .now) })
    }
}

/// iOS ends the app the moment it opens the camera without saying why it needs it.
struct InfoPlistTests {
    @Test func explainsTheCamera() throws {
        let reason = try #require(Bundle.main.object(forInfoDictionaryKey: "NSCameraUsageDescription") as? String)
        #expect(!reason.isEmpty)
    }
}

