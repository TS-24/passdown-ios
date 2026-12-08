import SwiftUI

/// An inline note: info, the in-person payment reminder, a warning, or a danger notice.
struct NoticeCard: View {
    enum Kind {
        case info, payment, warning, danger
    }

    let kind: Kind
    var title: LocalizedStringResource?
    let message: LocalizedStringResource

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        // At accessibility sizes the icon moves above the text so words keep the full width.
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xs))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Spacing.sm))
        layout {
            Image(systemName: kind.systemImage)
                .font(.passdownHeadline)
                .foregroundStyle(kind.tint)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                if let title {
                    Text(title).font(.passdownHeadline)
                }
                Text(message).font(.passdownSubheadline)
            }
            .foregroundStyle(Color.ink)
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Spacing.md)
        .background(kind.background, in: RoundedRectangle(cornerRadius: Radius.md))
        .accessibilityElement(children: .combine)
    }
}

extension NoticeCard {
    /// The reminder every cash surface carries.
    static let payment = NoticeCard(kind: .payment, message: "Cash is exchanged in person. Passdown does not process payments.")
}

private extension NoticeCard.Kind {
    var systemImage: String {
        switch self {
        case .info: "info.circle"
        case .payment: "banknote"
        case .warning: "exclamationmark.triangle"
        case .danger: "exclamationmark.octagon"
        }
    }

    var tint: Color {
        switch self {
        case .info: .trust
        case .payment: .brand
        case .warning: .deadline
        case .danger: .danger
        }
    }

    var background: Color {
        switch self {
        case .info: .trustSoft
        case .payment: .brandSoft
        case .warning: .deadlineSoft
        case .danger: .dangerSoft
        }
    }
}

private struct NoticeCardGallery: View {
    var body: some View {
        VStack(spacing: Spacing.sm) {
            NoticeCard(kind: .info, message: "Only you can see the offers on this listing.")
            NoticeCard.payment
            NoticeCard(kind: .warning, title: "Closes soon", message: "Bids close in 3 hours.")
            NoticeCard(kind: .danger, title: "This also blocks the account", message: "You won't see each other's listings or messages.")
        }
        .padding(Spacing.md)
    }
}

#Preview("Light") { NoticeCardGallery() }
#Preview("Dark") { NoticeCardGallery().preferredColorScheme(.dark) }
#Preview("XXXL") { ScrollView { NoticeCardGallery() }.dynamicTypeSize(.accessibility5) }
