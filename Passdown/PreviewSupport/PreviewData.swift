import Foundation

enum PreviewData {
    static let campusID = UUID(uuidString: "11111111-1111-4111-8111-111111111111")!
    static let jordanID = UUID(uuidString: "33333333-3333-4333-8333-000000000001")!

    static let northCampus = CampusArea(id: UUID(uuidString: "22222222-2222-4222-8222-000000000001")!, name: "North Campus", lat: 42.3650, lng: -71.0950)
    static let westDorms = CampusArea(id: UUID(uuidString: "22222222-2222-4222-8222-000000000002")!, name: "West Dorms", lat: 42.3595, lng: -71.1010)

    static let northlake = Campus(
        id: campusID,
        name: "Northlake University",
        timeZoneIdentifier: "America/New_York",
        areas: [northCampus, westDorms]
    )

    static let ava = Profile(
        id: UUID(uuidString: "33333333-3333-4333-8333-000000000008")!,
        campusID: campusID,
        role: .student,
        firstName: "Ava",
        lastInitial: "L",
        classYear: 2026,
        verification: .student
    )

    static let jordan = Profile(
        id: jordanID,
        campusID: campusID,
        role: .student,
        firstName: "Jordan",
        lastInitial: "M",
        classYear: 2027,
        verification: .student
    )

    static let fridge = Listing(
        id: UUID(uuidString: "44444444-4444-4444-8444-000000000001")!,
        ownerID: jordanID,
        campusID: campusID,
        title: "Mini fridge, 3.1 cu ft",
        description: "Works great, kept my drinks cold all year. Freezer box included.",
        category: .appliances,
        condition: .good,
        options: [.sell, .trade, .bid],
        priceDollars: 30,
        bidDeadline: .now.addingTimeInterval(5 * 86_400),
        availableUntil: .now.addingTimeInterval(6 * 86_400),
        pickupAreaID: northCampus.id,
        visibility: .campusOnly,
        status: .active,
        createdAt: .now.addingTimeInterval(-7_200),
        photos: []
    )

    static let bins = Listing(
        id: UUID(uuidString: "44444444-4444-4444-8444-000000000002")!,
        ownerID: jordanID,
        campusID: campusID,
        title: "Stackable storage bins (3)",
        description: "Clear bins with lids.",
        category: .storage,
        condition: .likeNew,
        options: [.free],
        priceDollars: nil,
        bidDeadline: nil,
        availableUntil: .now.addingTimeInterval(20 * 3_600),
        pickupAreaID: westDorms.id,
        visibility: .campusOnly,
        status: .active,
        createdAt: .now.addingTimeInterval(-86_400),
        photos: []
    )

    static let monitor = Listing(
        id: UUID(uuidString: "44444444-4444-4444-8444-000000000003")!,
        ownerID: jordanID,
        campusID: campusID,
        title: "24\" monitor with HDMI cable",
        description: "1080p, no dead pixels. Stand adjusts for height.",
        category: .electronics,
        condition: .good,
        options: [.bid],
        priceDollars: nil,
        bidDeadline: .now.addingTimeInterval(2 * 86_400),
        availableUntil: .now.addingTimeInterval(3 * 86_400),
        pickupAreaID: northCampus.id,
        visibility: .campusOnly,
        status: .active,
        createdAt: .now.addingTimeInterval(-3 * 86_400),
        photos: []
    )

    static let desk = Listing(
        id: UUID(uuidString: "44444444-4444-4444-8444-000000000004")!,
        ownerID: jordanID,
        campusID: campusID,
        title: "IKEA desk, white",
        description: "Some scuffs on the top. You'll need to carry it down two flights.",
        category: .furniture,
        condition: .fair,
        options: [.sell, .trade],
        priceDollars: 25,
        bidDeadline: nil,
        availableUntil: .now.addingTimeInterval(4 * 86_400),
        pickupAreaID: westDorms.id,
        visibility: .campusOnly,
        status: .reserved,
        createdAt: .now.addingTimeInterval(-4 * 86_400),
        photos: []
    )

    static let rug = Listing(
        id: UUID(uuidString: "44444444-4444-4444-8444-000000000005")!,
        ownerID: jordanID,
        campusID: campusID,
        title: "Area rug, 5x7",
        description: "Grey and cream. Vacuumed and rolled up.",
        category: .decor,
        condition: .good,
        options: [.free],
        priceDollars: nil,
        bidDeadline: nil,
        availableUntil: .now.addingTimeInterval(-2 * 86_400),
        pickupAreaID: northCampus.id,
        visibility: .campusOnly,
        status: .active,
        createdAt: .now.addingTimeInterval(-10 * 86_400),
        photos: []
    )

    static let textbook = Listing(
        id: UUID(uuidString: "44444444-4444-4444-8444-000000000006")!,
        ownerID: jordanID,
        campusID: campusID,
        title: "Intro to Psychology, 12th ed.",
        description: "Highlighting in the first three chapters only.",
        category: .textbooks,
        condition: .likeNew,
        options: [.sell],
        priceDollars: 15,
        bidDeadline: nil,
        availableUntil: .now.addingTimeInterval(-6 * 86_400),
        pickupAreaID: westDorms.id,
        visibility: .campusOnly,
        status: .passedDown,
        createdAt: .now.addingTimeInterval(-14 * 86_400),
        photos: []
    )
}
