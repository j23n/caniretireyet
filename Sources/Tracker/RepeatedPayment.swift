import Foundation
import Model

/// Two bank lines that may be one payment, in twice because two imports wrote
/// it differently (docs/IMPORT.md, "The same payment twice").
public struct RepeatedPayment: Hashable, Sendable, Identifiable {
    /// The lines between two of the account's values that don't add up
    /// because of it.
    public var stretch: LineStretch
    /// The line that goes on counting when they're the same payment.
    public var kept: BankLine
    /// The line that counts in nothing then.
    public var repeated: BankLine

    public init(stretch: LineStretch, kept: BankLine, repeated: BankLine) {
        self.stretch = stretch
        self.kept = kept
        self.repeated = repeated
    }

    public var id: BankLineKey { repeated.key }
    public var account: AccountID { stretch.account }

    /// How many days apart the bank may have booked it in the two files.
    public static let daysApart = 5
}

extension Library {
    /// The payments that may be in twice, by account and date: where an
    /// account's lines between two values don't add up, two of them have the
    /// same amount a few days apart and come from different imports, and the
    /// lines add up without one of them. At most one in each stretch, and
    /// none in a wallet, whose lines don't have to add up.
    public func repeatedPayments() -> [RepeatedPayment] {
        Set(months.values.flatMap { $0.lines.map(\.account) }).filter { accounts[$0]?.kind != .wallet }.sorted()
            .flatMap { lineStretches(of: $0).compactMap(\.repeatedPayment) }
    }

    /// Counts a payment once: its second line is removed, and the money in and
    /// out follow.
    public mutating func countOnce(_ payment: RepeatedPayment) {
        guard var line = line(payment.repeated.key) else { return }
        line.removed = true
        upsert(line)
        countLines(of: payment.account)
    }

    /// Keeps both lines as payments of their own, so nobody asks again.
    public mutating func countBoth(_ payment: RepeatedPayment) {
        for key in [payment.kept.key, payment.repeated.key] {
            guard var line = line(key) else { continue }
            line.separate = true
            upsert(line)
        }
    }
}

extension LineStretch {
    /// The payment that's in twice, when one is why the stretch doesn't add up.
    public var repeatedPayment: RepeatedPayment? {
        guard let difference, difference != 0 else { return nil }
        let candidates = countedLines.filter { $0.amount == -difference }
        var best: (days: Int, lines: (BankLine, BankLine))?
        for (index, first) in candidates.enumerated() {
            for second in candidates[(index + 1)...] {
                let days = first.date.days(to: second.date)
                guard days <= RepeatedPayment.daysApart, !(first.isSeparate && second.isSeparate),
                      first.importMark == nil || first.importMark != second.importMark,
                      best.map({ days < $0.days }) ?? true else { continue }
                best = (days, (first, second))
            }
        }
        guard let (first, second) = best?.lines else { return nil }
        // What the person confirmed or wrote stays, then what came in on an earlier day, then the first line.
        func rank(_ line: BankLine) -> (Int, Int, CalendarDate) {
            (line.isConfirmed ? 0 : 1, line.note?.isEmpty ?? true ? 1 : 0, line.importMark?.day ?? "0001-01-01")
        }
        let keepsSecond = rank(second) < rank(first)
        return RepeatedPayment(stretch: self, kept: keepsSecond ? second : first, repeated: keepsSecond ? first : second)
    }
}
