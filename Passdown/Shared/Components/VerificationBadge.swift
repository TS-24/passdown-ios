import SwiftUI

struct VerificationBadge: View {
    let level: VerificationLevel

    var body: some View {
        TagBadge(level.badgeTitle, systemImage: level.badgeSymbol, tone: level == .unverified ? .neutral : .trust)
    }
}

private extension VerificationLevel {
    var badgeTitle: LocalizedStringResource {
        switch self {
        case .student: "Verified Student"
        case .community: "Verified Community Member"
        case .unverified: "Not verified"
        }
    }

    var badgeSymbol: String {
        switch self {
        case .student, .community: "checkmark.shield"
        case .unverified: "shield.slash"
        }
    }
}

private struct VerificationBadgeGallery: View {
    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            VerificationBadge(level: .student)
            VerificationBadge(level: .community)
            VerificationBadge(level: .unverified)
        }
        .padding(Spacing.md)
    }
}

#Preview("Light") { VerificationBadgeGallery() }
#Preview("Dark") { VerificationBadgeGallery().preferredColorScheme(.dark) }
#Preview("XXXL") { VerificationBadgeGallery().dynamicTypeSize(.accessibility5) }
