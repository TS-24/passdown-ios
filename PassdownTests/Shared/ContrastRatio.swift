import SwiftUI

/// WCAG 2.x contrast ratio of a foreground over a background. A see-through foreground (like the system's
/// secondary label) is first blended over the background, as the screen shows it.
func contrastRatio(_ foreground: Color.Resolved, _ background: Color.Resolved) -> Double {
    let foregroundLuminance = relativeLuminance(blend(foreground, over: background))
    let backgroundLuminance = relativeLuminance(sRGB(background))
    let lighter = max(foregroundLuminance, backgroundLuminance)
    let darker = min(foregroundLuminance, backgroundLuminance)
    return (lighter + 0.05) / (darker + 0.05)
}

private typealias RGB = (red: Double, green: Double, blue: Double)

private func sRGB(_ color: Color.Resolved) -> RGB {
    (Double(color.red), Double(color.green), Double(color.blue))
}

/// Alpha blending happens on the gamma-encoded sRGB values, as the compositor does.
private func blend(_ foreground: Color.Resolved, over background: Color.Resolved) -> RGB {
    let alpha = Double(foreground.opacity)
    let (top, bottom) = (sRGB(foreground), sRGB(background))
    return (top.red * alpha + bottom.red * (1 - alpha), top.green * alpha + bottom.green * (1 - alpha), top.blue * alpha + bottom.blue * (1 - alpha))
}

private func relativeLuminance(_ color: RGB) -> Double {
    0.2126 * linear(color.red) + 0.7152 * linear(color.green) + 0.0722 * linear(color.blue)
}

private func linear(_ channel: Double) -> Double {
    channel <= 0.04045 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
}
