import SwiftUI

struct CreateStepHeader: View {
    let title: LocalizedStringResource
    let subtitle: LocalizedStringResource

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(title)
                .passdownTitleStyle()
                .accessibilityAddTraits(.isHeader)
            Text(subtitle)
                .font(.passdownBody)
                .foregroundStyle(Color.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// An inline validation message under the field it belongs to.
struct FieldErrorText: View {
    let error: ListingValidationError

    var body: some View {
        Label {
            Text(error.message)
        } icon: {
            Image(systemName: "exclamationmark.circle.fill")
        }
        .font(.passdownFootnote)
        .foregroundStyle(Color.ink)
        .symbolRenderingMode(.multicolor)
    }
}

extension ListingValidationError {
    var message: LocalizedStringResource {
        switch self {
        case .missingPhoto: "Add a photo so people can see what they're getting."
        case .missingTitle: "Give your item a name."
        case .missingCategory: "Pick a category."
        case .missingPickupSpot: "Pick where people can pick it up."
        case .missingCondition: "Pick the item's condition."
        case .noOptionSelected: "Choose at least one way to get it."
        case .missingPrice: "Add a price to sell this item."
        case .priceOutOfRange: "Prices go from $1 to $10,000."
        case .missingAvailableUntil: "Choose how long it's available."
        case .availableUntilInPast: "Pick a time in the future."
        case .missingBidDeadline: "Choose when bidding closes."
        case .bidDeadlineInPast: "Bidding has to close in the future."
        case .bidDeadlineAfterAvailableUntil: "Bids must close before the item is no longer available."
        }
    }
}
