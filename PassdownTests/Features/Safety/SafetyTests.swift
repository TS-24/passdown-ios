import Foundation
import Testing
@testable import Passdown

@MainActor
struct MeetupPlannerViewModelTests {
    private let campusTimeZone = TimeZone(identifier: "America/New_York")!

    private func campusTime(day: Int, hour: Int) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = campusTimeZone
        return calendar.date(from: DateComponents(year: 2026, month: 11, day: day, hour: hour))!
    }

    private func makeViewModel(now: Date) async throws -> MeetupPlannerViewModel {
        let backend = DummyBackend()
        let chat = try await backend.chat(id: DummySeed.Chats.deskChatID)
        let viewModel = MeetupPlannerViewModel(chat: chat, campusTimeZone: campusTimeZone, safetyService: backend, now: { now })
        await viewModel.load()
        return viewModel
    }

    @Test func proposalRequiresSpotAndFutureTime() async throws {
        let now = campusTime(day: 17, hour: 10)
        let viewModel = try await makeViewModel(now: now)
        viewModel.selectedSpotID = nil
        viewModel.time = now.addingTimeInterval(3_600)
        #expect(!viewModel.canPropose)

        viewModel.selectedSpotID = DummySeed.Safety.studentUnionLobbyID
        viewModel.time = now.addingTimeInterval(-60)
        #expect(!viewModel.canPropose)

        viewModel.time = now.addingTimeInterval(3_600)
        #expect(viewModel.canPropose)
    }

    @Test func shareTextContainsOnlyPlaceTimeFirstName() async throws {
        let viewModel = try await makeViewModel(now: campusTime(day: 17, hour: 10))
        viewModel.selectedSpotID = DummySeed.Safety.studentUnionLobbyID
        viewModel.time = campusTime(day: 18, hour: 15)

        let text = viewModel.shareText.replacingOccurrences(of: "\u{202F}", with: " ")

        #expect(text == "Meeting Chris at Student Union lobby, Nov 18 at 3:00 PM ET.")
        #expect(!text.contains("Chris P"))
    }
}

@MainActor
struct RatingViewModelTests {
    @Test func starsRequiredFeedbackOptional() async throws {
        let backend = DummyBackend()
        let exchange = try #require(try await backend.unratedExchanges().first)
        let viewModel = RatingViewModel(exchange: exchange, ratee: exchange.bidder, safetyService: backend)
        #expect(!viewModel.canPublish)

        viewModel.stars = 5
        #expect(viewModel.canPublish)
        viewModel.feedback = String(repeating: "a", count: Rating.maxFeedbackLength + 1)
        #expect(!viewModel.canPublish)

        viewModel.feedback = "On time and friendly."
        await viewModel.publish()
        #expect(viewModel.updatedProfile?.rating == 5)
    }
}

@MainActor
struct ReportViewModelTests {
    @Test func blockIsTheDefaultAction() async throws {
        let backend = DummyBackend()
        let viewModel = ReportViewModel(target: UserSummary(DummySeed.Cast.marcus), safetyService: backend)
        #expect(!viewModel.canSend)

        viewModel.reason = .suspectedScam
        await viewModel.sendAndBlock()

        #expect(viewModel.sentReport?.alsoBlock == true)
        #expect(await backend.blocks[PreviewData.jordan.id]?.contains(DummySeed.Cast.marcus.id) == true)
    }

    @Test func reportWithoutBlockingFilesOnlyTheReport() async throws {
        let backend = DummyBackend()
        let viewModel = ReportViewModel(target: UserSummary(DummySeed.Cast.marcus), safetyService: backend)
        viewModel.reason = .misleadingListing

        await viewModel.sendWithoutBlocking()

        #expect(await backend.reports.count == 1)
        #expect(await backend.blocks[PreviewData.jordan.id] == nil)
    }
}

/// The dummy backend's copy of the plan's safety rules.
struct DummyBackendSafetyTests {
    private func signIn(_ backend: DummyBackend, as name: String) async throws {
        _ = try await backend.signIn(email: "\(name)@\(DummySeed.campusDomain)", password: "password")
    }

    @Test func ratingOnlyAfterPassedDown() async throws {
        let backend = DummyBackend()
        await #expect(throws: SafetyError.ratingNotAllowed) {
            try await backend.rate(offerID: DummySeed.Offers.chrisBuysDesk, stars: 5, feedback: "")
        }
    }

    @Test func ratingOnlyParticipants() async throws {
        let backend = DummyBackend()
        try await signIn(backend, as: "ella")
        await #expect(throws: SafetyError.ratingNotAllowed) {
            try await backend.rate(offerID: DummySeed.Offers.noahBuysTextbook, stars: 5, feedback: "")
        }
    }

    @Test func ratingOncePerPartyAndShowsOnProfile() async throws {
        let backend = DummyBackend()

        let noah = try await backend.rate(offerID: DummySeed.Offers.noahBuysTextbook, stars: 4, feedback: "On time and friendly.")

        #expect(noah.rating == 4)
        #expect(try await backend.unratedExchanges().isEmpty)
        await #expect(throws: SafetyError.alreadyRated) {
            try await backend.rate(offerID: DummySeed.Offers.noahBuysTextbook, stars: 5, feedback: "")
        }
    }

    @Test func blockHidesEverywhere() async throws {
        let backend = DummyBackend()
        let marcus = DummySeed.Cast.marcus
        try await backend.report(ReportDraft(targetUserID: marcus.id, reason: .suspectedScam, alsoBlock: true))

        let feedSellers = try await backend.feed(FeedRequest(limit: 100)).items.map(\.seller.id)
        let fridgeBidders = try await backend.offers(forListing: PreviewData.fridge.id).map(\.bidder.id)
        let chatPeople = try await backend.chats().map(\.otherPerson.id)

        #expect(!feedSellers.contains(marcus.id))
        #expect(!fridgeBidders.contains(marcus.id))
        #expect(!chatPeople.contains(marcus.id))
        await #expect(throws: DummyBackendError.notFound) {
            try await backend.listing(id: DummySeed.Listings.lampID)
        }
    }

    @Test func blockedCannotSendMessage() async throws {
        let backend = DummyBackend()
        try await backend.report(ReportDraft(targetUserID: DummySeed.Cast.marcus.id, reason: .harassment, alsoBlock: true))
        try await signIn(backend, as: "marcus")

        await #expect(throws: SafetyError.blocked) {
            try await backend.send("Hey", chatID: DummySeed.Chats.fanChatID)
        }
    }

    @Test func reportInsertAnyUser() async throws {
        let backend = DummyBackend()
        try await signIn(backend, as: "ella")

        try await backend.report(ReportDraft(targetUserID: DummySeed.Cast.noah.id, reason: .somethingElse, details: "Rude", alsoBlock: false))

        #expect(await backend.reports.count == 1)
    }

    @Test func otherPartyConfirmsMeetup() async throws {
        let backend = DummyBackend()
        let proposed = try await backend.proposeMeetup(chatID: DummySeed.Chats.deskChatID, spotID: DummySeed.Safety.studentUnionLobbyID, at: .now.addingTimeInterval(3_600))
        #expect(proposed.status == .proposed)

        try await signIn(backend, as: "chris")
        let confirmed = try await backend.respondToMeetup(id: proposed.id, confirm: true)

        #expect(confirmed.status == .confirmed)
        #expect(try await backend.meetup(chatID: DummySeed.Chats.deskChatID)?.status == .confirmed)
    }
}

@MainActor
struct ProfileViewModelTests {
    @Test func loadsStatsAndExchangesToRate() async throws {
        let backend = DummyBackend()
        let viewModel = ProfileViewModel(user: UserSummary(PreviewData.jordan), profileService: backend, safetyService: backend, savedSearchService: backend, offerService: backend)

        await viewModel.load()

        #expect(viewModel.profile?.rating == 5)
        #expect(viewModel.exchangesToRate.map(\.id) == [DummySeed.Offers.noahBuysTextbook])
        let exchange = try #require(viewModel.exchangesToRate.first)
        #expect(viewModel.ratee(for: exchange).firstName == "Noah")
    }

    /// Live mode has profiles before it has ratings, so the stats can't wait on exchanges to rate.
    @Test func statsLoadWhenExchangesToRateFail() async {
        let backend = DummyBackend()
        let viewModel = ProfileViewModel(user: UserSummary(PreviewData.jordan), profileService: backend, safetyService: BackendNotBuiltService(), savedSearchService: backend, offerService: backend)

        await viewModel.load()

        #expect(viewModel.profile?.rating == 5)
        #expect(viewModel.exchangesToRate.isEmpty)
        #expect(viewModel.didFail == false)
    }
}
