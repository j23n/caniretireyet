import Model
import SwiftUI
import Tracker

/// Every value of an account that doesn't record trades (UI.md, "An
/// account's values"), which *See All* on its page opens. On the Mac they're
/// a table. Imported values are read-only (a wrong one can be deleted); a
/// typed one opens *Edit Value* (`TypedValueSheet`).
struct AccountValuesScreen: View {
    let id: AccountID

    @Environment(LibraryStore.self) private var library
    @Environment(AppNavigation.self) private var navigation
    @State private var edits = AccountEdits()

    var body: some View {
        if let account = library.account(id) {
            content(AccountDetailData(account: account, library: library.library, valuator: library.valuator,
                                      today: .today()))
                .personalNavigationTitle(account.name, hidden: "Values")
                #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                #endif
                .toolbar {
                    ToolbarItemGroup(placement: .primaryAction) {
                        if library.canSetBalance(account) {
                            Button {
                                navigation.show(.balance(id, nil))
                            } label: {
                                Label("Set Balance…", systemImage: "equal.circle")
                            }
                            .disabled(!library.canEdit)
                        } else if account.acceptsTypedValues, !account.isClosed {
                            Button {
                                edits.action = AccountAction(.updateValue, id)
                            } label: {
                                Label("Type a Past Value…", systemImage: "plus")
                            }
                            .disabled(!library.canEdit)
                        }
                        HideAmountsButton()
                    }
                }
                .accountEdits($edits, of: account)
        } else {
            ContentUnavailableView("This account no longer exists", systemImage: "questionmark.folder")
        }
    }

    private func isEditable(_ row: AccountValuationRow, _ data: AccountDetailData) -> Bool {
        data.isEditable(row) || library.isSetBalance(row.id)
    }

    #if os(macOS)
    /// One scrolling page: the table is as tall as its lines (`PageTable`).
    private func content(_ data: AccountDetailData) -> some View {
        ScrollView {
            Card {
                if data.valuations.isEmpty {
                    Text(data.noValuesText)
                        .foregroundStyle(Palette.secondaryInk)
                } else {
                    AccountValuationsTable(
                        rows: data.valuations, currency: data.currency,
                        showsMoneyInOut: data.valuationsShowMoneyInOut,
                        showsInterest: data.valuationsShowInterest,
                        editable: library.canEdit ? Set(data.valuations.filter { isEditable($0, data) }.map(\.id)) : [],
                        edit: { edits.action = AccountAction(.editValue($0), id) },
                        delete: { edits.deletion = .valuation($0) })
                }
                if let note = data.movedNote {
                    Text(note)
                        .font(.app(.caption))
                        .foregroundStyle(Palette.mutedInk)
                }
            } header: {
                SectionHeader("Values") {
                    Text(data.account.acceptsTypedValues
                        ? data.valuesSource + " Double-click a typed value to edit it." : data.valuesSource)
                        .font(.app(.caption))
                        .foregroundStyle(Palette.mutedInk)
                }
            }
            .padding(Metrics.xl)
            .frame(maxWidth: 920, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(Palette.page)
    }
    #else
    private func content(_ data: AccountDetailData) -> some View {
        List {
            Section {
                if data.valuations.isEmpty {
                    Text(data.noValuesText)
                        .foregroundStyle(Palette.secondaryInk)
                }
                ForEach(data.valuations) { row in
                    self.row(row, data)
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button {
                                edits.deletion = .valuation(row.id)
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                            .tint(Palette.critical)
                        }
                }
            } header: {
                Text("Values")
            } footer: {
                if !data.valuations.isEmpty {
                    Text(data.valuesSource
                        + (data.account.acceptsTypedValues ? " Tap a typed value to change it, or swipe a "
                            + "wrong one to delete it." : " Swipe a wrong one to delete it.")
                        + (data.movedNote.map { " " + $0 } ?? ""))
                }
            }
        }
    }

    /// A typed value opens *Edit Value* when tapped; an imported one is
    /// read-only.
    @ViewBuilder
    private func row(_ row: AccountValuationRow, _ data: AccountDetailData) -> some View {
        if isEditable(row, data) {
            Button {
                edits.action = AccountAction(.editValue(row.id), id)
            } label: {
                AccountValuationListRow(row: row, currency: data.currency)
            }
        } else {
            AccountValuationListRow(row: row, currency: data.currency)
        }
    }
    #endif
}

/// A valuation's value in the account's currency, else (a price or rate
/// missing) what could be valued, in the base currency.
struct AccountValuationValue: View {
    let row: AccountValuationRow
    let currency: CurrencyCode

    var body: some View {
        if let amount = row.amount {
            AmountText(amount, currency: currency, precision: .cents)
        } else {
            AmountText(row.value, precision: .cents)
        }
    }
}

#if os(iOS)
/// One valuation in the iPhone list: date and note, value, and what was saved,
/// or for a cash or savings value that records them, money in and out,
/// interest and what moved between your own accounts.
private struct AccountValuationListRow: View {
    let row: AccountValuationRow
    let currency: CurrencyCode

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Metrics.m) {
            VStack(alignment: .leading, spacing: 2) {
                Text(AmountFormat.mediumDate(row.valuation.date))
                    .foregroundStyle(Palette.ink)
                    .privacySensitiveInFeedback()
                if let note = row.valuation.note {
                    Text(note)
                        .font(.app(.caption))
                        .foregroundStyle(Palette.secondaryInk)
                        .lineLimit(2)
                        .privacySensitiveInFeedback()
                }
            }
            Spacer(minLength: Metrics.s)
            VStack(alignment: .trailing, spacing: 2) {
                AccountValuationValue(row: row, currency: currency)
                    .foregroundStyle(Palette.ink)
                if row.recordsMoneyInOut {
                    moneyInOut
                } else {
                    savedText
                }
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    /// "in 3.400,00 € out 2.554,65 €", the interest, and "moved −1.150,00 €".
    @ViewBuilder
    private var moneyInOut: some View {
        HStack(spacing: 4) {
            Text("in")
                .foregroundStyle(Palette.secondaryInk)
            AmountText(row.valuation.moneyIn ?? 0, currency: currency, precision: .cents)
            Text("out")
                .foregroundStyle(Palette.secondaryInk)
            AmountText(row.valuation.moneyOut ?? 0, currency: currency, precision: .cents)
        }
        .font(.app(.caption))
        if let interest = row.valuation.interest, interest != 0 {
            HStack(spacing: 4) {
                Text("interest")
                    .foregroundStyle(Palette.secondaryInk)
                DeltaText(interest, currency: currency, precision: .automatic, showsArrow: false)
            }
            .font(.app(.caption))
        }
        if let moved = row.moved {
            HStack(spacing: 4) {
                Text("moved")
                    .foregroundStyle(Palette.secondaryInk)
                DeltaText(moved, currency: currency, precision: .automatic, showsArrow: false)
            }
            .font(.app(.caption))
        }
    }

    @ViewBuilder
    private var savedText: some View {
        if let saved = row.saved {
            if saved != 0 {
                HStack(spacing: 4) {
                    Text("saved")
                        .foregroundStyle(Palette.secondaryInk)
                    DeltaText(saved, currency: currency, precision: .automatic, showsArrow: false)
                }
                .font(.app(.caption))
            }
        } else {
            Text("saved unknown")
                .font(.app(.caption))
                .foregroundStyle(Palette.mutedInk)
        }
    }
}
#endif

#if os(macOS)
/// The valuations as a table on the Mac: date, value, saved and note,
/// and for a cash or savings account (`showsMoneyInOut`) money in, money
/// out, the interest (a savings account's, `showsInterest`) and what moved
/// between your own accounts. As tall as its lines, so the page scrolls
/// them (`PageTable`). Double-click (or the context menu) edits a typed
/// value (`editable`); the context menu deletes any.
private struct AccountValuationsTable: View {
    let rows: [AccountValuationRow]
    let currency: CurrencyCode
    let showsMoneyInOut: Bool
    let showsInterest: Bool
    /// The values *Edit Value* can change: typed ones.
    let editable: Set<ValuationKey>
    let edit: (ValuationKey) -> Void
    let delete: (ValuationKey) -> Void

    private enum Columns {
        static let date = PageTableColumn(min: 100, max: 120)
        static let value = PageTableColumn(min: 100, max: 160, alignment: .trailing)
        static let saved = PageTableColumn(min: 90, max: 140, alignment: .trailing)
        static let amount = PageTableColumn(min: 80, max: 130, alignment: .trailing)
        static let note = PageTableColumn(min: 0, max: .infinity)
    }

    var body: some View {
        PageTable(rows, open: { key in if editable.contains(key) { edit(key) } }) {
            Text("Date").pageTableColumn(Columns.date)
            Text("Value").pageTableColumn(Columns.value)
            Text("Saved").pageTableColumn(Columns.saved)
            if showsMoneyInOut {
                Text("In").pageTableColumn(Columns.amount)
                Text("Out").pageTableColumn(Columns.amount)
                if showsInterest {
                    Text("Interest").pageTableColumn(Columns.amount)
                }
                Text("Moved").pageTableColumn(Columns.amount)
            }
            Text("Note").pageTableColumn(Columns.note)
        } row: { row in
            Text(AmountFormat.mediumDate(row.valuation.date))
                .monospacedDigit()
                .privacySensitiveInFeedback()
                .pageTableColumn(Columns.date)
            AccountValuationValue(row: row, currency: currency)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .pageTableColumn(Columns.value)
            AccountValuationSavedCell(row: row, currency: currency)
                .pageTableColumn(Columns.saved)
            if showsMoneyInOut {
                AccountValuationAmountCell(amount: row.valuation.moneyIn, currency: currency)
                    .pageTableColumn(Columns.amount)
                AccountValuationAmountCell(amount: row.valuation.moneyOut, currency: currency)
                    .pageTableColumn(Columns.amount)
                if showsInterest {
                    AccountValuationAmountCell(amount: row.valuation.interest, currency: currency, signed: true)
                        .pageTableColumn(Columns.amount)
                }
                AccountValuationAmountCell(amount: row.moved, currency: currency, signed: true)
                    .pageTableColumn(Columns.amount)
            }
            Text(row.valuation.note ?? "")
                .foregroundStyle(Palette.secondaryInk)
                .privacySensitiveInFeedback()
                .pageTableColumn(Columns.note)
        } menu: { row in
            if editable.contains(row.id) {
                Button("Edit Value…") { edit(row.id) }
            }
            Button("Delete Value…", role: .destructive) { delete(row.id) }
        }
    }
}

/// An amount in the Mac's table of values, empty when it isn't recorded:
/// money in or out, or with a sign, the interest or what moved.
private struct AccountValuationAmountCell: View {
    let amount: Decimal?
    let currency: CurrencyCode
    var signed = false

    var body: some View {
        Group {
            if let amount {
                if signed {
                    DeltaText(amount, currency: currency, precision: .automatic, showsArrow: false)
                } else {
                    AmountText(amount, currency: currency, precision: .cents)
                }
            } else {
                Text("")
            }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
    }
}

private struct AccountValuationSavedCell: View {
    let row: AccountValuationRow
    let currency: CurrencyCode

    var body: some View {
        Group {
            if let saved = row.saved {
                DeltaText(saved, currency: currency, precision: .automatic, showsArrow: false)
            } else {
                Text("Unknown")
                    .foregroundStyle(Palette.mutedInk)
            }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
    }
}
#endif

#Preview("Savings with interest") {
    NavigationStack { AccountValuesScreen(id: "conto-deposito").appDestinations() }.previewEnvironment()
}

#Preview("Current account with money in and out") {
    NavigationStack { AccountValuesScreen(id: "conto-fineco").appDestinations() }.previewEnvironment()
}
