import SwiftUI

/// A listing's cover photo, or its category symbol on the option tint while loading or missing.
struct ListingThumbnail: View {
    let url: URL?
    let category: ListingCategory
    var tint: ExchangeOption = .free
    var cornerRadius: CGFloat = Radius.sm

    var body: some View {
        // Overlays size to the tile, so a non-square photo fills it instead of widening it.
        Rectangle()
            .fill(tint.softTint)
            .overlay {
                Image(systemName: category.systemImage)
                    .font(.passdownTitle2)
                    .foregroundStyle(tint.tint)
            }
            .overlay {
                if let url {
                    AsyncImage(url: url) { image in
                        image.resizable().scaledToFill()
                    } placeholder: {
                        Color.clear
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
        .accessibilityHidden(true)
    }
}

#Preview("Light") {
    ListingThumbnail(url: nil, category: .appliances, tint: .sell).frame(width: Size.thumbnail, height: Size.thumbnail)
}

#Preview("Dark") {
    ListingThumbnail(url: nil, category: .storage).frame(width: Size.thumbnail, height: Size.thumbnail)
        .preferredColorScheme(.dark)
}

#Preview("XXXL") {
    ListingThumbnail(url: nil, category: .furniture, tint: .trade).frame(width: Size.thumbnail, height: Size.thumbnail)
        .dynamicTypeSize(.accessibility5)
}
