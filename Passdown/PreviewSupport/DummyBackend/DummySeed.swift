import Foundation

/// The cast and story dummy-data mode starts from. You're Jordan; everyone else is on the same campus.
struct DummySeed {
    static let campusDomain = "northlake.edu"

    let campus: Campus
    let profiles: [Profile]
    let emails: [String: UUID]
    let invites: [DummyInvite]
    let listings: [Listing]
    let photoURLs: [String: URL]
    let offers: [Offer]
    let chats: [Chat]
    let messages: [Message]
    let ratings: [Rating]
    let priorExchangeCounts: [UUID: Int]
    let savedSearches: [SavedSearch]
    let signedInUserID: UUID?

    static func make(now: Date = .now) -> DummySeed {
        DummySeed(
            campus: campus,
            profiles: Cast.all,
            emails: Dictionary(uniqueKeysWithValues: Cast.students.map { ("\($0.firstName.lowercased())@\(campusDomain)", $0.id) })
                .merging([Cast.lindaEmail: Cast.linda.id]) { campus, _ in campus },
            invites: [DummyInvite(code: Invites.open, inviterID: Cast.jordan.id, campusID: PreviewData.campusID, createdAt: now - 86_400)],
            listings: Listings.make(now: now),
            photoURLs: Photos.urlsByPath,
            offers: Offers.make(now: now),
            chats: Chats.make(now: now),
            messages: Chats.messages(now: now),
            ratings: Safety.ratings(now: now),
            priorExchangeCounts: Safety.priorExchangeCounts,
            savedSearches: [
                SavedSearch(
                    id: uuid("88888888-8888-4888-8888-000000000001"), userID: Cast.jordan.id, query: "",
                    filters: FeedFilters(category: .furniture, maxPrice: 20), newMatchCount: 3, createdAt: now - 4 * 86_400, lastCheckedAt: now - 86_400
                ),
                SavedSearch(
                    id: uuid("88888888-8888-4888-8888-000000000002"), userID: Cast.jordan.id, query: "mini fridge",
                    filters: FeedFilters(), newMatchCount: 0, createdAt: now - 2 * 86_400, lastCheckedAt: now - 86_400
                ),
            ],
            signedInUserID: PreviewData.jordan.id
        )
    }

    static let eastQuad = CampusArea(id: uuid("22222222-2222-4222-8222-000000000003"), name: "East Quad", lat: 42.3600, lng: -71.0880)
    static let studentUnion = CampusArea(id: uuid("22222222-2222-4222-8222-000000000004"), name: "Student Union", lat: 42.3590, lng: -71.0940)

    static let campus = Campus(
        id: PreviewData.campusID,
        name: PreviewData.northlake.name,
        timeZoneIdentifier: PreviewData.northlake.timeZoneIdentifier,
        areas: [PreviewData.northCampus, PreviewData.westDorms, eastQuad, studentUnion]
    )

    fileprivate static func uuid(_ string: String) -> UUID {
        guard let id = UUID(uuidString: string) else { preconditionFailure("Bad seed UUID \(string)") }
        return id
    }
}

// MARK: - People

extension DummySeed {
    enum Cast {
        static let jordan = PreviewData.jordan
        static let ava = PreviewData.ava
        static let marcus = student(2, "Marcus", "T", 2028)
        static let sam = student(3, "Sam", "R", 2026)
        static let chris = student(4, "Chris", "P", 2027)
        static let priya = student(5, "Priya", "S", 2029)
        static let noah = student(6, "Noah", "K", 2028)
        static let ella = student(7, "Ella", "W", 2026)

        static let students = [jordan, marcus, sam, chris, priya, noah, ella, ava]
        static let all = students + [linda]

        /// An approved community member, invited by Jordan.
        static let linda = Profile(
            id: uuid("33333333-3333-4333-8333-000000000009"),
            campusID: PreviewData.campusID,
            role: .community,
            firstName: "Linda",
            lastInitial: "R",
            classYear: nil,
            verification: .community
        )
        static let lindaEmail = "linda@example.com"

        private static func student(_ number: Int, _ firstName: String, _ lastInitial: String, _ classYear: Int) -> Profile {
            Profile(
                id: uuid(String(format: "33333333-3333-4333-8333-%012d", number)),
                campusID: PreviewData.campusID,
                role: .student,
                firstName: firstName,
                lastInitial: lastInitial,
                classYear: classYear,
                verification: .student
            )
        }
    }
}

// MARK: - Photos

extension DummySeed {
    /// The Figma prototype's Unsplash photos. Offline, listings fall back to their category icon.
    enum Photos {
        static let fridge = "seed/fridge.jpg"
        static let lamp = "seed/lamp.jpg"
        static let bins = "seed/bins.jpg"
        static let chair = "seed/chair.jpg"
        static let room = "seed/room.jpg"

        static let urlsByPath: [String: URL] = [
            fridge: "https://images.unsplash.com/photo-1504390747618-f9ea2a96c487?crop=entropy&cs=tinysrgb&fit=crop&fm=jpg&q=85&w=900",
            lamp: "https://images.unsplash.com/photo-1555930112-0159bcdc3fe5?crop=entropy&cs=tinysrgb&fit=crop&fm=jpg&q=85&w=700",
            bins: "https://images.unsplash.com/photo-1758523671087-b256bbbca475?crop=entropy&cs=tinysrgb&fit=crop&fm=jpg&q=85&w=700",
            chair: "https://images.unsplash.com/photo-1674162406360-df5ec5eb97e4?crop=entropy&cs=tinysrgb&fit=crop&fm=jpg&q=85&w=700",
            room: "https://images.unsplash.com/photo-1506664453913-f326aa81f54d?crop=entropy&cs=tinysrgb&fit=crop&fm=jpg&q=85&w=700",
        ].compactMapValues(URL.init(string:))
    }
}

// MARK: - Listings

extension DummySeed {
    enum Listings {
        static let binsID = uuid("44444444-4444-4444-8444-000000000010")
        static let chairID = uuid("44444444-4444-4444-8444-000000000011")
        static let lampID = uuid("44444444-4444-4444-8444-000000000012")
        static let ottomanID = uuid("44444444-4444-4444-8444-000000000013")
        static let rugID = uuid("44444444-4444-4444-8444-000000000014")
        static let smallFridgeID = uuid("44444444-4444-4444-8444-000000000015")
        static let bookshelfID = uuid("44444444-4444-4444-8444-000000000016")
        static let textbookID = uuid("44444444-4444-4444-8444-000000000017")
        static let fanID = uuid("44444444-4444-4444-8444-000000000018")
        static let caddyID = uuid("44444444-4444-4444-8444-000000000019")
        static let topperID = uuid("44444444-4444-4444-8444-000000000020")
        static let microwaveID = uuid("44444444-4444-4444-8444-000000000021")
        static let floorLampID = uuid("44444444-4444-4444-8444-000000000022")
        static let cushionID = uuid("44444444-4444-4444-8444-000000000023")

        static func make(now: Date) -> [Listing] {
            jordans() + others(now: now).map { listing in
                var listing = listing
                if sharedWithCommunity.contains(listing.id) { listing.visibility = .campusPlusCommunity }
                listing.tradeInterests = tradeInterests[listing.id]
                return listing
            }
        }

        /// Jordan's own listings: one of each row state My listings can show.
        private static func jordans() -> [Listing] {
            var fridge = PreviewData.fridge
            fridge.photos = [ListingPhoto(storagePath: Photos.fridge, position: 0)]
            var monitor = PreviewData.monitor
            monitor.visibility = .campusPlusCommunity
            return [fridge, monitor, PreviewData.desk, PreviewData.rug, PreviewData.textbook]
        }

        /// Listings their students opened to verified community members.
        static let sharedWithCommunity: Set<UUID> = [binsID, chairID, smallFridgeID]

        /// What some sellers said they'd take in trade, for trade matches.
        static let tradeInterests: [UUID: String] = [
            bookshelfID: "desk items and lighting",
            lampID: "a mini fridge or small furniture",
            ottomanID: "kitchen stuff or a lamp",
            smallFridgeID: "textbooks",
            rugID: "storage bins",
        ]

        private static func others(now: Date) -> [Listing] {
            let hour: TimeInterval = 3_600
            let day: TimeInterval = 86_400
            return [
                listing(binsID, Cast.chris, "Set of 3 storage bins", "Three stackable bins. Need them gone before checkout tonight.",
                        .storage, .good, [.free], area: PreviewData.westDorms, until: now + 6 * hour, created: now - 0.75 * hour, photos: [Photos.bins]),
                listing(chairID, Cast.ella, "Rolling desk chair", "Comfortable and rolls smoothly. Pickup by noon Saturday.",
                        .furniture, .good, [.sell], price: 15, area: eastQuad, until: now + 2 * day, created: now - 3 * hour, photos: [Photos.chair, Photos.room]),
                listing(lampID, Cast.marcus, "Adjustable desk lamp", "Warm LED, three brightness levels. Clamp or stand base.",
                        .decor, .good, [.trade], area: PreviewData.northCampus, until: now + 2 * day, created: now - 1 * hour, photos: [Photos.lamp]),
                listing(ottomanID, Cast.sam, "Storage ottoman", "Folding ottoman that doubles as a bin. Navy fabric, no stains.",
                        .furniture, .likeNew, [.trade], area: PreviewData.westDorms, until: now + 5 * day, created: now - 5 * hour),
                listing(rugID, Cast.priya, "Area rug, 5x8", "Soft grey rug, vacuumed and rolled. Fits a double room.",
                        .decor, .good, [.free, .trade], area: studentUnion, until: now + 4 * day, created: now - 26 * hour, photos: [Photos.room]),
                listing(smallFridgeID, Cast.noah, "Mini fridge, 1.7 cu ft", "Small but cold. Fits under a desk.",
                        .appliances, .fair, [.sell, .trade], price: 20, area: PreviewData.northCampus, until: now + 3 * day, created: now - 30 * hour),
                listing(bookshelfID, Cast.ella, "Bookshelf, 4 shelves", "Sturdy, easy to take apart. White laminate.",
                        .furniture, .good, [.trade, .bid], bidDeadline: now + 1 * day, area: eastQuad, until: now + 3 * day, created: now - 2 * day),
                listing(textbookID, Cast.ava, "Intro to Economics, 9th ed.", "No highlighting. Comes with the access code (unused).",
                        .textbooks, .likeNew, [.sell, .bid], price: 25, bidDeadline: now + 4 * day, area: studentUnion, until: now + 6 * day, created: now - 2.5 * day),
                listing(fanID, Cast.marcus, "Desk fan", "Quiet, two speeds. Saved me in August.",
                        .electronics, .good, [.free], area: PreviewData.northCampus, until: now + 20 * hour, created: now - 3 * day, status: .reserved),
                listing(cushionID, Cast.priya, "Floor cushion", "Big, squishy, washable cover.",
                        .decor, .good, [.bid], bidDeadline: now - 1 * day, area: studentUnion, until: now + 2 * day, created: now - 2 * day, status: .reserved),
                listing(caddyID, Cast.chris, "Shower caddy", "Mesh caddy with a handle. Washed.",
                        .storage, .good, [.free], area: PreviewData.westDorms, until: now + 2 * day, created: now - 3.5 * day),
                listing(topperID, Cast.noah, "Twin XL mattress topper", "Memory foam, 2 inches. Comes with its cover.",
                        .other, .good, [.sell], price: 10, area: PreviewData.northCampus, until: now + 4 * day, created: now - 4 * day),
                listing(microwaveID, Cast.sam, "Microwave", "Withdrawn: it went to a friend.",
                        .appliances, .good, [.sell], price: 20, area: PreviewData.westDorms, until: now + 3 * day, created: now - 5 * day, status: .withdrawn),
                listing(floorLampID, Cast.priya, "Floor lamp", "Ended before anyone claimed it.",
                        .decor, .fair, [.free], area: studentUnion, until: now - 1 * day, created: now - 8 * day),
            ]
        }

        private static func listing(
            _ id: UUID, _ owner: Profile, _ title: String, _ description: String,
            _ category: ListingCategory, _ condition: ItemCondition, _ options: [ExchangeOption],
            price: Int? = nil, bidDeadline: Date? = nil, area: CampusArea, until: Date, created: Date,
            photos: [String] = [], status: ListingStatus = .active
        ) -> Listing {
            Listing(
                id: id, ownerID: owner.id, campusID: PreviewData.campusID, title: title, description: description,
                category: category, condition: condition, options: options, priceDollars: price, bidDeadline: bidDeadline,
                availableUntil: until, pickupAreaID: area.id, visibility: .campusOnly, status: status, createdAt: created,
                photos: photos.enumerated().map { ListingPhoto(storagePath: $1, position: $0) }
            )
        }
    }
}

// MARK: - Offers

extension DummySeed {
    /// Jordan's fridge has four offers to compare, and Jordan has sent one offer in each state.
    enum Offers {
        static let priyaCashOnFridge = uuid("55555555-5555-4555-8555-000000000001")
        static let marcusLampOnFridge = uuid("55555555-5555-4555-8555-000000000002")
        static let samOttomanOnFridge = uuid("55555555-5555-4555-8555-000000000003")
        static let avaCashOnFridge = uuid("55555555-5555-4555-8555-000000000004")
        static let samOttomanOnBookshelf = uuid("55555555-5555-4555-8555-000000000005")
        static let jordanMonitorOnBookshelf = uuid("55555555-5555-4555-8555-000000000006")
        static let jordanClaimOnFan = uuid("55555555-5555-4555-8555-000000000007")
        static let chrisBuysDesk = uuid("55555555-5555-4555-8555-000000000008")
        static let jordanCashOnCushion = uuid("55555555-5555-4555-8555-000000000009")
        static let noahCashOnCushion = uuid("55555555-5555-4555-8555-000000000010")
        static let noahBuysTextbook = uuid("55555555-5555-4555-8555-000000000011")
        static let avaClaimOnBins = uuid("55555555-5555-4555-8555-000000000012")
        static let lindaCashOnMonitor = uuid("55555555-5555-4555-8555-000000000013")

        static func make(now: Date) -> [Offer] {
            let hour: TimeInterval = 3_600
            let fridge = PreviewData.fridge.id
            return [
                offer(priyaCashOnFridge, fridge, Cast.priya, .offer, cash: 25, note: "Can pick up tonight.", created: now - 3 * hour),
                offer(marcusLampOnFridge, fridge, Cast.marcus, .offer, cash: 10, items: [Listings.lampID], note: "Lamp works great, can meet tonight.", created: now - 2 * hour),
                offer(samOttomanOnFridge, fridge, Cast.sam, .offer, items: [Listings.ottomanID], note: "The ottoman's barely used. Happy to carry it over.", created: now - 1.5 * hour),
                offer(avaCashOnFridge, fridge, Cast.ava, .offer, cash: 28, note: "Would love this for my room.", created: now - 0.7 * hour),
                offer(samOttomanOnBookshelf, Listings.bookshelfID, Cast.sam, .offer, items: [Listings.ottomanID], created: now - 4 * hour),
                offer(jordanMonitorOnBookshelf, Listings.bookshelfID, Cast.jordan, .offer, cash: 5, items: [PreviewData.monitor.id], note: "Monitor plus $5 for the shelf?", created: now - 5 * hour),
                offer(jordanClaimOnFan, Listings.fanID, Cast.jordan, .claim, status: .accepted, created: now - 30 * hour),
                offer(chrisBuysDesk, PreviewData.desk.id, Cast.chris, .buy, cash: 25, status: .accepted, created: now - 50 * hour),
                offer(jordanCashOnCushion, Listings.cushionID, Cast.jordan, .offer, cash: 8, status: .closed, created: now - 40 * hour),
                offer(noahCashOnCushion, Listings.cushionID, Cast.noah, .offer, cash: 12, status: .accepted, created: now - 39 * hour),
                offer(noahBuysTextbook, PreviewData.textbook.id, Cast.noah, .buy, cash: 15, status: .accepted, created: now - 10 * 24 * hour),
                offer(avaClaimOnBins, Listings.binsID, Cast.ava, .claim, created: now - 0.5 * hour),
                offer(lindaCashOnMonitor, PreviewData.monitor.id, Cast.linda, .offer, cash: 40, note: "For my home office. Can pick up any evening.", created: now - 6 * hour),
            ]
        }

        private static func offer(
            _ id: UUID, _ listingID: UUID, _ bidder: Profile, _ kind: OfferKind,
            cash: Int = 0, items: [UUID] = [], note: String = "", status: OfferStatus = .pending, created: Date
        ) -> Offer {
            Offer(id: id, listingID: listingID, bidderID: bidder.id, kind: kind, cashDollars: cash, itemIDs: items, note: note, status: status, createdAt: created)
        }
    }
}

// MARK: - Chats

extension DummySeed {
    /// A chat for every accepted offer. Jordan's fan and desk chats have a few messages already.
    enum Chats {
        static let fanChatID = uuid("66666666-6666-4666-8666-000000000001")
        static let deskChatID = uuid("66666666-6666-4666-8666-000000000002")
        static let textbookChatID = uuid("66666666-6666-4666-8666-000000000003")
        static let cushionChatID = uuid("66666666-6666-4666-8666-000000000004")

        static func make(now: Date) -> [Chat] {
            [
                Chat(id: fanChatID, offerID: Offers.jordanClaimOnFan, listingID: Listings.fanID, participantIDs: [Cast.marcus.id, Cast.jordan.id]),
                Chat(id: deskChatID, offerID: Offers.chrisBuysDesk, listingID: PreviewData.desk.id, participantIDs: [Cast.jordan.id, Cast.chris.id]),
                Chat(id: textbookChatID, offerID: Offers.noahBuysTextbook, listingID: PreviewData.textbook.id, participantIDs: [Cast.jordan.id, Cast.noah.id], readOnlyAfter: now - 3 * 86_400),
                Chat(id: cushionChatID, offerID: Offers.noahCashOnCushion, listingID: Listings.cushionID, participantIDs: [Cast.priya.id, Cast.noah.id]),
            ]
        }

        static func messages(now: Date) -> [Message] {
            let minute: TimeInterval = 60
            return [
                message(fanChatID, Cast.marcus, "Fan's yours! When can you grab it?", at: now - 29 * 60 * minute),
                message(fanChatID, Cast.jordan, "Tomorrow after my 2 PM class?", at: now - 28 * 60 * minute),
                message(fanChatID, Cast.marcus, "Works. I'll be in the North Campus lobby.", at: now - 28 * 60 * minute + 5 * minute),
                message(deskChatID, Cast.chris, "Great! I can bring cash after class.", at: now - 48 * 60 * minute),
                message(deskChatID, Cast.jordan, "Perfect. Student Union lobby at 3 PM?", at: now - 47 * 60 * minute),
                message(deskChatID, Cast.chris, "Works for me.", at: now - 47 * 60 * minute + 2 * minute),
                message(textbookChatID, Cast.noah, "Thanks for the book!", at: now - 9 * 24 * 60 * minute),
            ]
        }

        private static func message(_ chatID: UUID, _ sender: Profile, _ body: String, at date: Date) -> Message {
            Message(id: UUID(), chatID: chatID, senderID: sender.id, body: body, createdAt: date)
        }
    }
}

// MARK: - Safety

extension DummySeed {
    enum Safety {
        /// Marcus and Sam have a track record from before the story starts; Noah already rated Jordan.
        static let priorExchangeCounts: [UUID: Int] = [Cast.marcus.id: 10, Cast.sam.id: 5, Cast.priya.id: 3]

        static func ratings(now: Date) -> [Rating] {
            let marcusStars = [5, 5, 5, 5, 4, 5, 5, 5, 5, 5]
            let samStars = [5, 5, 4, 5, 5]
            let priyaStars = [5, 5, 5]
            func history(_ person: Profile, _ stars: [Int]) -> [Rating] {
                stars.map { Rating(id: UUID(), offerID: UUID(), raterID: UUID(), rateeID: person.id, stars: $0, feedback: "", createdAt: now - 30 * 86_400) }
            }
            return history(Cast.marcus, marcusStars) + history(Cast.sam, samStars) + history(Cast.priya, priyaStars) + [
                Rating(id: UUID(), offerID: Offers.noahBuysTextbook, raterID: Cast.noah.id, rateeID: Cast.jordan.id, stars: 5, feedback: "Book was exactly as described.", createdAt: now - 9 * 86_400),
            ]
        }
    }
}

extension DummySeed {
    enum Invites {
        /// Jordan's unused invite, for trying the community sign-up.
        static let open = "PASSDWN234"
    }
}

/// An invite as the dummy backend stores it.
struct DummyInvite: Sendable {
    let code: String
    let inviterID: UUID
    let campusID: UUID
    let createdAt: Date
    var redeemedBy: UUID?

    var expiresAt: Date { createdAt + Invite.lifetime }
}

struct DummyInviteQuota: Sendable {
    let year: Int
    let month: Int
    var count: Int
}
