import Foundation

/// Canned offers for previews and unit tests that don't need the whole dummy backend.
actor MockOfferService: OfferServiceProtocol {
    private(set) var passedDownIDs: [UUID] = []
    private let sent: [OfferSummary]
    private let received: [ReceivedListing]

    init(sent: [OfferSummary] = [], received: [ReceivedListing] = []) {
        self.sent = sent
        self.received = received
    }

    func submitOffer(_ draft: OfferDraft) async throws -> OfferSummary { throw OfferError.invalid([]) }
    func acceptOffer(id: UUID) async throws -> OfferSummary { throw OfferError.itemUnavailable }
    func declineOffer(id: UUID) async throws {}
    func withdrawOffer(id: UUID) async throws {}
    func withdrawListing(id: UUID) async throws {}
    func sentOffers() async throws -> [OfferSummary] { sent }
    func receivedOffersByListing() async throws -> [ReceivedListing] { received }
    func receivedOffers() async throws -> [OfferSummary] { [] }
    func offers(forListing listingID: UUID) async throws -> [OfferSummary] { [] }

    func markPassedDown(listingID: UUID) async throws -> PassedDownResult {
        passedDownIDs.append(listingID)
        return PassedDownResult(closedTitles: [], exchangeCount: passedDownIDs.count)
    }
}
