import SwiftUI

/// Your own profile: who you are, your track record, trust and access settings, and sign out.
struct ProfileView: View {
    @Environment(SessionViewModel.self) private var session
    @StateObject private var viewModel: ProfileViewModel
    private let viewer: Profile
    private let services: AppServices
    @State private var exchangeToRate: OfferSummary?
    @State private var isConfirmingDelete = false
    @State private var path = NavigationPath()
    @Environment(NavigationRouter.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// After the first load, Profile waits for the Back slide to finish so a handled offer leaves in view.
    @State private var hasLoaded = false
    private let onCreate: () -> Void

    init(viewModel: @autoclosure @escaping () -> ProfileViewModel, viewer: Profile, services: AppServices, onCreate: @escaping () -> Void = {}) {
        _viewModel = StateObject(wrappedValue: viewModel())
        self.viewer = viewer
        self.services = services
        self.onCreate = onCreate
    }

    var body: some View {
        NavigationStack(path: $path) {
            List {
                Section {
                    ProfileSummary(profile: viewModel.profile, didFail: viewModel.didFail, user: viewModel.user)
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                }
                if !viewModel.needsResponse.isEmpty {
                    NeedsResponseSection(viewModel: viewModel, animation: cardAnimation)
                        .transition(cardTransition)
                }
                Section {
                    if viewer.role == .student {
                        NavigationLink(value: ProfileRoute.myListings) {
                            SettingsRow(systemImage: "list.bullet", title: "My listings", subtitle: "What you're passing down")
                        }
                    }
                    NavigationLink(value: ProfileRoute.activity()) {
                        SettingsRow(systemImage: "arrow.triangle.2.circlepath", title: "Activity", subtitle: "Offers, chats, and pickups")
                    }
                }
                if !viewModel.exchangesToRate.isEmpty {
                    Section {
                        ForEach(viewModel.exchangesToRate) { exchange in
                            Button { exchangeToRate = exchange } label: {
                                SettingsRow(
                                    systemImage: "star",
                                    title: "Rate \(viewModel.ratee(for: exchange).displayName)",
                                    subtitle: Text(verbatim: exchange.listing.listing.title)
                                )
                            }
                        }
                    } header: {
                        Text("To rate").foregroundStyle(Color.muted)
                    }
                }
                Section {
                    SettingsRow(systemImage: "checkmark.shield", title: viewModel.user.verification == .community ? "Community verified" : "Campus verified", subtitle: viewModel.user.verification == .community ? "Phone and identity confirmed" : "School email confirmed")
                    NavigationLink(value: SavedSearchesRoute()) {
                        SettingsRow(systemImage: "bell", title: "Saved searches", subtitle: "Get alerts when a match is posted")
                    }
                } header: {
                    Text("Trust & access").foregroundStyle(Color.muted)
                }
                Section {
                    Button(role: .destructive) {
                        Task { await session.signOut() }
                    } label: {
                        Text("Sign out")
                    }
                    Button(role: .destructive) {
                        isConfirmingDelete = true
                    } label: {
                        Text("Delete account")
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.canvas)
            .animation(cardAnimation, value: viewModel.needsResponse.map(\.id))
            .navigationTitle(Text(AppTab.profile.title))
            .task { await loadAfterReturning() }
            .refreshable { await viewModel.load() }
            .navigationDestination(for: SavedSearchesRoute.self) { _ in
                SavedSearchesView(
                    viewModel: SavedSearchesViewModel(savedSearchService: services.savedSearches, notificationService: services.notifications),
                    services: services
                )
            }
            .navigationDestination(for: ProfileRoute.self) { route in
                profileDestination(route)
            }
            .navigationDestination(for: ReceivedOfferRoute.self) { route in
                ReviewOfferView(offer: route.offer, services: services)
            }
            .listingDestinations(viewer: viewer, services: services)
            .onChange(of: router.pendingRoute, initial: true) { _, route in
                guard let route, route.tab == .profile, let linked = router.consume() else { return }
                open(linked)
            }
            .confirmationDialog(Text("Delete your account?"), isPresented: $isConfirmingDelete, titleVisibility: .visible) {
                Button("Delete account", role: .destructive) {
                    Task {
                        if await viewModel.deleteAccount() { await session.signOut() }
                    }
                }
            } message: {
                Text("Your listings are withdrawn, your offers close, and your profile disappears for everyone. This can't be undone.")
            }
            .fullScreenCover(item: $exchangeToRate, onDismiss: { Task { await viewModel.load() } }) { exchange in
                RatingView(viewModel: RatingViewModel(exchange: exchange, ratee: viewModel.ratee(for: exchange), safetyService: services.safety))
            }
        }
    }
}

extension ProfileView {
    /// Long enough to cover the Back slide from the Review screen.
    private static let returnSettleDelay: Duration = .milliseconds(450)
    /// Slow enough to watch an offer leave the card.
    private static let cardAnimationSeconds: Double = 0.7

    private var cardAnimation: Animation {
        reduceMotion ? .easeInOut(duration: Self.cardAnimationSeconds) : .smooth(duration: Self.cardAnimationSeconds)
    }

    /// The first visit loads right away; coming back waits until Profile is on screen, then refreshes.
    private func loadAfterReturning() async {
        if hasLoaded {
            do {
                try await Task.sleep(for: Self.returnSettleDelay)
            } catch {
                return // Left Profile again before the wait ended; the next visit reloads.
            }
        }
        hasLoaded = true
        await viewModel.load()
    }

    /// Slides in from the top; a plain fade when Reduce Motion is on.
    private var cardTransition: AnyTransition {
        reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity)
    }

    @ViewBuilder
    private func profileDestination(_ route: ProfileRoute) -> some View {
        switch route {
        case .myListings:
            MyListingsView(
                viewModel: MyListingsViewModel(listingService: services.listing, offerService: services.offers),
                viewer: viewer,
                services: services,
                onCreate: onCreate
            )
        case .activity(let linkedOfferID):
            ActivityView(viewModel: ActivityViewModel(offerService: services.offers, chatService: services.chats), services: services, linkedOfferID: linkedOfferID)
        }
    }

    /// Offers and chats open inside Activity, so Back from them lands somewhere that lists them.
    private func open(_ route: Route) {
        path = NavigationPath()
        switch route {
        case .savedSearch:
            path.append(SavedSearchesRoute())
        case .offerDetail(let offerID):
            path.append(ProfileRoute.activity(linkedOfferID: offerID))
        case .offerBoard, .chat, .listing:
            path.append(ProfileRoute.activity())
            path.append(route)
        }
    }
}

/// The screens Profile's own rows open.
enum ProfileRoute: Hashable {
    case myListings
    case activity(linkedOfferID: UUID? = nil)
}

private struct ProfileSummary: View {
    let profile: PublicProfile?
    let didFail: Bool
    let user: UserSummary

    var body: some View {
        VStack(spacing: Spacing.xs) {
            if let profile {
                ProfileHeader(user: profile.user, campusName: profile.campusName)
                ProfileStatRow(stats: [
                    ProfileStat(value: Text(verbatim: profile.rating.ratingText), label: "rating"),
                    ProfileStat(value: Text(profile.exchangeCount, format: .number), label: "exchanges"),
                    ProfileStat(value: Text(profile.passedDownCount, format: .number), label: "passed down"),
                ])
            } else {
                ProfileHeader(user: user, campusName: "")
                    .redacted(reason: didFail ? [] : .placeholder)
                if didFail {
                    NoticeCard(kind: .warning, message: "Couldn't load your stats. Pull to try again.")
                }
            }
        }
        .padding(.horizontal, Spacing.md)
    }
}

/// The offers waiting on me, right under my stats: tap one to review it, or swipe it left to decline.
private struct NeedsResponseSection: View {
    @ObservedObject var viewModel: ProfileViewModel
    /// Profile's card animation, so opening the card moves at the same pace as an offer leaving it.
    let animation: Animation
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Section {
            ForEach(viewModel.visibleNeedsResponse) { item in
                if case .receivedOffer(let offer) = item.destination {
                    NavigationLink(value: ReceivedOfferRoute(offer: offer)) {
                        NeedsResponseRow(item: item)
                    }
                    // A full swipe doesn't decline by itself, so a stray swipe can't turn an offer down.
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        Button(role: .destructive) {
                            Task { await viewModel.decline(item) }
                        } label: {
                            Label("Decline", systemImage: "xmark")
                        }
                    }
                    .transition(reduceMotion ? .opacity : .move(edge: .trailing).combined(with: .opacity))
                }
            }
            if viewModel.needsResponseCount > ProfileViewModel.previewLimit {
                ShowMoreButton(hiddenCount: viewModel.hiddenNeedsResponseCount) {
                    withAnimation(animation) { viewModel.toggleShowsAllNeedsResponse() }
                }
            }
            if viewModel.declineFailed {
                NoticeCard(kind: .warning, message: "Couldn't decline that offer. Try again, or open it to review.")
            }
        } header: {
            HStack(spacing: Spacing.xs) {
                Text("Needs your response")
                Text(viewModel.needsResponseCount, format: .number)
                    .contentTransition(.numericText())
                    .foregroundStyle(Color.deadline)
            }
            .font(.passdownHeadline)
            .foregroundStyle(Color.ink)
            .textCase(nil)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
        }
    }
}

/// "Show 2 more" while the card is closed, "Show less" once it's open.
private struct ShowMoreButton: View {
    let hiddenCount: Int
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label {
                if hiddenCount > 0 {
                    Text("Show \(hiddenCount) more")
                } else {
                    Text("Show less")
                }
            } icon: {
                Image(systemName: "chevron.down")
                    .rotationEffect(.degrees(hiddenCount > 0 ? 0 : 180))
            }
            .font(.passdownSubheadlineEmphasized)
            .foregroundStyle(Color.brand)
            .frame(maxWidth: .infinity, minHeight: Size.minTapTarget)
        }
    }
}

/// A compact offer row: Profile previews offers, so the full Activity row (badge and button) would crowd it.
private struct NeedsResponseRow: View {
    /// Smaller than Activity's thumbnail, so three offers fit without pushing the rest of Profile away.
    private static let thumbnailSide: CGFloat = 44

    let item: ActivityItem

    var body: some View {
        HStack(spacing: Spacing.sm) {
            ListingThumbnail(url: item.thumbnail.coverPhotoURL, category: item.thumbnail.listing.category, tint: item.thumbnail.listing.sortedOptions.first ?? .free)
                .frame(width: Self.thumbnailSide, height: Self.thumbnailSide)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(verbatim: item.title)
                    .font(.passdownSubheadlineEmphasized)
                    .foregroundStyle(Color.ink)
                    .lineLimit(1)
                Text(verbatim: item.detail)
                    .font(.passdownFootnote)
                    .foregroundStyle(Color.muted)
                    .lineLimit(2)
            }
        }
        .frame(minHeight: Size.minTapTarget)
        .accessibilityElement(children: .combine)
        .accessibilityHint(Text("Opens the offer to accept or decline"))
    }
}

private struct SavedSearchesRoute: Hashable {}

/// An icon, a title, and a line of detail, like Figma's `settings-row`.
struct SettingsRow: View {
    let systemImage: String
    let title: LocalizedStringResource
    let subtitle: Text

    init(systemImage: String, title: LocalizedStringResource, subtitle: LocalizedStringResource) {
        self.init(systemImage: systemImage, title: title, subtitle: Text(subtitle))
    }

    init(systemImage: String, title: LocalizedStringResource, subtitle: Text) {
        self.systemImage = systemImage
        self.title = title
        self.subtitle = subtitle
    }

    var body: some View {
        HStack(spacing: Spacing.sm) {
            Image(systemName: systemImage)
                .font(.passdownHeadline)
                .foregroundStyle(Color.brand)
                .frame(minWidth: Size.avatarSmall)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(title).font(.passdownHeadline).foregroundStyle(Color.ink)
                subtitle.font(.passdownFootnote).foregroundStyle(Color.muted)
            }
        }
        .frame(minHeight: Size.minTapTarget)
        .accessibilityElement(children: .combine)
    }
}

@MainActor
private func previewProfile() -> some View {
    let services = AppServices.dummy()
    return ProfileView(viewModel: ProfileViewModel(user: UserSummary(PreviewData.jordan), profileService: services.publicProfiles, safetyService: services.safety, savedSearchService: services.savedSearches, offerService: services.offers), viewer: PreviewData.jordan, services: services)
        .environment(SessionViewModel(authService: services.auth, profileService: services.profile))
        .environment(NavigationRouter())
}

#Preview("Light") { previewProfile() }
#Preview("Dark") { previewProfile().preferredColorScheme(.dark) }
#Preview("XXXL") { previewProfile().dynamicTypeSize(.accessibility5) }
