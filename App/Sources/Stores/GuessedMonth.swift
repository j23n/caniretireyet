import CryptoKit
import Foundation
import Model
import Planner

extension PlanDocument {
    /// Tells whether the plan's pay and spending are still the ones first
    /// launch asked for (`AppPreferences.guessedMonth`): it changes with
    /// either of them, however the plan was edited. A digest, so the
    /// preferences hold no amounts.
    var monthFingerprint: String {
        let month = [id.rawValue, monthlySpending.description, monthlyPay?.description ?? ""]
        return SHA256.hash(data: Data(month.joined(separator: "|").utf8))
            .map { String(format: "%02x", $0) }.joined()
    }
}
