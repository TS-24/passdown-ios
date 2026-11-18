import SwiftUI
import Testing
@testable import Passdown

struct ColorPair: Sendable, CustomTestStringConvertible {
    let name: String
    let foreground: Color
    let background: Color

    var testDescription: String { name }
}

private let textPairs: [ColorPair] = [
    ColorPair(name: "optionFree on optionFreeSoft", foreground: .optionFree, background: .optionFreeSoft),
    ColorPair(name: "optionSell on optionSellSoft", foreground: .optionSell, background: .optionSellSoft),
    ColorPair(name: "optionTrade on optionTradeSoft", foreground: .optionTrade, background: .optionTradeSoft),
    ColorPair(name: "optionBid on optionBidSoft", foreground: .optionBid, background: .optionBidSoft),
    ColorPair(name: "trust on trustSoft", foreground: .trust, background: .trustSoft),
    ColorPair(name: "deadline on deadlineSoft", foreground: .deadline, background: .deadlineSoft),
    ColorPair(name: "brand on brandSoft", foreground: .brand, background: .brandSoft),
    ColorPair(name: "brand on surface", foreground: .brand, background: .surface),
    ColorPair(name: "optionSell on surface", foreground: .optionSell, background: .surface),
    ColorPair(name: "optionTrade on surface", foreground: .optionTrade, background: .surface),
    ColorPair(name: "optionBid on surface", foreground: .optionBid, background: .surface),
    ColorPair(name: "trust on surface", foreground: .trust, background: .surface),
    ColorPair(name: "deadline on surface", foreground: .deadline, background: .surface),
    ColorPair(name: "onBrand on brand", foreground: .onBrand, background: .brand),
    ColorPair(name: "muted on surface", foreground: .muted, background: .surface),
    ColorPair(name: "muted on canvas", foreground: .muted, background: .canvas),
]

struct DesignTokenContrastTests {
    @Test(arguments: textPairs, [ColorScheme.light, .dark])
    func textTokensMeetAA(pair: ColorPair, colorScheme: ColorScheme) {
        var environment = EnvironmentValues()
        environment.colorScheme = colorScheme

        let ratio = contrastRatio(pair.foreground.resolve(in: environment), pair.background.resolve(in: environment))

        #expect(ratio >= 4.5, "\(pair.name) in \(colorScheme) is \(ratio):1")
    }
}
