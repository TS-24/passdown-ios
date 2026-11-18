import Foundation

/// Meetups, ratings, reports, and blocks, mirroring the plan's `0007_safety` rules.
extension DummyBackend: SafetyServiceProtocol {
    private static let autoConfirmDelay: Duration = .seconds(2)

    func meetupSpots() async throws -> [MeetupSpot] {
        meetupSpots
    }

    func meetup(chatID: UUID) async throws -> Meetup? {
        _ = try participantChatForSafety(chatID)
        return meetups.last { $0.chatID == chatID }
    }

    func proposeMeetup(chatID: UUID, spotID: UUID, at time: Date) async throws -> Meetup {
        let proposer = try requireCurrentUser()
        let chat = try participantChatForSafety(chatID)
        guard meetupSpots.contains(where: { $0.id == spotID }) else { throw DummyBackendError.notFound }
        guard time > .now else { throw SafetyError.meetupInPast }
        let meetup = Meetup(id: UUID(), chatID: chatID, spotID: spotID, proposedAt: time, proposedBy: proposer.id, status: .proposed)
        meetups.removeAll { $0.chatID == chatID }
        meetups.append(meetup)
        scheduleAutoConfirm(meetup, otherID: chat.participantIDs.first { $0 != proposer.id })
        return meetup
    }

    func respondToMeetup(id: UUID, confirm: Bool) async throws -> Meetup {
        let responder = try requireCurrentUser()
        guard let index = meetups.firstIndex(where: { $0.id == id }), meetups[index].proposedBy != responder.id else {
            throw DummyBackendError.notFound
        }
        _ = try participantChatForSafety(meetups[index].chatID)
        meetups[index].status = confirm ? .confirmed : .declined
        return meetups[index]
    }

    func unratedExchanges() async throws -> [OfferSummary] {
        let rater = try requireCurrentUser()
        return try offers
            .filter { isCompletedExchange($0) && isParticipant(rater.id, in: $0) }
            .filter { offer in !ratings.contains { $0.offerID == offer.id && $0.raterID == rater.id } }
            .map(offerSummary)
    }

    /// Only after Passed Down, only by a participant, about the other participant, once per party.
    func rate(offerID: UUID, stars: Int, feedback: String) async throws -> PublicProfile {
        let rater = try requireCurrentUser()
        guard let offer = offers.first(where: { $0.id == offerID }), isCompletedExchange(offer), isParticipant(rater.id, in: offer),
              let sellerID = listings.first(where: { $0.id == offer.listingID })?.ownerID else {
            throw SafetyError.ratingNotAllowed
        }
        guard Rating.starRange.contains(stars), feedback.count <= Rating.maxFeedbackLength else { throw SafetyError.invalidStars }
        guard !ratings.contains(where: { $0.offerID == offerID && $0.raterID == rater.id }) else { throw SafetyError.alreadyRated }
        let rateeID = rater.id == sellerID ? offer.bidderID : sellerID
        ratings.append(Rating(id: UUID(), offerID: offerID, raterID: rater.id, rateeID: rateeID, stars: stars, feedback: feedback, createdAt: .now))
        return try await publicProfile(userID: rateeID)
    }

    func report(_ report: ReportDraft) async throws {
        let reporter = try requireCurrentUser()
        reports.append(report)
        if report.alsoBlock {
            blocks[reporter.id, default: []].insert(report.targetUserID)
        }
    }

    /// A block in either direction hides both people from each other.
    func isBlocked(_ otherID: UUID) -> Bool {
        guard let viewerID = currentUserID else { return false }
        return isBlocked(otherID, from: viewerID)
    }

    /// A deleted account is hidden like a block, so it vanishes from everyone's feed, offers, and chats.
    func isBlocked(_ otherID: UUID, from viewerID: UUID) -> Bool {
        deletedUserIDs.contains(otherID) || blocks[viewerID]?.contains(otherID) == true || blocks[otherID]?.contains(viewerID) == true
    }

    func averageRating(for userID: UUID) -> (average: Double?, count: Int) {
        let stars = ratings.filter { $0.rateeID == userID }.map(\.stars)
        guard !stars.isEmpty else { return (nil, 0) }
        return (Double(stars.reduce(0, +)) / Double(stars.count), stars.count)
    }

    private func isCompletedExchange(_ offer: Offer) -> Bool {
        offer.status == .accepted && listings.first { $0.id == offer.listingID }?.status == .passedDown
    }

    private func isParticipant(_ userID: UUID, in offer: Offer) -> Bool {
        offer.bidderID == userID || listings.first { $0.id == offer.listingID }?.ownerID == userID
    }

    private func participantChatForSafety(_ chatID: UUID) throws -> Chat {
        let viewer = try requireCurrentUser()
        guard let chat = chats.first(where: { $0.id == chatID && $0.participantIDs.contains(viewer.id) }) else {
            throw DummyBackendError.notFound
        }
        return chat
    }

    /// The other person agrees a couple of seconds later, so the confirmed card shows on one device.
    private func scheduleAutoConfirm(_ meetup: Meetup, otherID: UUID?) {
        guard otherID != nil else { return }
        Task {
            do {
                try await Task.sleep(for: Self.autoConfirmDelay)
            } catch {
                return
            }
            self.confirmIfStillProposed(meetup.id)
        }
    }

    private func confirmIfStillProposed(_ meetupID: UUID) {
        guard let index = meetups.firstIndex(where: { $0.id == meetupID }), meetups[index].status == .proposed else { return }
        meetups[index].status = .confirmed
    }
}
