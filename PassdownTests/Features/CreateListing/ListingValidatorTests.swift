import Foundation
import Testing
@testable import Passdown

private let campusTimeZone = TimeZone(identifier: "America/New_York")!

/// A wall-clock time on campus.
private func campusDate(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = campusTimeZone
    return calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
}

private let now = campusDate(2027, 5, 1, 12)

/// Jordan's mini fridge: Sell $30 + Trade + Bid, bids close May 8 8 PM, available until May 9 5 PM.
private func fridgeDraft() -> ListingDraft {
    var draft = ListingDraft()
    draft.photos = [DraftPhoto(data: Data([0xFF]))]
    draft.title = "Mini fridge, 3.1 cu ft"
    draft.category = .appliances
    draft.pickupAreaID = PreviewData.northCampus.id
    draft.condition = .good
    draft.options = [.sell, .trade, .bid]
    draft.priceDollars = 30
    draft.bidDeadline = campusDate(2027, 5, 8, 20)
    draft.availableUntil = campusDate(2027, 5, 9, 17)
    return draft
}

struct ListingValidatorTests {
    @Test func validFridgeHasNoErrors() {
        #expect(ListingValidator.validate(fridgeDraft(), now: now) == [])
    }

    @Test func sellWithoutPriceFails() {
        var draft = fridgeDraft()
        draft.priceDollars = nil

        #expect(ListingValidator.validate(draft, now: now) == [.missingPrice])
    }

    @Test func freeOnlyNeedsNoPrice() {
        var draft = fridgeDraft()
        draft.options = [.free]
        draft.priceDollars = nil
        draft.bidDeadline = nil

        #expect(ListingValidator.validate(draft, now: now) == [])
    }

    @Test func noOptionFails() {
        var draft = fridgeDraft()
        draft.options = []
        draft.priceDollars = nil
        draft.bidDeadline = nil

        #expect(ListingValidator.validate(draft, now: now) == [.noOptionSelected])
    }

    @Test func bidDeadlineMustPrecedeAvailableUntil() {
        var draft = fridgeDraft()
        draft.bidDeadline = campusDate(2027, 5, 9, 20)

        #expect(ListingValidator.validate(draft, now: now) == [.bidDeadlineAfterAvailableUntil])
    }

    @Test func bidRequiresDeadline() {
        var draft = fridgeDraft()
        draft.bidDeadline = nil

        #expect(ListingValidator.validate(draft, now: now) == [.missingBidDeadline])
    }

    @Test func bidDeadlineInPastFails() {
        var draft = fridgeDraft()
        draft.bidDeadline = campusDate(2027, 4, 30, 20)

        #expect(ListingValidator.validate(draft, now: now) == [.bidDeadlineInPast])
    }

    @Test func availableUntilInPastFails() {
        var draft = fridgeDraft()
        draft.options = [.free]
        draft.priceDollars = nil
        draft.bidDeadline = nil
        draft.availableUntil = campusDate(2027, 5, 1, 11)

        #expect(ListingValidator.validate(draft, now: now) == [.availableUntilInPast])
    }

    @Test func validatesAcrossDSTBoundary() {
        // US clocks jump from 2:00 to 3:00 AM on March 14, 2027. 1:30 EST and 3:10 EDT are only 40 minutes apart.
        let beforeJump = campusDate(2027, 3, 14, 1, 30)
        let afterJump = campusDate(2027, 3, 14, 3, 10)
        #expect(afterJump.timeIntervalSince(beforeJump) == 40 * 60)

        var draft = fridgeDraft()
        draft.bidDeadline = beforeJump
        draft.availableUntil = afterJump
        #expect(ListingValidator.validate(draft, now: campusDate(2027, 3, 1, 12)) == [])

        draft.bidDeadline = afterJump
        draft.availableUntil = campusDate(2027, 3, 14, 1, 50)
        #expect(ListingValidator.validate(draft, now: campusDate(2027, 3, 1, 12)) == [.bidDeadlineAfterAvailableUntil])
    }

    @Test(arguments: [0, 10_001])
    func priceOutsideRangeFails(price: Int) {
        var draft = fridgeDraft()
        draft.priceDollars = price

        #expect(ListingValidator.validate(draft, now: now) == [.priceOutOfRange])
    }

    @Test func emptyDraftListsEveryMissingField() {
        var draft = ListingDraft()
        draft.availableUntil = nil

        #expect(ListingValidator.validate(draft, now: now) == [
            .missingPhoto, .missingTitle, .missingCategory,
            .missingCondition, .noOptionSelected, .missingPickupSpot, .missingAvailableUntil,
        ])
    }

    /// Where and when it goes are asked together on the last step, where the list of spots is on screen.
    @Test func pickupSpotIsAskedOnTheLastStep() {
        #expect(ListingValidationError.missingPickupSpot.step == .deadlines)
    }
}
