import Glance
import Model
import SwiftUI
import Tracker

/// One account's estimate in a check-in (UI.md, "Check-in"): what it stands
/// on, and its amounts to type over. *That's Right* records it as it is,
/// *Save* what was typed, on the check-in's date and with a backup
/// (`CheckInStore.confirm(_:)`).
struct CheckInNumberSheet: View {
    let estimate: AccountEstimate
    let account: Account
    /// Opens the import once the sheet is gone.
    let addFile: () -> Void
    /// Opens the trades' month once the sheet is gone.
    let openTrades: (BrokerageRoute) -> Void

    @Environment(CheckInStore.self) private var checkIn
    @Environment(LibraryStore.self) private var library
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @State private var form: CheckInNumberForm
    @State private var isSaving = false
    @State private var problem: String?

    init(estimate: AccountEstimate, account: Account, addFile: @escaping () -> Void,
         openTrades: @escaping (BrokerageRoute) -> Void) {
        self.estimate = estimate
        self.account = account
        self.addFile = addFile
        self.openTrades = openTrades
        _form = State(initialValue: CheckInNumberForm(estimate, of: account))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach(form.fields, id: \.self) { field in
                        FormNumberField(title: title(of: field), text: binding(field), prompt: "0",
                                        suffix: AmountFormat.symbol(for: account.currency, locale: locale),
                                        allowsNegative: field == .worth || field == .paidIn)
                    }
                    if estimate.recordsTrades {
                        amountRow(worthTitle, form.number(locale: locale)?.worth ?? estimate.worth)
                    }
                    if let moved = form.moved(locale: locale), moved.rounded(scale: 0) != 0 {
                        amountRow("Moved between your accounts", moved, signed: true)
                    }
                } header: {
                    AmountSentenceText(CheckInWording.why(estimate, account: account, locale: locale))
                        .textCase(nil)
                        .privacySensitiveInFeedback()
                } footer: {
                    if let problem {
                        Text(verbatim: problem)
                            .foregroundStyle(Palette.critical)
                    } else if let footer {
                        Text(verbatim: footer)
                    }
                }
                Section {
                    Button("Add Its File…") {
                        addFile()
                        dismiss()
                    }
                    if estimate.recordsTrades {
                        Button("Add Its Trades…") {
                            openTrades(BrokerageRoute(account: account.id, from: checkIn.groups?.from,
                                                      through: estimate.date))
                            dismiss()
                        }
                    }
                } footer: {
                    Text("A file replaces the estimate too.")
                }
            }
            .formStyle(.grouped)
            .personalNavigationTitle(account.name, hidden: "An account")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .disabled(isSaving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(form.isAsEstimated ? "That's Right" : "Save") { save() }
                        .fontWeight(.semibold)
                        .keyboardShortcut(.defaultAction)
                        .disabled(isSaving || !library.canEdit || form.number(locale: locale) == nil)
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 420, minHeight: 440)
        #else
        .presentationDetents([.medium, .large])
        #endif
    }

    private var worthTitle: String {
        let date = AmountFormat.shortDate(estimate.date, locale: locale)
        return account.kind.isLiability ? "Owed on \(date)" : "Worth on \(date)"
    }

    private func title(of field: CheckInNumberForm.Field) -> String {
        switch field {
        case .worth: worthTitle
        case .cameIn: "Came in"
        case .spent: "Spent"
        case .tax: "Tax"
        case .interest: "Interest"
        case .paidIn: "Paid in"
        }
    }

    private var footer: String? {
        if estimate.moves == .moneyInOut, form.fields.contains(.spent), !form.typed.contains(.spent) {
            return "What was spent follows the balance until you type it."
        }
        if estimate.recordsTrades { return "What it holds is worth its latest prices." }
        return account.kind.isLiability ? AmountInput.debtBalanceFooter : nil
    }

    private func amountRow(_ title: String, _ amount: Decimal, signed: Bool = false) -> some View {
        HStack {
            Text(verbatim: title)
                .foregroundStyle(Palette.secondaryInk)
            Spacer(minLength: Metrics.s)
            AmountText(amount, currency: account.currency, signed: signed)
        }
    }

    private func binding(_ field: CheckInNumberForm.Field) -> Binding<String> {
        Binding { form.texts[field] ?? "" } set: { form.type($0, in: field, locale: locale) }
    }

    private func save() {
        guard let number = form.number(locale: locale), !isSaving else { return }
        isSaving = true
        Task {
            do {
                try await checkIn.confirm(number)
                dismiss()
            } catch {
                problem = LibraryStore.describe(error)
            }
            isSaving = false
        }
    }
}

#Preview("An estimate") {
    CheckInNumberSheet(
        estimate: AccountEstimate(account: "conto-fineco", date: "2026-10-31", last: "2026-09-30", basis: .usualMonth,
                                  moves: .moneyInOut, opening: 4790, worth: 4900, cameIn: 3400, spent: 2140,
                                  tax: 0),
        account: PreviewLibrary.library.accounts["conto-fineco"]
            ?? Account(id: "conto", name: "Conto", kind: .cash, currency: .eur, opened: "2020-01-01"),
        addFile: {}, openTrades: { _ in })
        .previewEnvironment()
}
