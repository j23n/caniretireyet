import Foundation

/// Days between two files of an account on which something happened that no
/// file says: the balances on both sides don't agree, or nobody knows them
/// and the days are more than the account is ever quiet for.
public struct Gap: Hashable, Sendable, Identifiable {
    public var account: AccountID
    /// The last day known before it.
    public var from: CalendarDate
    /// The next day whose balance is known, or the day before the next file.
    public var through: CalendarDate
    /// What came in, or below zero what left; `nil` when the balances aren't
    /// known. An answer then only says that you know about it.
    public var difference: Decimal?
    /// What you said it was, while it's about the same amount.
    public var answer: GapAnswer.Kind?

    public var key: GapKey { GapKey(account: account, from: from, through: through) }
    public var id: GapKey { key }
}

/// Two transactions that may be one payment, in two files that write it
/// differently, where an account's balances don't add up because of it.
public struct PaymentPair: Hashable, Sendable, Identifiable {
    /// The one that counts either way.
    public var kept: BankLine
    public var other: BankLine
    /// Whether they count as one payment now.
    public var countsOnce: Bool

    public var key: PaymentKey { PaymentKey(kept.key, other.key) }
    public var id: PaymentKey { key }
}

extension Records {
    /// What an account's balances leave open: one question for each break.
    func openQuestions(of balances: BalanceBook, in book: AccountBook) -> (gaps: [Gap], pairs: [PaymentPair]) {
        let account = balances.account.id
        guard !balances.days.isEmpty else { return ([], []) }
        var gaps: [Gap] = []
        var pairs: [PaymentPair] = []
        for item in balances.breaks {
            // What an earlier version of the app had, or you typed for both days, is settled.
            if item.from.typed != nil, item.through.typed != nil { continue }
            if item.through.typed?.value.hasMoneyInOut == true { continue }
            if let pair = pair(behind: item, of: account, in: book) {
                pairs.append(pair)
                continue
            }
            var gap = Gap(account: account, from: item.from.date, through: item.through.date, difference: item.difference)
            if let answer = gapAnswers[gap.key], answer.difference == item.difference { gap.answer = answer.kind }
            gaps.append(gap)
        }
        if balances.known.isEmpty { gaps += quietGaps(of: balances) }
        return (gaps, pairs)
    }

    /// The days between files of an account without any balance, when they're
    /// more than the longest time without a transaction inside its files.
    private func quietGaps(of balances: BalanceBook) -> [Gap] {
        let quiet = balances.days.map { range in
            let dates = balances.lines.map(\.date).filter(range.contains)
            return zip(dates, dates.dropFirst()).map { $0.days(to: $1) }.max() ?? 0
        }.max() ?? 0
        return zip(balances.days, balances.days.dropFirst()).filter { $0.last.days(to: $1.first) > quiet }.map {
            var gap = Gap(account: balances.account.id, from: $0.last, through: $1.first.adding(days: -1))
            if let answer = gapAnswers[gap.key], answer.difference == nil { gap.answer = answer.kind }
            return gap
        }
    }

    /// Two transactions that explain a break: one payment counted twice, or
    /// two counted once. Only those you haven't answered for.
    private func pair(behind item: BalanceBook.Break, of account: AccountID, in book: AccountBook) -> PaymentPair? {
        let inside = (book.entries[account] ?? []).filter {
            !$0.line.isRemoved && $0.line.date > item.from.date && $0.line.date <= item.through.date
        }
        for merge in book.merged
        where merge.left.account == account && merge.left.amount == item.difference
            && merge.left.date > item.from.date && merge.left.date <= item.through.date {
            guard paymentAnswers[PaymentKey(merge.kept, merge.left.key)] == nil,
                  let kept = inside.first(where: { $0.line.key == merge.kept }) else { continue }
            return PaymentPair(kept: kept.line, other: merge.left, countsOnce: true)
        }
        let twice = inside.filter { $0.line.amount == -item.difference }
        var best: (days: Int, pair: PaymentPair)?
        for (place, first) in twice.enumerated() {
            for second in twice[(place + 1)...] {
                let days = first.line.date.days(to: second.line.date)
                guard days <= AccountBook.daysApart, !(first.files.isEmpty && second.files.isEmpty), best.map({ days < $0.days }) ?? true,
                      !(first.line.isSeparate && second.line.isSeparate),
                      Set(first.files).isDisjoint(with: second.files)
                        || (first.line.importMark != nil && first.line.importMark != second.line.importMark),
                      paymentAnswers[PaymentKey(first.line.key, second.line.key)] == nil else { continue }
                // A file's stays before one you typed, then what you confirmed or wrote a note for.
                let keepsSecond = first.files.isEmpty || !second.files.isEmpty
                    && (second.line.isConfirmed || second.line.note != nil)
                    && !(first.line.isConfirmed || first.line.note != nil)
                best = (days, keepsSecond ? PaymentPair(kept: second.line, other: first.line, countsOnce: false)
                    : PaymentPair(kept: first.line, other: second.line, countsOnce: false))
            }
        }
        return best?.pair
    }
}
