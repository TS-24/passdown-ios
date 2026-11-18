import SwiftUI

// MARK: - Color ("Evergreen")

extension Color {
    static let brand = Color(ColorResource.brand)
    static let brandSoft = Color(ColorResource.brandSoft)
    static let onBrand = Color(ColorResource.onBrand)

    // Free shares the brand green on purpose: giving things away is the heart of the app.
    static let optionFree = brand
    static let optionFreeSoft = brandSoft
    static let optionSell = Color(ColorResource.optionSell)
    static let optionSellSoft = Color(ColorResource.optionSellSoft)
    static let optionTrade = Color(ColorResource.optionTrade)
    static let optionTradeSoft = Color(ColorResource.optionTradeSoft)
    static let optionBid = Color(ColorResource.optionBid)
    static let optionBidSoft = Color(ColorResource.optionBidSoft)

    static let trust = Color(ColorResource.trust)
    static let trustSoft = Color(ColorResource.trustSoft)
    static let deadline = Color(ColorResource.deadline)
    static let deadlineSoft = Color(ColorResource.deadlineSoft)

    static let danger = Color.red
    // System red text fails AA on light fills, so danger surfaces pair this tint with `ink` text.
    static let dangerSoft = Color.red.opacity(0.12)

    static let neutralSoft = Color(uiColor: .tertiarySystemFill)
    static let canvas = Color(uiColor: .systemGroupedBackground)
    static let surface = Color(uiColor: .secondarySystemGroupedBackground)
    static let ink = Color.primary
    // Figma's muted gray: the system secondary label is under 4.5:1 for small text on light backgrounds.
    static let muted = Color(ColorResource.muted)
    static let line = Color(uiColor: .separator)
}

// MARK: - Typography (Manrope, scaled with Dynamic Type)

private enum Manrope {
    static let medium = "Manrope-Medium"
    static let bold = "Manrope-Bold"
    static let extraBold = "Manrope-ExtraBold"
}

extension Font {
    static let passdownDisplay = Font.custom(Manrope.extraBold, size: 34, relativeTo: .largeTitle)
    static let passdownTitle = Font.custom(Manrope.extraBold, size: 28, relativeTo: .title)
    static let passdownTitle2 = Font.custom(Manrope.bold, size: 20, relativeTo: .title3)
    static let passdownHeadline = Font.custom(Manrope.bold, size: 17, relativeTo: .headline)
    static let passdownBody = Font.custom(Manrope.medium, size: 17, relativeTo: .body)
    static let passdownSubheadline = Font.custom(Manrope.medium, size: 15, relativeTo: .subheadline)
    /// Chips and compact labels: subheadline size at bold weight.
    static let passdownSubheadlineEmphasized = Font.custom(Manrope.bold, size: 15, relativeTo: .subheadline)
    static let passdownFootnote = Font.custom(Manrope.medium, size: 13, relativeTo: .footnote)
    static let passdownBadge = Font.custom(Manrope.bold, size: 11, relativeTo: .caption2)
    static let passdownCashLarge = Font.custom(Manrope.extraBold, size: 34, relativeTo: .largeTitle).monospacedDigit()
}

enum Typography {
    static let titleTracking: CGFloat = -0.6
}

extension View {
    /// Screen titles pair the title font with its tighter tracking.
    func passdownTitleStyle() -> some View {
        font(.passdownTitle).tracking(Typography.titleTracking)
    }
}

// MARK: - Spacing, radius, sizing (4-pt grid)

enum Spacing {
    static let xxs: CGFloat = 4
    static let xs: CGFloat = 8
    static let sm: CGFloat = 12
    static let md: CGFloat = 16
    static let lg: CGFloat = 20
    static let xl: CGFloat = 24
    static let xxl: CGFloat = 32
}

enum Radius {
    static let sm: CGFloat = 12
    static let md: CGFloat = 18
    static let lg: CGFloat = 24
    static let xl: CGFloat = 26
}

enum Opacity {
    static let pressed: Double = 0.8
    static let muted: Double = 0.6
}

enum Size {
    static let buttonHeight: CGFloat = 52
    static let minTapTarget: CGFloat = 44
    static let thumbnail: CGFloat = 64
    static let avatarSmall: CGFloat = 36
    static let avatarLarge: CGFloat = 88
    /// Figma's 204-pt feed photo on a 342-pt card, kept as a ratio so it scales with the window.
    static let feedPhotoAspectRatio: CGFloat = 342.0 / 204.0
    static let hairline: CGFloat = 1
    static let progressBarHeight: CGFloat = 4
    static let resultIcon: CGFloat = 112
    static let brandMark: CGFloat = 72
    static let brandMarkTiltDegrees: Double = -10
    static let codeDigitBox: CGFloat = 56
    static let categoryTileMinWidth: CGFloat = 100
    static let optionTileMinWidth: CGFloat = 150
    static let photoPreviewAspectRatio: CGFloat = 4.0 / 3.0
    static let descriptionMinHeight: CGFloat = 120
    static let offerThumbnailWidth: CGFloat = 52
    static let offerThumbnailHeight: CGFloat = 42
}
