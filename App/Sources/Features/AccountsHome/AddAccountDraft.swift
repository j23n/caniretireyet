import Foundation
import Model
import Tracker

/// What a new account can be, as the tiles of ``AddAccountScreen`` say it.
/// The other kinds are in the whole form.
enum NewAccountChoice: String, CaseIterable, Hashable, Sendable, Identifiable {
    case everyday, savings, card, wallet, funds, pension, home, loan, gold, crypto

    var id: String { rawValue }

    var kind: AccountKind {
        switch self {
        case .everyday: .cash
        case .savings: .savings
        case .card: .creditCard
        case .wallet: .wallet
        case .funds: .brokerage
        case .pension: .pensionFund
        case .home: .property
        case .loan: .loan
        case .gold: .metals
        case .crypto: .crypto
        }
    }

    var title: String {
        switch self {
        case .everyday: "Everyday"
        case .savings: "Savings"
        case .card: "A card"
        case .wallet: "Cash"
        case .funds: "Shares and funds"
        case .pension: "Pension fund"
        case .home: "Home"
        case .loan: "A loan"
        case .gold: "Gold"
        case .crypto: "Crypto"
        }
    }
}

/// A new account's fields (``AddAccountDetailsScreen``): the ones of the
/// whole form that matter first, and what it's worth today.
struct AddAccountDraft: Hashable, Sendable {
    var form: AccountForm
    /// What it's worth, or what's owed, as typed.
    var balance = ""

    /// Starts with the kind's defaults. What changes seldom is typed;
    /// shares, gold and coins come from their trades and files.
    init(_ choice: NewAccountChoice, residence: CountryCode?, currency: CurrencyCode, today: CalendarDate) {
        form = AccountForm(residence: residence, currency: currency, today: today)
        form.setKind(choice.kind)
        if form.offersTypedValues, !choice.kind.isInvestment { form.values = .typed }
    }

    /// Whether a loan is on the home, so that it's taken off its value.
    var isMortgage: Bool {
        get { form.kind == .mortgage }
        set { form.setKind(newValue ? .mortgage : .loan) }
    }

    /// Whether it asks what the account is worth.
    var asksBalance: Bool { form.offersTypedValues && form.values == .typed }

    /// Whether it asks who keeps it, which a home, gold and a wallet don't have.
    var asksBank: Bool { ![.property, .metals, .wallet].contains(form.kind) }

    /// The name it gets without one typed.
    var defaultName: String {
        switch form.kind {
        case .cash: "Everyday account"
        case .savings: "Savings"
        case .creditCard: "Card"
        case .wallet: "Wallet"
        case .brokerage: "Investments"
        case .pensionFund: "Pension fund"
        case .property: "Home"
        case .loan: "Loan"
        case .mortgage: "Mortgage"
        case .metals: "Gold"
        case .crypto: "Crypto"
        default: "Account"
        }
    }

    var name: String { form.trimmedName.isEmpty ? defaultName : form.trimmedName }

    /// Under the balance, or in its place: where its values come from next.
    var note: String {
        if form.kind == .wallet {
            return "Money from a cash machine goes into it. Count it again once a month: what’s gone was spent."
        }
        if asksBalance { return "Type it again whenever it changes, such as once a month." }
        switch form.kind {
        case .cash, .creditCard: return "Its transactions and its balance come from your bank’s files."
        default: return "Its trades and values come from its files."
        }
    }

    /// The account, with `id`.
    func account(id: AccountID, locale: Locale = .current) -> Account {
        var form = self.form
        form.name = name
        return form.account(id: id, locale: locale)
    }

    /// The first value of `account`, when it's asked for.
    func value(of account: Account, locale: Locale = .current) -> Valuation? {
        asksBalance ? valueForm(of: account, locale: locale).valuation(locale: locale) : nil
    }

    /// What stops adding it.
    func problems(locale: Locale = .current) -> [String] {
        var form = self.form
        form.name = name
        let problems = form.problems(locale: locale)
        guard asksBalance else { return problems }
        let account = form.account(id: "new", locale: locale)
        return problems + valueForm(of: account, locale: locale).problems(for: account, today: form.opened,
                                                                          locale: locale)
    }

    private func valueForm(of account: Account, locale: Locale) -> TypedValueForm {
        var value = TypedValueForm(new: account, on: account.opened, previous: nil, firstValue: nil, locale: locale)
        value.balance = balance
        return value
    }
}
