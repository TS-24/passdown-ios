import Foundation

/// Ratings, reports, and blocks, mirroring the safety rules.
extension DummyBackend: SafetyServiceProtocol {
    func unratedExchanges() async throws -> [OfferSummary] {
        let rater = try requireCurrentUser()
        return try offers
            .filter { isCompletedExchange($0) && isParticipant(rater.id, in: $0) }
            .filter { offer in !isBlocked(offer.bidderID) && !isBlocked(listings.first { $0.id == offer.listingID }?.ownerID ?? offer.bidderID) }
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
}
