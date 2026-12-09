import CoreGraphics
import Testing
@testable import Passdown

/// The rules behind swiping an offer on Profile's card to reveal Decline.
struct SwipeToDeclineTests {
    private let buttonWidth = SwipeToDecline.buttonWidth

    @Test func dragLeftPastHalfTheButtonRevealsDecline() {
        var swipe = SwipeToDecline()

        swipe.endDrag(CGSize(width: -(buttonWidth / 2 + 1), height: 0))

        #expect(swipe.isRevealed)
        #expect(swipe.offset(forDrag: .zero) == -buttonWidth)
    }

    @Test func shortDragSnapsBack() {
        var swipe = SwipeToDecline()

        swipe.endDrag(CGSize(width: -(buttonWidth / 2 - 1), height: 0))

        #expect(!swipe.isRevealed)
        #expect(swipe.offset(forDrag: .zero) == 0)
    }

    /// Scrolling the page must not slide rows sideways.
    @Test func mostlyVerticalDragIsIgnored() {
        var swipe = SwipeToDecline()
        let scroll = CGSize(width: -80, height: 200)

        #expect(swipe.offset(forDrag: scroll) == 0)
        swipe.endDrag(scroll)
        #expect(!swipe.isRevealed)
    }

    @Test func rowStopsAtTheButtonsWidth() {
        let swipe = SwipeToDecline()

        #expect(swipe.offset(forDrag: CGSize(width: -300, height: 0)) == -buttonWidth)
    }

    @Test func closedRowDoesNotMoveRight() {
        let swipe = SwipeToDecline()

        #expect(swipe.offset(forDrag: CGSize(width: 50, height: 0)) == 0)
    }

    @Test func dragRightClosesARevealedRow() {
        var swipe = SwipeToDecline()
        swipe.endDrag(CGSize(width: -buttonWidth, height: 0))

        swipe.endDrag(CGSize(width: buttonWidth / 2 + 1, height: 0))

        #expect(!swipe.isRevealed)
    }

    @Test func closeHidesDecline() {
        var swipe = SwipeToDecline()
        swipe.endDrag(CGSize(width: -buttonWidth, height: 0))

        swipe.close()

        #expect(!swipe.isRevealed)
    }
}
