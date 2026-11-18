import SwiftUI

/// Someone else's profile: who they are, their verification, and their track record.
struct PublicProfileView: View {
    @StateObject private var viewModel: PublicProfileViewModel
    private let services: AppServices
    @Environment(\.dismiss) private var dismiss

    init(viewModel: @autoclosure @escaping () -> PublicProfileViewModel, services: AppServices) {
        _viewModel = StateObject(wrappedValue: viewModel())
        self.services = services
    }

    var body: some View {
        Group {
            switch viewModel.state {
            case .loading:
                ProgressView()
            case .failed:
                StateView(kind: .error, title: "Couldn't load this profile", message: "Check your connection and try again.", actionTitle: "Retry") {
                    Task { await viewModel.load() }
                }
            case .loaded(let profile):
                ScrollView {
                    ProfileHeader(user: profile.user, campusName: profile.campusName)
                    ProfileStatRow(stats: [
                        ProfileStat(value: Text(verbatim: profile.rating.ratingText), label: "rating"),
                        ProfileStat(value: Text(profile.exchangeCount, format: .number), label: "exchanges"),
                        ProfileStat(value: Text(profile.passedDownCount, format: .number), label: "passed down"),
                    ])
                    .padding(.horizontal, Spacing.md)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.canvas)
        .navigationTitle(Text(verbatim: viewModel.user.displayName))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                ReportButton(target: viewModel.user, services: services, onFinished: { dismiss() })
            }
        }
        .task { await viewModel.load() }
    }
}

/// Avatar, name, badge, and "Class of 2027 · Northlake University". Shared with the own profile.
struct ProfileHeader: View {
    let user: UserSummary
    let campusName: String

    var body: some View {
        VStack(spacing: Spacing.xs) {
            AvatarView(initials: user.initials, size: Size.avatarLarge)
            Text(verbatim: user.displayName)
                .passdownTitleStyle()
                .accessibilityAddTraits(.isHeader)
            VerificationBadge(level: user.verification)
            Text(subtitle)
                .font(.passdownSubheadline)
                .foregroundStyle(Color.muted)
        }
        .multilineTextAlignment(.center)
        .padding(Spacing.md)
        .frame(maxWidth: .infinity)
    }

    private var subtitle: LocalizedStringResource {
        guard let classYear = user.classYear else { return "\(campusName)" }
        return "Class of \(classYear.formatted(.number.grouping(.never))) · \(campusName)"
    }
}

struct ProfileStat: Identifiable {
    let value: Text
    let label: LocalizedStringResource

    var id: String { label.key }
}

/// Three numbers side by side, divided by hairlines, as in Figma's profile.
struct ProfileStatRow: View {
    let stats: [ProfileStat]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(stats) { stat in
                VStack(spacing: Spacing.xxs) {
                    stat.value.font(.passdownTitle2)
                    Text(stat.label).font(.passdownFootnote).foregroundStyle(Color.muted)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .combine)
                if stat.id != stats.last?.id {
                    Divider()
                }
            }
        }
        .padding(.vertical, Spacing.sm)
        .overlay(alignment: .top) { Divider() }
        .overlay(alignment: .bottom) { Divider() }
    }
}

@MainActor
private func previewProfile(_ profile: Profile) -> some View {
    NavigationStack {
        PublicProfileView(viewModel: PublicProfileViewModel(user: UserSummary(profile), service: DummyBackend()), services: AppServices.dummy())
    }
}

#Preview("Light") { previewProfile(PreviewData.jordan) }
#Preview("Dark") { previewProfile(PreviewData.ava).preferredColorScheme(.dark) }
#Preview("XXXL") { previewProfile(PreviewData.jordan).dynamicTypeSize(.accessibility5) }
