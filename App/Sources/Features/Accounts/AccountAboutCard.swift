import Model
import SwiftUI
import Tracker

/// *About this account* (UI.md, "Account detail"): one row that says what
/// the account counts in and opens into its details. On a wide page it
/// starts open.
struct AccountAboutCard: View {
    let data: AccountDetailData
    /// Set once the person opens or closes it.
    @State private var isOpen: Bool
    @Environment(\.locale) private var locale

    init(data: AccountDetailData, startsOpen: Bool) {
        self.data = data
        _isOpen = State(initialValue: startsOpen)
    }

    var body: some View {
        CardRows {
            Button {
                withAnimation { isOpen.toggle() }
            } label: {
                HStack(spacing: Metrics.s) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("About this account")
                            .font(.cardTitle)
                            .foregroundStyle(Palette.ink)
                        Text(verbatim: AccountPageWords(today: .today(), locale: locale).about(data.account))
                            .font(.app(.footnote))
                            .foregroundStyle(Palette.secondaryInk)
                            .privacySensitiveInFeedback()
                    }
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: Metrics.s)
                    DisclosureChevron(isOpen: isOpen)
                }
                .padding(.vertical, Metrics.m)
                .contentShape(Rectangle())
                .accessibilityElement(children: .combine)
            }
            .buttonStyle(.plain)
            .accessibilityHint(isOpen ? "Hides its details" : "Shows its details")
            if isOpen {
                AccountInfoRows(account: data.account)
                // Its values are on the page itself, unless what came in and went out is there instead.
                if data.showsInAndOut {
                    NavigationLink(value: AccountsPage.values(data.account.id)) {
                        CardRow("Its values", opens: true) {
                            Text(data.valuations.count, format: .number).monospacedDigit()
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

/// The chevron of something that opens in place.
struct DisclosureChevron: View {
    let isOpen: Bool

    var body: some View {
        Image(systemName: "chevron.down")
            .font(.app(.footnote).weight(.semibold))
            .foregroundStyle(Palette.mutedInk)
            .rotationEffect(.degrees(isOpen ? 180 : 0))
            .accessibilityHidden(true)
    }
}

/// A label and a value in a details list.
private struct AccountInfoRow<Value: View>: View {
    let title: String
    private let value: Value

    init(title: String, @ViewBuilder value: () -> Value) {
        self.title = title
        self.value = value()
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Metrics.m) {
            Text(title)
                .foregroundStyle(Palette.secondaryInk)
            Spacer(minLength: Metrics.m)
            value
                .foregroundStyle(Palette.ink)
                .multilineTextAlignment(.trailing)
        }
        .font(.app(.subheadline))
        .padding(.vertical, Metrics.m)
        .accessibilityElement(children: .combine)
    }
}

extension AccountInfoRow where Value == Text {
    init(title: String, text: String) {
        self.init(title: title) { Text(text) }
    }
}

/// What came in and went out of a cash or savings account over the last
/// twelve months (PROGRESS.md, "Money in and out").
private struct AccountMoneyInOutRows: View {
    let account: Account
    @Environment(LibraryStore.self) private var library

    var body: some View {
        let summary = library.valuator.moneyInOut(overYearEndingOn: .today(), accounts: [account.id])
        // Savings that only money of your own moved in and out of have nothing to say here.
        if summary.moneyIn != 0 || summary.moneyOut != 0 {
            AccountInfoRow(title: "In, last 12 months") {
                AmountText(summary.moneyIn)
            }
            AccountInfoRow(title: "Out, last 12 months") {
                AmountText(summary.moneyOut)
            }
            let months = summary.months.count
            Text(verbatim: "\(Wording.count(months, "month")) recorded, in "
                + "\(summary.currency.rawValue).")
                .font(.app(.footnote))
                .foregroundStyle(Palette.secondaryInk)
                .padding(.vertical, Metrics.m)
        }
        if !summary.isComplete {
            Text(verbatim: "Values without an exchange rate to \(summary.currency.rawValue) are left out.")
                .font(.app(.footnote))
                .foregroundStyle(Palette.secondaryInk)
                .padding(.vertical, Metrics.m)
        }
    }
}

/// Kind, institution, country, currency, its tax on withdrawals, what it
/// counts in and from when, dates, where the money went, tags and notes.
private struct AccountInfoRows: View {
    let account: Account
    @Environment(LibraryStore.self) private var library
    @Environment(\.locale) private var locale

    var body: some View {
        Group {
            AccountInfoRow(title: "Kind", text: account.kind.displayName)
            if let institution = account.institution {
                AccountInfoRow(title: "Institution") {
                    Text(institution)
                        .privacySensitiveInFeedback()
                }
            }
            if let country = account.country {
                AccountInfoRow(title: "Country", text: CountryChoices.name(of: country, locale: locale))
            }
            AccountInfoRow(title: "Currency", text: CurrencyChoices.name(of: account.currency, locale: locale))
            if account.includedInPlan, !account.kind.isLiability, let rate = account.withdrawalTaxRate {
                AccountInfoRow(title: "Tax on withdrawals") {
                    Text(AmountFormat.percent(rate, locale: locale))
                        .privacySensitiveInFeedback()
                }
            }
            AccountInfoRow(title: "Recorded as", text: recordedAs)
            if let mix = assetMix {
                AccountInfoRow(title: "Asset mix") {
                    Text(mix)
                        .privacySensitiveInFeedback()
                }
            }
        }
        Group {
            // A closed account counts in nothing any more.
            if !account.isClosed {
                AccountInfoRow(title: "In net worth", text: account.includedInNetWorth ? "Yes" : "No")
                AccountInfoRow(title: "In your plan") {
                    Text(verbatim: AccountPageWords.inPlan(account))
                        .privacySensitiveInFeedback()
                }
            }
            if !account.isClosed, account.isSpendingAccount
                || (AccountForm.canBeSpendingAccount(account.kind) && !account.recordsTrades) {
                AccountInfoRow(title: "Counted in Spending", text: account.isSpendingAccount ? "Yes" : "No")
            }
            if account.kind.recordsMoneyInOut {
                AccountMoneyInOutRows(account: account)
            }
            AccountInfoRow(title: "Opened") {
                Text(AmountFormat.mediumDate(account.opened, locale: locale))
                    .privacySensitiveInFeedback()
            }
            if let closed = account.closed {
                AccountInfoRow(title: "Closed") {
                    Text(AmountFormat.mediumDate(closed, locale: locale))
                        .privacySensitiveInFeedback()
                }
            }
            if let successor = account.successor {
                AccountInfoRow(title: "Money went to") {
                    Text(library.account(successor)?.name ?? successor.rawValue)
                        .privacySensitiveInFeedback()
                }
            }
            if !predecessors.isEmpty {
                AccountInfoRow(title: "Took over from") {
                    Text(predecessors.joined(separator: ", "))
                        .privacySensitiveInFeedback()
                }
            }
            if !account.tags.isEmpty {
                AccountInfoRow(title: "Tags") {
                    Text(account.tags.joined(separator: ", "))
                        .privacySensitiveInFeedback()
                }
            }
            if let notes = account.notes {
                AccountInfoRow(title: "Notes") {
                    Text(notes)
                        .privacySensitiveInFeedback()
                }
            }
        }
    }

    /// "Trade history", "A balance".
    private var recordedAs: String {
        switch account.valuationMode {
        case .trades: "Trade history"
        case .balance: "A balance"
        default: account.valuationMode.rawValue
        }
    }

    /// Closed accounts whose money went to this one.
    private var predecessors: [String] {
        library.library.accounts.values.filter { $0.successor == account.id }.map(\.name).sorted()
    }

    /// "60% equity, 40% bonds" for a balance account; "(default)" when it
    /// comes from the kind.
    private var assetMix: String? {
        guard !account.kind.isLiability, let mix = account.effectiveAssetClasses, mix.total > 0
        else { return nil }
        let parts = BreakdownKey.assetClassOrder.filter { mix[$0] != 0 }.map { assetClass in
            "\(AmountFormat.percent(mix[assetClass], digits: 0, locale: locale)) "
                + BreakdownKey.assetClass(assetClass).description.lowercased()
        }
        return parts.joined(separator: ", ") + (account.assetClasses == nil ? " (default)" : "")
    }
}
