import SwiftUI

/// A small capsule label: strong text on its soft fill, so the word always carries the meaning.
struct TagBadge: View {
    enum Tone: Hashable {
        case brand, trust, deadline, neutral
        case option(ExchangeOption)
    }

    private let label: Text
    private let systemImage: String?
    private let tone: Tone

    init(_ title: LocalizedStringResource, systemImage: String? = nil, tone: Tone) {
        self.init(Text(title), systemImage: systemImage, tone: tone)
    }

    init(_ label: Text, systemImage: String? = nil, tone: Tone) {
        self.label = label
        self.systemImage = systemImage
        self.tone = tone
    }

    var body: some View {
        HStack(spacing: Spacing.xxs) {
            if let systemImage {
                Image(systemName: systemImage)
                    .imageScale(.small)
                    .accessibilityHidden(true)
            }
            label
        }
        .font(.passdownBadge)
        .foregroundStyle(tone.foreground)
        .padding(.horizontal, Spacing.xs)
        .padding(.vertical, Spacing.xxs)
        .background(tone.background, in: Capsule())
        .accessibilityElement(children: .combine)
    }
}

private extension TagBadge.Tone {
    var foreground: Color {
        switch self {
        case .brand: .brand
        case .trust: .trust
        case .deadline: .deadline
        case .neutral: .ink
        case .option(let option): option.tint
        }
    }

    var background: Color {
        switch self {
        case .brand: .brandSoft
        case .trust: .trustSoft
        case .deadline: .deadlineSoft
        case .neutral: .neutralSoft
        case .option(let option): option.softTint
        }
    }
}

private struct TagBadgeGallery: View {
    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            TagBadge("Pending trade", systemImage: "clock", tone: .deadline)
            TagBadge("Verified Student", systemImage: "checkmark.shield", tone: .trust)
            TagBadge("Like new", tone: .neutral)
            TagBadge("New", tone: .brand)
            FlowLayout {
                ForEach(ExchangeOption.allCases, id: \.self) { option in
                    TagBadge(option.displayName, tone: .option(option))
                }
            }
        }
        .padding(Spacing.md)
    }
}

#Preview("Light") { TagBadgeGallery() }
#Preview("Dark") { TagBadgeGallery().preferredColorScheme(.dark) }
#Preview("XXXL") { TagBadgeGallery().dynamicTypeSize(.accessibility5) }
