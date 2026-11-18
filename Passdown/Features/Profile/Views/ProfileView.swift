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
                Section {
                    if viewer.role == .student {
                        NavigationLink(value: ProfileRoute.myListings) {
                            SettingsRow(systemImage: "list.bullet", title: "My listings", subtitle: "What you're passing down")
                        }
                    }
                    NavigationLink(value: ProfileRoute.activity()) {
                        SettingsRow(systemImage: "arrow.triangle.2.circlepath", title: "Activity", subtitle: activitySubtitle)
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
            .navigationTitle(Text(AppTab.profile.title))
            .task { await viewModel.load() }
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
    private var activitySubtitle: Text {
        let count = viewModel.needsResponseCount
        return count > 0 ? Text("^[\(count) offer](inflect: true) waiting on you") : Text("Offers, chats, and pickups")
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
