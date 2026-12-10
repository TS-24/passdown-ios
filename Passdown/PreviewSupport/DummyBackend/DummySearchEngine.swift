import Foundation

/// A rule-based stand-in for the plan's Claude-backed search: parse, filter, rank, explain.
enum DummySearchEngine {
    static let cheapCeiling = 30
    private static let weekDays = 7
    private static let maxReasonLength = 80
    private static let secondsPerDay: TimeInterval = 86_400

    private static let stopWords: Set<String> = [
        "a", "an", "and", "any", "anything", "at", "can", "cheap", "for", "free", "i", "in", "it", "my", "near", "of",
        "on", "or", "pick", "something", "stuff", "that", "that's", "the", "this", "to", "today", "tomorrow", "trade",
        "under", "up", "week", "with", "need", "want", "looking",
    ]

    static func parse(_ query: String, campus: Campus) -> SearchIntent {
        let text = query.lowercased()
        let words = text.split { !$0.isLetter && !$0.isNumber && $0 != "'" }.map(String.init)
        var intent = SearchIntent()

        intent.categories = Set(ListingCategory.allCases.filter { words.contains(where: $0.vocabulary.contains) })
        intent.maxPriceDollars = priceCeiling(in: text) ?? (words.contains("cheap") ? cheapCeiling : nil)
        intent.freeOnly = words.contains("free") && !words.contains("cheap") && intent.maxPriceDollars == nil
        intent.wantsTrade = words.contains("trade")
        intent.pickupAreaIDs = Set(campus.areas.filter { text.contains($0.name.lowercased()) }.map(\.id))
        intent.availableWithinDays = text.contains("this week") ? weekDays : (text.contains("today") || text.contains("tonight") ? 1 : nil)

        let areaWords = Set(campus.areas.flatMap { $0.name.lowercased().split(separator: " ").map(String.init) })
        intent.keywords = words.filter { !stopWords.contains($0) && !areaWords.contains($0) && Int($0) == nil && $0.count > 1 }
        return intent
    }

    /// Hard filters first (price, free, area), then a match on keywords, synonyms, or category.
    static func matches(_ listing: Listing, intent: SearchIntent) -> Bool {
        if intent.freeOnly && !listing.options.contains(.free) { return false }
        if let ceiling = intent.maxPriceDollars, !listing.options.contains(.free), (listing.priceDollars ?? .max) > ceiling { return false }
        if !intent.pickupAreaIDs.isEmpty && !intent.pickupAreaIDs.contains(listing.pickupAreaID) { return false }
        if intent.wantsTrade && !listing.options.contains(.trade) { return false }
        guard !intent.keywords.isEmpty || !intent.categories.isEmpty else { return true }
        return intent.categories.contains(listing.category) || keywordScore(listing, intent: intent) > 0
    }

    static func score(_ listing: Listing, intent: SearchIntent) -> Int {
        keywordScore(listing, intent: intent) * 2
            + (intent.categories.contains(listing.category) ? 2 : 0)
            + (intent.pickupAreaIDs.contains(listing.pickupAreaID) ? 1 : 0)
    }

    /// "$20 · North Campus · pickup this week", at most 80 characters.
    static func reason(for listing: Listing, intent: SearchIntent, campus: Campus, now: Date) -> String {
        var parts: [String] = []
        if listing.options.contains(.free) {
            parts.append(String(localized: "Free"))
        } else if let price = listing.priceDollars {
            parts.append(price.formatted(.dollars))
        }
        if let area = campus.area(withID: listing.pickupAreaID) { parts.append(area.name) }
        let daysLeft = listing.availableUntil.timeIntervalSince(now) / secondsPerDay
        if daysLeft <= Double(weekDays) { parts.append(String(localized: "pickup this week")) }
        if listing.options.contains(.trade) { parts.append(String(localized: "accepts trades")) }
        var reason = parts.joined(separator: " · ")
        while reason.count > maxReasonLength, parts.count > 1 {
            parts.removeLast()
            reason = parts.joined(separator: " · ")
        }
        return reason
    }

    private static func keywordScore(_ listing: Listing, intent: SearchIntent) -> Int {
        let haystack = "\(listing.title) \(listing.description)".lowercased()
        return intent.keywords.filter { haystack.contains($0) }.count
    }

    private static func priceCeiling(in text: String) -> Int? {
        guard let match = text.firstMatch(of: /(?:under|below|less than|max)\s*\$?(\d+)/), let dollars = Int(match.1) else { return nil }
        return dollars
    }
}
