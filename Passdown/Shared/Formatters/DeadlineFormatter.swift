import Foundation

/// Deadline copy, always in the campus time zone with its label ("ET"), so everyone sees the same pickup time.
struct DeadlineFormatter {
    private static let urgentWindow: TimeInterval = 24 * 3_600
    private static let secondsPerDay: TimeInterval = 86_400

    let timeZone: TimeZone
    var locale: Locale = .autoupdatingCurrent

    func isUrgent(_ deadline: Date, now: Date) -> Bool {
        let remaining = deadline.timeIntervalSince(now)
        return remaining > 0 && remaining < Self.urgentWindow
    }

    /// Detail photo pill: "Available 4 more days", "Closes soon", or "Ended".
    func availability(until deadline: Date, now: Date) -> String {
        guard deadline > now else { return String(localized: "Ended", locale: locale) }
        guard !isUrgent(deadline, now: now) else { return String(localized: "Closes soon", locale: locale) }
        let days = daysLeft(until: deadline, now: now)
        return inflected("Available ^[\(days) more day](inflect: true)")
    }

    /// The pickup deadline on cards and detail: "Pick up by May 9 at 5:00 PM ET", or "Pick up by 8:00 PM ET today".
    func pickupBy(_ deadline: Date, now: Date) -> String {
        let time = timeText(deadline)
        if calendar.isDate(deadline, inSameDayAs: now) {
            return String(localized: "Pick up by \(time) today", locale: locale)
        }
        return String(localized: "Pick up by \(dayText(deadline)) at \(time)", locale: locale)
    }

    /// Discover's live countdown, "Closes in 2:14:07", only in the last day before the deadline.
    func countdown(until deadline: Date, now: Date) -> String? {
        guard isUrgent(deadline, now: now) else { return nil }
        let clock = remaining(until: deadline, now: now).formatted(.time(pattern: .hourMinuteSecond).locale(locale))
        return String(localized: "Closes in \(clock)", locale: locale)
    }

    /// What VoiceOver reads instead of a ticking clock: "Closes in 2 hours, 14 minutes".
    func spokenCountdown(until deadline: Date, now: Date) -> String? {
        guard isUrgent(deadline, now: now) else { return nil }
        let spoken = remaining(until: deadline, now: now).formatted(.units(allowed: [.hours, .minutes], width: .wide).locale(locale))
        return String(localized: "Closes in \(spoken)", locale: locale)
    }

    /// "Bids close May 8 at 8:00 PM ET", or "Bidding closed".
    func bidsClose(_ deadline: Date, now: Date) -> String {
        guard deadline > now else { return String(localized: "Bidding closed", locale: locale) }
        return String(localized: "Bids close \(dayText(deadline)) at \(timeText(deadline))", locale: locale)
    }

    /// The second labeled time, shown only when bidding ends before pickup.
    func biddingLine(for listing: Listing, now: Date) -> String? {
        guard listing.options.contains(.bid), let bidDeadline = listing.bidDeadline, bidDeadline < listing.availableUntil else { return nil }
        return bidsClose(bidDeadline, now: now)
    }

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }

    /// Whole seconds left, so the clock ticks in steps of one.
    private func remaining(until deadline: Date, now: Date) -> Duration {
        .seconds(Int(deadline.timeIntervalSince(now).rounded(.down)))
    }

    /// A partial day counts as a whole one, so the last day reads "1 day left".
    private func daysLeft(until deadline: Date, now: Date) -> Int {
        Int((deadline.timeIntervalSince(now) / Self.secondsPerDay).rounded(.up))
    }

    /// "May 9" in the campus time zone.
    func dayText(_ date: Date) -> String {
        date.formatted(Date.FormatStyle(locale: locale, timeZone: timeZone).month(.abbreviated).day())
    }

    /// "5:00 PM ET" in the campus time zone.
    func timeText(_ date: Date) -> String {
        let time = date.formatted(Date.FormatStyle(locale: locale, timeZone: timeZone).hour(.defaultDigits(amPM: .abbreviated)).minute(.twoDigits))
        let zone = date.formatted(Date.FormatStyle(locale: locale, timeZone: timeZone).timeZone(.genericName(.short)))
        return "\(time) \(zone)"
    }

    private func inflected(_ resource: LocalizedStringResource) -> String {
        var resource = resource
        resource.locale = locale
        return String(AttributedString(localized: resource).characters)
    }
}
