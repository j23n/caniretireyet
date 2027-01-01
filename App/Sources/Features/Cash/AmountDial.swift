import Foundation

/// Where an amount's slider goes: round amounts up to `total`. Any other is
/// typed.
struct AmountDial: Hashable, Sendable {
    let total: Double
    let step: Decimal

    init(total: Decimal) {
        let total = abs(total)
        self.total = total.doubleValue
        step = total < 10 ? Decimal(sign: .plus, exponent: -1, significand: 1) : total < 1_000 ? 1 : 10
    }

    var range: ClosedRange<Double> { 0...max(total, 0.01) }

    func position(of amount: Decimal?) -> Double {
        min(max(amount?.doubleValue ?? 0, 0), range.upperBound)
    }

    /// The round amount nearest to `position`.
    func amount(at position: Double) -> Decimal {
        step * Decimal(Int((position / step.doubleValue).rounded()))
    }
}
