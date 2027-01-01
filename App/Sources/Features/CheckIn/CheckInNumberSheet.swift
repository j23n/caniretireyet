import Glance
import Model
import SwiftUI
import Tracker

/// One account's number in a check-in (UI.md, "Check-in"): what it's worth
/// and what moved, typed, or for one whose holdings are known what was paid
/// in, and *Confirm*. It's recorded on the check-in's date, with a backup
/// (`CheckInStore.record(_:for:)`).
struct CheckInNumberSheet: View {
    let missing: MissingNumber
    let account: Account
    /// The check-in before.
    let from: CalendarDate?
    /// Opens the import once the sheet is gone.
    let addFile: () -> Void

    @Environment(CheckInStore.self) private var checkIn
    @Environment(LibraryStore.self) private var library
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @State private var form: CheckInNumberForm
    @State private var isSaving = false
    @State private var problem: String?

    init(missing: MissingNumber, account: Account, from: CalendarDate?, addFile: @escaping () -> Void) {
        self.missing = missing
        self.account = account
        self.from = from
        self.addFile = addFile
        _form = State(initialValue: CheckInNumberForm(missing, of: account))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach(form.fields, id: \.self) { field in
                        FormNumberField(title: title(of: field), text: $form[field], prompt: field == .worth ? "" : "0",
                                        suffix: AmountFormat.symbol(for: account.currency, locale: locale),
                                        allowsNegative: field == .worth || field == .paidIn)
                    }
                    result
                } footer: {
                    if let problem {
                        Text(verbatim: problem)
                            .foregroundStyle(Palette.critical)
                    } else if missing.asks != .holdings {
                        AmountSentenceText(AmountSentence("Last: ") + CheckInWording.last(missing, account: account, locale: locale))
                            .privacySensitiveInFeedback()
                    }
                }
                Section {
                    Button("Add Its File Instead…", systemImage: AppSymbol.importData) {
                        addFile()
                        dismiss()
                    }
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
                    Button(form.isConfirmed ? "Confirm" : "Save") { save() }
                        .fontWeight(.semibold)
                        .keyboardShortcut(.defaultAction)
                        .disabled(isSaving || !library.canEdit || !form.isReady)
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 420, minHeight: 360)
        #else
        .presentationDetents([.medium, .large])
        #endif
    }

    /// What the amounts typed leave, or what it holds, which opens its prices.
    @ViewBuilder
    private var result: some View {
        switch missing.asks {
        case .worth:
            EmptyView()
        case .spending:
            amountRow("Spent", form.rest)
        case .interest:
            amountRow("Interest", form.rest, signed: true)
        case .markets:
            amountRow("Markets", form.rest, signed: true)
        case .holdings:
            NavigationLink {
                CheckInPriceListView()
            } label: {
                amountRow("What it holds on \(date)", form.number?.worth ?? missing.worth)
            }
            .accessibilityHint("Opens the prices")
        }
    }

    private var date: String { AmountFormat.shortDate(missing.date, locale: locale) }

    private func title(of field: CheckInNumberForm.Field) -> String {
        switch field {
        case .worth: account.kind.isLiability ? "Owed on \(date)" : "Worth on \(date)"
        case .cameIn: "Came in"
        case .movedOut: "Moved to your other accounts"
        case .paidIn:
            // A pension's statement can cover more than the check-in's month.
            missing.asks != .holdings && from.map { missing.last < $0 } == true
                ? "Paid in since \(AmountFormat.shortDate(missing.last, locale: locale))" : "Paid in"
        }
    }

    private func amountRow(_ title: String, _ amount: Decimal?, signed: Bool = false) -> some View {
        HStack {
            Text(verbatim: title)
            Spacer(minLength: Metrics.s)
            if let amount {
                AmountText(amount, currency: account.currency, signed: signed)
                    .fontWeight(.semibold)
                    .foregroundStyle(form.isReady ? Palette.ink : Palette.critical)
            } else {
                Text(verbatim: "—")
                    .foregroundStyle(Palette.secondaryInk)
            }
        }
        .foregroundStyle(Palette.ink)
    }

    private func save() {
        guard let number = form.number else { return }
        isSaving = true
        Task {
            do {
                try await checkIn.record(number, for: missing)
                dismiss()
            } catch {
                problem = LibraryStore.describe(error)
            }
            isSaving = false
        }
    }
}

#Preview("A number") {
    CheckInNumberSheet(
        missing: MissingNumber(account: "conto-fineco", date: "2026-10-31", last: "2026-09-30", asks: .spending,
                               worth: 4790),
        account: PreviewLibrary.library.accounts["conto-fineco"]
            ?? Account(id: "conto", name: "Conto", kind: .cash, currency: .eur, opened: "2020-01-01"),
        from: "2026-09-30", addFile: {})
        .previewEnvironment()
}
