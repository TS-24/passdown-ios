import Foundation

protocol OfferServiceProtocol: Sendable {
    func submitOffer(_ draft: OfferDraft) async throws -> OfferSummary
    /// Reserves the listing and offered items, closes the other offers, and marks offers sharing an item unavailable.
    func acceptOffer(id: UUID) async throws -> OfferSummary
    func declineOffer(id: UUID) async throws
    func withdrawOffer(id: UUID) async throws
    func withdrawListing(id: UUID) async throws
    func sentOffers() async throws -> [OfferSummary]
    func receivedOffersByListing() async throws -> [ReceivedListing]
    /// Every offer on my listings, newest first.
    func receivedOffers() async throws -> [OfferSummary]
    func offers(forListing listingID: UUID) async throws -> [OfferSummary]
    /// The seller confirms the exchange happened: closes the listing and every item in the accepted trade.
    func markPassedDown(listingID: UUID) async throws -> PassedDownResult
}
