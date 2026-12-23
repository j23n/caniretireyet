import Foundation
import Model
import Planner

extension PlanStripScale {
    /// A gridline's amount, compact with the decimals the ticks need to read
    /// apart: "1,1M €", "1,15M €", "1,2M €", or "$1.15M"
    /// in US English.
    func label(_ tick: Double, currency: CurrencyCode, locale: Locale = .current) -> String {
        AmountFormat.compactAmount(tick, step: step, currency: currency, locale: locale)
    }
}
