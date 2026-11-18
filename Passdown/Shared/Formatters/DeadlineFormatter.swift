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

    /// Card badge: "Closes soon", "3 days left", or "Ended".
    func badge(until deadline: Date, now: Date) -> String {
        guard deadline > now else { return String(localized: "Ended", locale: locale) }
        guard !isUrgent(deadline, now: now) else { return String(localized: "Closes soon", locale: locale) }
        let days = daysLeft(until: deadline, now: now)
        return inflected("^[\(days) day](inflect: true) left")
    }

    /// Detail photo pill: "Available 4 more days", "Closes soon", or "Ended".
    func availability(until deadline: Date, now: Date) -> String {
        guard deadline > now else { return String(localized: "Ended", locale: locale) }
        guard !isUrgent(deadline, now: now) else { return String(localized: "Closes soon", locale: locale) }
        let days = daysLeft(until: deadline, now: now)
        return inflected("Available ^[\(days) more day](inflect: true)")
    }

    /// Deadline panel title: "Pass down by May 9 at 5:00 PM ET", or "Available until 8:00 PM ET today".
    func passDownBy(_ deadline: Date, now: Date) -> String {
        let time = timeText(deadline)
        if calendar.isDate(deadline, inSameDayAs: now) {
            return String(localized: "Available until \(time) today", locale: locale)
        }
        return String(localized: "Pass down by \(dayText(deadline)) at \(time)", locale: locale)
    }

    /// "Bidding closes May 8 at 8:00 PM ET", or "Bidding closed".
    func biddingCloses(_ deadline: Date, now: Date) -> String {
        guard deadline > now else { return String(localized: "Bidding closed", locale: locale) }
        return String(localized: "Bidding closes \(dayText(deadline)) at \(timeText(deadline))", locale: locale)
    }

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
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
