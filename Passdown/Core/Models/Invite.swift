import Foundation

/// A student's invite for someone off campus to join as a community member. A moderator still
/// approves everyone who joins.
struct Invite: Identifiable, Sendable, Equatable {
    enum Status: Sendable, Equatable {
        case waiting
        case expired
        /// Someone joined with it and waits for a moderator.
        case joined(name: String)
        case approved(name: String)
        case declined(name: String)
    }

    /// No 0, O, 1, I, or L, so a code can be read out or typed from a text without guessing.
    static let codeAlphabet = Array("ABCDEFGHJKMNPQRSTUVWXYZ23456789")
    /// 31^10 is about 50 bits: too many to guess, since anyone can look a code up.
    static let codeLength = 10
    static let lifetime: TimeInterval = 14 * 86_400
    static let monthlyLimit = 2

    let code: String
    let createdAt: Date
    let status: Status
    let shareURL: URL

    var id: String { code }
    var expiresAt: Date { createdAt + Self.lifetime }

    static func makeCode() -> String {
        String((0..<codeLength).map { _ in codeAlphabet[Int.random(in: codeAlphabet.indices)] })
    }

    /// Uppercased, without the spaces or dashes people add when they retype a code.
    static func normalizedCode(_ text: String) -> String {
        text.uppercased().filter { $0.isLetter || $0.isNumber }
    }

    static func isWellFormed(_ code: String) -> Bool {
        code.count == codeLength && code.allSatisfy(codeAlphabet.contains)
    }

    static func status(createdAt: Date, now: Date, invitee: Profile?, redeemed: Bool) -> Status {
        guard redeemed else { return now < createdAt + lifetime ? .waiting : .expired }
        let name = invitee.map { "\($0.firstName) \($0.lastInitial)." } ?? ""
        switch invitee?.verification {
        case .community: return .approved(name: name)
        case .failed: return .declined(name: name)
        default: return .joined(name: name)
        }
    }
}

/// What an invitee sees before they have an account.
struct InvitePreview: Sendable, Equatable {
    let code: String
    let inviterName: String
    let campusName: String
}

/// My invites, newest first, and how many more I can create this month.
struct InviteList: Sendable, Equatable {
    let invites: [Invite]
    let remainingThisMonth: Int
}

extension Calendar {
    /// Invite quotas reset on the 1st in UTC, matching the security rules' `request.time`.
    static let utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()
}
