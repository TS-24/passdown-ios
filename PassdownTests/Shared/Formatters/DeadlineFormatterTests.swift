import Foundation
import Testing
@testable import Passdown

struct DeadlineFormatterTests {
    private let campusTimeZone = TimeZone(identifier: "America/New_York")!
    private var formatter: DeadlineFormatter {
        DeadlineFormatter(timeZone: campusTimeZone, locale: Locale(identifier: "en_US"))
    }

    /// A wall-clock time on campus, independent of the device's own time zone.
    private func campusTime(month: Int, day: Int, hour: Int) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = campusTimeZone
        return calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour))!
    }

    /// Date formatting puts a narrow no-break space before AM/PM.
    private func plain(_ text: String) -> String {
        text.replacingOccurrences(of: "\u{202F}", with: " ")
    }

    @Test func under24HoursIsClosesSoon() {
        let now = campusTime(month: 5, day: 8, hour: 10)
        let deadline = now.addingTimeInterval(5 * 3_600)

        #expect(formatter.availability(until: deadline, now: now) == "Closes soon")
        #expect(formatter.isUrgent(deadline, now: now))
    }

    /// Discover's live countdown ticks for listings closing within a day.
    @Test func countdownUnderADayShowsHoursMinutesSeconds() {
        let now = campusTime(month: 5, day: 8, hour: 10)
        let deadline = now.addingTimeInterval(2 * 3_600 + 14 * 60 + 7)

        #expect(formatter.countdown(until: deadline, now: now) == "Closes in 2:14:07")
    }

    @Test func spokenCountdownSkipsSeconds() {
        let now = campusTime(month: 5, day: 8, hour: 10)
        let deadline = now.addingTimeInterval(2 * 3_600 + 14 * 60 + 7)

        #expect(formatter.spokenCountdown(until: deadline, now: now) == "Closes in 2 hours, 14 minutes")
    }

    @Test func noCountdownMoreThanADayAway() {
        let now = campusTime(month: 5, day: 8, hour: 10)

        #expect(formatter.countdown(until: now.addingTimeInterval(25 * 3_600), now: now) == nil)
    }

    @Test func noCountdownOnceEnded() {
        let now = campusTime(month: 5, day: 8, hour: 10)

        #expect(formatter.countdown(until: now.addingTimeInterval(-1), now: now) == nil)
    }

    @Test func daysRoundUpPartialDays() {
        let now = campusTime(month: 5, day: 1, hour: 10)

        #expect(formatter.availability(until: now.addingTimeInterval(2.5 * 86_400), now: now) == "Available 3 more days")
        #expect(formatter.availability(until: now.addingTimeInterval(4 * 86_400), now: now) == "Available 4 more days")
        #expect(!formatter.isUrgent(now.addingTimeInterval(2 * 86_400), now: now))
    }

    @Test func pastDeadlineHasEnded() {
        let now = campusTime(month: 5, day: 8, hour: 10)
        #expect(formatter.availability(until: now.addingTimeInterval(-60), now: now) == "Ended")
    }

    @Test func formatsInCampusTimeZone() {
        let now = campusTime(month: 5, day: 1, hour: 9)
        let deadline = campusTime(month: 5, day: 9, hour: 17)

        #expect(plain(formatter.pickupBy(deadline, now: now)) == "Pick up by May 9 at 5:00 PM ET")
    }

    @Test func sameCampusDayReadsToday() {
        let now = campusTime(month: 5, day: 9, hour: 10)
        let deadline = campusTime(month: 5, day: 9, hour: 20)

        #expect(plain(formatter.pickupBy(deadline, now: now)) == "Pick up by 8:00 PM ET today")
    }

    @Test func biddingLine() {
        let now = campusTime(month: 5, day: 1, hour: 9)

        #expect(plain(formatter.bidsClose(campusTime(month: 5, day: 8, hour: 20), now: now)) == "Bids close May 8 at 8:00 PM ET")
        #expect(formatter.bidsClose(now.addingTimeInterval(-60), now: now) == "Bidding closed")
    }

    /// Feed cards and listing detail add a second labeled time only when bidding ends before pickup.
    @Test func biddingLineOnlyWhenBidsCloseBeforePickup() {
        let now = campusTime(month: 5, day: 1, hour: 9)
        var listing = PreviewData.fridge
        listing.options = [.trade, .bid]
        listing.availableUntil = campusTime(month: 5, day: 9, hour: 17)
        listing.bidDeadline = campusTime(month: 5, day: 8, hour: 20)
        #expect(formatter.biddingLine(for: listing, now: now).map(plain) == "Bids close May 8 at 8:00 PM ET")

        listing.options = [.sell, .trade]
        listing.bidDeadline = nil
        #expect(formatter.biddingLine(for: listing, now: now) == nil)
    }
}
