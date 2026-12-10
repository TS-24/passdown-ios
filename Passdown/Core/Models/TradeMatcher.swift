import Foundation

/// Ranks trade-friendly listings for my item from listing data alone, never anyone's searches:
/// sellers who asked for something like it first, then listings in the same category.
enum TradeMatcher {
    static func rank<Candidate>(_ candidates: [Candidate], for item: Listing, listing: (Candidate) -> Listing) -> [(candidate: Candidate, reason: String)] {
        let itemWords = words(in: item.title).union(item.category.vocabulary)
        var askedForIt: [(candidate: Candidate, reason: String)] = []
        var sameCategory: [(candidate: Candidate, reason: String)] = []
        for candidate in candidates {
            let other = listing(candidate)
            guard other.options.contains(.trade) else { continue }
            if let interests = other.tradeInterests, !words(in: interests).isDisjoint(with: itemWords) {
                askedForIt.append((candidate, String(localized: "Seller accepts \(interests)")))
            } else if other.category == item.category {
                sameCategory.append((candidate, String(localized: "Open to trades in \(String(localized: other.category.displayName))")))
            }
        }
        return askedForIt + sameCategory
    }

    private static func words(in text: String) -> Set<String> {
        Set(text.lowercased().split { !$0.isLetter }.map(String.init))
    }
}
