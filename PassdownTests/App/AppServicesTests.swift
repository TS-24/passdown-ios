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
    ])
    func usesDummyDataWhenEnabledOrForced(infoValue: String?, launchArguments: [String], expected: Bool) {
        #expect(AppServices.usesDummyData(infoValue: infoValue, launchArguments: launchArguments) == expected)
    }

    @Test func liveServicesReportNotConnectedUntilTheBackendExists() async {
        let services = AppServices.live()

        #expect(await services.auth.currentSession() == nil)
        await #expect(throws: BackendError.notBuiltYet) { try await services.auth.sendEmailCode(to: "ava@northlake.edu") }
        await #expect(throws: BackendError.notBuiltYet) { try await services.profile.currentProfile() }
        await #expect(throws: BackendError.notBuiltYet) { try await services.listing.myListings() }
        await #expect(throws: BackendError.notBuiltYet) { try await services.campus.currentCampus() }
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
