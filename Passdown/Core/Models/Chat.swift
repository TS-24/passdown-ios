import Foundation

/// One chat per accepted offer, between the seller and the bidder.
struct Chat: Codable, Identifiable, Sendable, Hashable {
    let id: UUID
    let offerID: UUID
    let listingID: UUID
    let participantIDs: [UUID]
    /// Set when the exchange is marked Passed Down: the chat stays readable but closes a week later.
    var readOnlyAfter: Date?

    enum CodingKeys: String, CodingKey {
        case id
        case offerID = "offer_id"
        case listingID = "listing_id"
        case participantIDs = "participant_ids"
        case readOnlyAfter = "read_only_after"
    }

    func isReadOnly(now: Date) -> Bool {
        readOnlyAfter.map { now >= $0 } ?? false
    }
}

struct Message: Codable, Identifiable, Sendable, Hashable {
    static let maxLength = 2_000

    let id: UUID
    let chatID: UUID
    let senderID: UUID
    let body: String
    let createdAt: Date

    enum CodingKeys: String, CodingKey {
        case id
        case chatID = "chat_id"
        case senderID = "sender_id"
        case body
        case createdAt = "created_at"
    }
}

/// A chat with what its row and header show: the accepted offer and the other person.
struct ChatSummary: Identifiable, Sendable, Hashable {
    let chat: Chat
    let offer: OfferSummary
    let otherPerson: UserSummary
    var lastMessage: Message?

    var id: UUID { chat.id }
}

/// What Mark Passed Down reports back for the result screen.
struct PassedDownResult: Equatable, Sendable, Identifiable {
    let closedTitles: [String]
    let exchangeCount: Int

    var id: [String] { closedTitles }
}

enum ChatError: LocalizedError {
    case readOnly, emptyMessage, tooLong

    var errorDescription: String? {
        switch self {
        case .readOnly: String(localized: "This chat is closed now that the exchange is done.")
        case .emptyMessage: String(localized: "Type a message first.")
        case .tooLong: String(localized: "Messages can be up to 2,000 characters.")
        }
    }
}
