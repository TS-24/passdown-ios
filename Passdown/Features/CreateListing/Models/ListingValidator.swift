import Foundation

enum ListingValidationError: Error, Equatable, Hashable {
    case missingPhoto
    case missingTitle, missingCategory, missingPickupSpot
    case missingCondition
    case noOptionSelected, missingPrice, priceOutOfRange
    case missingAvailableUntil, availableUntilInPast
    case missingBidDeadline, bidDeadlineInPast, bidDeadlineAfterAvailableUntil
}

/// The client mirror of the listing CHECK constraints, so mistakes show before publishing.
enum ListingValidator {
    static let priceRange = 1...10_000
    static let maxTitleLength = 80
    static let maxDescriptionLength = 1_000

    /// Every problem with the draft, in step order. Dates compare as absolute instants, so
    /// time zones and DST changes can't reorder deadlines.
    static func validate(_ draft: ListingDraft, now: Date) -> [ListingValidationError] {
        var errors: [ListingValidationError] = []
        if !draft.hasPhoto { errors.append(.missingPhoto) }
        if draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { errors.append(.missingTitle) }
        if draft.category == nil { errors.append(.missingCategory) }
        if draft.pickupAreaID == nil { errors.append(.missingPickupSpot) }
        if draft.condition == nil { errors.append(.missingCondition) }
        errors += optionErrors(draft)
        errors += deadlineErrors(draft, now: now)
        return errors
    }

    private static func optionErrors(_ draft: ListingDraft) -> [ListingValidationError] {
        guard !draft.options.isEmpty else { return [.noOptionSelected] }
        guard draft.options.contains(.sell) else { return [] }
        guard let price = draft.priceDollars else { return [.missingPrice] }
        return priceRange.contains(price) ? [] : [.priceOutOfRange]
    }

    private static func deadlineErrors(_ draft: ListingDraft, now: Date) -> [ListingValidationError] {
        var errors: [ListingValidationError] = []
        if let availableUntil = draft.availableUntil {
            if availableUntil <= now { errors.append(.availableUntilInPast) }
        } else {
            errors.append(.missingAvailableUntil)
        }
        guard draft.options.contains(.bid) else { return errors }
        guard let bidDeadline = draft.bidDeadline else { return errors + [.missingBidDeadline] }
        if bidDeadline <= now {
            errors.append(.bidDeadlineInPast)
        } else if let availableUntil = draft.availableUntil, bidDeadline >= availableUntil {
            errors.append(.bidDeadlineAfterAvailableUntil)
        }
        return errors
    }
}

extension ListingValidationError {
    /// The create step that owns (and shows) this error.
    var step: CreateListingStep {
        switch self {
        case .missingPhoto: .photo
        case .missingTitle, .missingCategory, .missingPickupSpot: .item
        case .missingCondition: .details
        case .noOptionSelected, .missingPrice, .priceOutOfRange: .options
        case .missingAvailableUntil, .availableUntilInPast, .missingBidDeadline, .bidDeadlineInPast, .bidDeadlineAfterAvailableUntil: .deadlines
        }
    }
}
