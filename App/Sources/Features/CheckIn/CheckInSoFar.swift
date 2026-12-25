import Model
import SwiftUI
import Tracker

/// What a check-in's month did (UI.md, "Check-in"): what came in, the tax,
/// what was spent, the one-offs and what was saved, the savings rate, the
/// lost value, and where what was saved went. The open check-in's counts
/// the estimates still standing.
struct CheckInSoFar: Hashable, Sendable {
    /// An account and what it saved: money moved in when positive.
    struct Share: Hashable, Sendable, Identifiable {
        var account: AccountID
        var amount: Decimal
        var id: AccountID { account }
    }

    /// Money in before tax, with the pension contributions.
    var cameIn: Decimal = 0
    var tax: Decimal = 0
    var spent: Decimal = 0
    /// Money from outside that was neither income nor spending, such as an
    /// inheritance: in ``saved``.
    var oneOffs: Decimal = 0
    /// What every account saved, the one-offs with it.
    var saved: Decimal = 0
    /// What the pay saved (saved less the one-offs) over what came in after
    /// tax; `nil` when nothing did.
    var rate: Decimal?
    /// What things that lose value lost, below zero (``Tracker/ValueChange/lost``).
    var lost: Decimal = 0
    /// What net worth's change since the check-in before counts as saved
    /// (``Tracker/Valuator/savedSplit(of:)``), the one-offs with it, so the
    /// bar's parts add up to the change.
    var netSaved: Decimal = 0
    /// What markets did: price and FX movement, and the rest of the change:
    /// what nothing explains and what new accounts started with.
    var markets: Decimal = 0
    /// Where what was saved went: each account's share, largest first,
    /// those with none left out.
    var wentTo: [Share] = []
    /// What was paid in or taken out over more months than the check-in's, all counted
    /// in it, for the accounts in ``wentTo``.
    var longer: [LongerSaving] = []

    /// From the savings rate over the month, and the change since the
    /// check-in before split as Saved counts it (``Tracker/Valuator/savedSplit(of:)``);
    /// zeros without them. `longer` says which amounts cover more months.
    init(rate savings: SavingsRate?, split: ValueChange?, longer: [LongerSaving] = []) {
        if let savings {
            cameIn = savings.income + savings.tax
            tax = savings.tax
            spent = savings.spent
            oneOffs = savings.oneOffs
            saved = savings.saved
            rate = savings.rate
            wentTo = savings.savedByAccount
                .filter { $0.value != 0 }
                .map { Share(account: $0.key, amount: $0.value) }
                .sorted { ($1.amount, $0.account) < ($0.amount, $1.account) }
            self.longer = longer.filter { saving in wentTo.contains { $0.account == saving.account } }
        }
        if let split {
            lost = split.lost
            netSaved = split.saved
            markets = split.market + split.other
        }
    }

    /// The total of ``wentTo``.
    var wentToTotal: Decimal { wentTo.reduce(0) { $0 + $1.amount } }

    /// "saved +984 € · markets +1.307 € · lost value −230 €": what moved net
    /// worth, under it, in whole units as the change is. The parts add up to
    /// the rounded change: markets take what rounding leaves.
    func split(currency: CurrencyCode, locale: Locale = .current) -> AmountSentence {
        func amount(_ value: Decimal) -> String {
            AmountFormat.signedAmount(value, currency: currency, locale: locale)
        }
        let saved = netSaved.rounded(scale: 0)
        let lost = lost.rounded(scale: 0)
        let markets = (netSaved + markets + self.lost).rounded(scale: 0) - saved - lost
        var sentence: AmountSentence = "saved \(amount: amount(saved))"
        sentence += " · markets \(amount: amount(markets))"
        if lost != 0 { sentence += " · lost value \(amount: amount(lost))" }
        return sentence
    }
}

/// The month under a check-in's date: what came in, the tax, what was
/// spent, the one-offs when there are some, and what was saved, which they
/// add up to, the savings rate, and the budget. On the Mac and iPad then
/// what lost value and where what was saved went.
struct CheckInSoFarCard: View {
    /// What the month left of its budget, and what it was: "93 € left
    /// over", "You spent 3.762 € of 4.333 €."
    struct Budget {
        var title: AmountSentence
        var line: AmountSentence
    }

    let soFar: CheckInSoFar
    let title: String
    /// Whether some of it is still estimated.
    let isEstimated: Bool
    var budget: Budget?
    var showsDetails = true

    @Environment(LibraryStore.self) private var library
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.l) {
            Card {
                VStack(alignment: .leading, spacing: Metrics.s) {
                    row("Came in", soFar.cameIn)
                    if soFar.tax != 0 { row("Tax", -soFar.tax, signed: true) }
                    row("Spent", -soFar.spent, signed: true)
                    if soFar.oneOffs != 0 { row("One-offs", soFar.oneOffs, signed: true) }
                    Divider()
                    row("Saved", soFar.saved, bold: true)
                    HStack {
                        Text("Savings rate")
                        Spacer(minLength: Metrics.s)
                        Text(verbatim: soFar.rate.map { AmountFormat.percent($0, digits: 0, locale: locale) } ?? "—")
                            .monospacedDigit()
                            .privacySensitiveInFeedback()
                    }
                    ForEach(soFar.longer) { saving in
                        if let account = library.library.accounts[saving.account] {
                            AmountSentenceText(CheckInWording.longer(saving, account: account, locale: locale))
                                .font(.app(.footnote))
                                .foregroundStyle(Palette.secondaryInk)
                                .fixedSize(horizontal: false, vertical: true)
                                .privacySensitiveInFeedback()
                        }
                    }
                    if let budget {
                        Divider()
                        AmountSentenceText(budget.title)
                            .font(.app(.body).weight(.semibold))
                            .foregroundStyle(Palette.ink)
                        AmountSentenceText(budget.line)
                            .font(.app(.subheadline))
                            .foregroundStyle(Palette.secondaryInk)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if isEstimated {
                        Text("Counts the estimates until the real numbers are in.")
                            .font(.app(.footnote))
                            .foregroundStyle(Palette.secondaryInk)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            } header: {
                SectionHeader(title)
                    .privacySensitiveInFeedback()
            }
            if showsDetails, soFar.lost != 0 {
                Card {
                    VStack(alignment: .leading, spacing: Metrics.xs) {
                        row("Lost value", soFar.lost, signed: true)
                        Text("Not spent and not saved: it lowers net worth only.")
                            .font(.app(.footnote))
                            .foregroundStyle(Palette.secondaryInk)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                } header: {
                    SectionHeader("Things that lost value")
                }
            }
            if showsDetails, !soFar.wentTo.isEmpty {
                Card {
                    VStack(alignment: .leading, spacing: Metrics.s) {
                        ForEach(soFar.wentTo) { share in
                            row(library.library.accounts[share.account]?.name ?? share.account.rawValue,
                                share.amount, signed: true, personal: true)
                        }
                        Divider()
                        row("Total", soFar.wentToTotal, signed: true, bold: true)
                    }
                } header: {
                    SectionHeader("Where the saved money went")
                }
            }
        }
    }

    private func row(_ title: String, _ amount: Decimal, signed: Bool = false, bold: Bool = false,
                     personal: Bool = false) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Metrics.s) {
            Text(verbatim: title)
                .lineLimit(1)
                .privacySensitiveInFeedback(personal)
            Spacer(minLength: Metrics.s)
            AmountText(amount, currency: library.baseCurrency, precision: isEstimated ? .whole : .cents, signed: signed)
                .fontWeight(bold ? .semibold : .regular)
                .lineLimit(1)
                .fixedSize()
        }
        .accessibilityElement(children: .combine)
    }
}

/// The saved check-in's own tiles (UI.md, "After saving"), after Today's:
/// what lost value, small and gray, and where what you saved went, wide.
struct CheckInSavedTiles: View {
    let soFar: CheckInSoFar

    var body: some View {
        if soFar.lost != 0 || !soFar.wentTo.isEmpty {
            TileGrid {
                if soFar.lost != 0 {
                    ColorTile {
                        TileLabel("Lost value", emoji: "🚗")
                        Spacer(minLength: Metrics.s)
                        AmountText(soFar.lost, signed: true, tabular: false)
                            .font(.figure)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                        TileCaption("Not spent, not saved: it lowers net worth only.")
                            .padding(.top, Metrics.xs)
                    }
                    .accessibilityElement(children: .combine)
                    .tileSize(.small)
                }
                if !soFar.wentTo.isEmpty {
                    CheckInWentToTile(soFar: soFar)
                        .tileSize(.wide)
                }
            }
        }
    }
}

/// "Where the 1.060 € you saved went": what each account saved, in two
/// columns, at most six.
private struct CheckInWentToTile: View {
    let soFar: CheckInSoFar

    @Environment(LibraryStore.self) private var library
    @Environment(\.locale) private var locale

    var body: some View {
        ColorTile {
            AmountSentenceText(title)
                .font(.app(.footnote).weight(.semibold))
                .opacity(0.8)
                .lineLimit(1)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: Metrics.l), GridItem(.flexible())],
                      alignment: .leading, spacing: Metrics.xs) {
                ForEach(soFar.wentTo.prefix(6)) { share in
                    HStack(spacing: Metrics.xs) {
                        Text(verbatim: library.library.accounts[share.account]?.name ?? share.account.rawValue)
                            .opacity(0.8)
                            .lineLimit(1)
                            .privacySensitiveInFeedback()
                        Spacer(minLength: Metrics.xs)
                        AmountText(share.amount, signed: true)
                            .lineLimit(1)
                            .fixedSize()
                    }
                    .font(.app(.subheadline))
                }
            }
            .padding(.top, Metrics.s)
        }
        .accessibilityElement(children: .combine)
    }

    private var title: AmountSentence {
        let amount = AmountFormat.amount(soFar.saved, currency: library.baseCurrency, locale: locale)
        return "💰 Where the \(amount: amount) you saved went"
    }
}
