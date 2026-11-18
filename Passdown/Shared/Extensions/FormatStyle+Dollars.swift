import Foundation

extension FormatStyle where Self == IntegerFormatStyle<Int>.Currency {
    /// Whole US dollars, e.g. "$30". Prices and cash in Passdown never have cents.
    static var dollars: Self {
        .currency(code: "USD").precision(.fractionLength(0))
    }
}
