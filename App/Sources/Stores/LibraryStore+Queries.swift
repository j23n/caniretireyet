import Foundation
import Model
import Tracker

/// Read-only shortcuts that many screens need. Everything here is computed
/// from ``LibraryStore/library``, so views that use them update when the
/// library changes.
extension LibraryStore {
    var settings: LibrarySettings { library.settings }

    /// The currency net worth is reported in.
    var baseCurrency: CurrencyCode { library.settings.baseCurrency }

    /// The currency the screens show amounts in (the environment's
    /// `baseCurrency`): the library's, once it's loaded. Before that, ISO
    /// 4217's "no currency", not one made up: no screen shown then (opening,
    /// onboarding) shows an amount.
    var shownCurrency: CurrencyCode { phase == .ready ? baseCurrency : .noCurrency }
}

extension CurrencyCode {
    /// ISO 4217's code for no currency (`XXX`): the environment's base
    /// currency until a library is loaded.
    static let noCurrency: CurrencyCode = "XXX"
}

extension LibraryStore {
    /// Whether the library has no accounts yet (a new library).
    var hasNoAccounts: Bool { library.accounts.isEmpty }

    /// The day files were last added, or a value was last typed.
    var lastAddedDay: CalendarDate? { records.lastAdded }

    /// Whether you can say what an account is worth, in place of adding its
    /// files: not for a wallet, whose cash is counted, nor for one whose
    /// trades say what it holds.
    func takesTypedValue(_ account: Account) -> Bool {
        account.kind != .wallet && !account.isClosed && (!account.recordsTrades || library.trades(for: account.id).isEmpty)
    }

    /// Whether an account's balance can be set where its transactions don't
    /// lead to it: one with a bank's files.
    func canSetBalance(_ account: Account) -> Bool {
        account.kind.hasStatements && account.valuationMode == .balance && !account.isClosed
            && !records.coverage(of: account.id).isEmpty
    }

    /// Whether a value is a balance that was set that way.
    func isSetBalance(_ value: ValuationKey) -> Bool { records.typedValues[value]?.isCorrection == true }

    /// The date of the most recent check-in, if any.
    var latestCheckIn: CalendarDate? { library.latestCheckInDate }

    /// The date plans start from and Progress reports on: the latest
    /// value's (`PlanDocument.startDate(in:today:)`), or today before the first one. Never after today, so a
    /// value dated in the future by mistake (`9999-12-31`) doesn't move
    /// them there.
    var asOfDate: CalendarDate {
        let today = CalendarDate.today()
        guard let latest = library.latestValuationDate else { return today }
        return min(latest, today)
    }

    // MARK: Accounts

    func account(_ id: AccountID) -> Account? { library.accounts[id] }

    /// A new account ID made from a display name, unique in the library and
    /// among the accounts that couldn't be read.
    func newAccountID(for name: String) -> AccountID {
        let unloaded = unreadable("account").map(AccountID.init(rawValue:))
        return AccountID.make(from: name, existing: Array(library.accounts.keys) + unloaded)
    }

    /// A new instrument ID made from a display name, unique in the library
    /// and among the instruments that couldn't be read.
    func newInstrumentID(for name: String) -> InstrumentID {
        let unloaded = unreadable("instrument").map(InstrumentID.init(rawValue:))
        return InstrumentID.make(from: name, existing: Array(library.instruments.keys) + unloaded)
    }

    /// The IDs of the accounts, plans and so on that a newer version of the app
    /// wrote and this one can't read. New IDs avoid theirs, so a new one never
    /// takes the place of something that an update of the app would show.
    func unreadable(_ kind: String) -> [String] {
        unreadable.filter { $0.hasPrefix(kind + ":") }.map { String($0.dropFirst(kind.count + 1).prefix { $0 != "|" }) }
    }

    // MARK: Plans

    /// Plans sorted by name, the main plan first.
    var sortedPlans: [PlanDocument] {
        let main = library.settings.mainPlan
        func rank(_ plan: PlanDocument) -> Int { plan.id == main ? 0 : 1 }
        return library.plans.values.sorted { (rank($0), $0.name, $0.id) < (rank($1), $1.name, $1.id) }
    }

    /// The plan shown on Today (`mainPlan` in `library.json`).
    var mainPlan: PlanDocument? {
        library.settings.mainPlan.flatMap { library.plans[$0] }
    }

    /// Whether a new plan should become the main plan: none is set, or the
    /// one set is gone. A main plan that this version can't read is kept: an
    /// update of the app shows it.
    var needsMainPlan: Bool {
        guard let main = library.settings.mainPlan else { return true }
        return library.plans[main] == nil && !unreadable("plan").contains(main.rawValue)
    }

    /// A new plan ID made from a display name, unique in the library and
    /// among the plans that couldn't be read.
    func newPlanID(for name: String) -> PlanID {
        let unloaded = unreadable("plan").map(PlanID.init(rawValue:))
        return PlanID.make(from: name, existing: Array(library.plans.keys) + unloaded)
    }
}

extension Sequence where Element == Account {
    /// In the order lists and the check-in use: by group, then name.
    func sortedForDisplay() -> [Account] {
        sorted { ($0.group, $0.name.lowercased(), $0.id) < ($1.group, $1.name.lowercased(), $1.id) }
    }
}

extension Sequence where Element == Instrument {
    /// In the order lists and pickers use: by name, then ID.
    func sortedForDisplay() -> [Instrument] {
        sorted { ($0.name.lowercased(), $0.id) < ($1.name.lowercased(), $1.id) }
    }
}
