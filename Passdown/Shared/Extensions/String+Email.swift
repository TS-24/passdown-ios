import Foundation

extension String {
    /// Trimmed and lowercased, the way accounts are keyed.
    var normalizedEmail: String {
        trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    /// name@domain.tld: enough to catch a typo before asking the server.
    var isPlausibleEmail: Bool {
        wholeMatch(of: /[^\s@]+@[^\s@]+\.[^\s@]{2,}/) != nil
    }
}
