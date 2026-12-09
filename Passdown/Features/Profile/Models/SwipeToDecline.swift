import CoreGraphics

/// Where an offer row on Profile's card sits while it's swiped, and whether Decline stays showing.
/// Kept apart from the view so the rules are testable and `body` only draws what this says.
struct SwipeToDecline: Equatable {
    /// How wide the revealed Decline button is, and so how far a row can slide.
    static let buttonWidth: CGFloat = 96
    /// Letting go past half the button leaves it showing; anything shorter snaps back.
    private static let revealThreshold = buttonWidth / 2

    private(set) var isRevealed = false

    private var restingOffset: CGFloat { isRevealed ? -Self.buttonWidth : 0 }

    /// The row's horizontal offset for a drag in progress. Mostly vertical drags are page scrolls, so they don't move it.
    func offset(forDrag translation: CGSize) -> CGFloat {
        guard Self.isSideways(translation) else { return restingOffset }
        return min(0, max(-Self.buttonWidth, restingOffset + translation.width))
    }

    mutating func endDrag(_ translation: CGSize) {
        guard Self.isSideways(translation) else { return }
        isRevealed = offset(forDrag: translation) < -Self.revealThreshold
    }

    mutating func close() {
        isRevealed = false
    }

    private static func isSideways(_ translation: CGSize) -> Bool {
        abs(translation.width) > abs(translation.height)
    }
}
