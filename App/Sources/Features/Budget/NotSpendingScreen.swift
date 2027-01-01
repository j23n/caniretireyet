import Model
import SwiftUI
import Tracker

/// What a transaction was that wasn't spending (UI.md, "Sorting"): income,
/// tax, money moved between the person's accounts, a one-off, or one that
/// doesn't count.
struct NotSpendingScreen: View {
    let line: BankLine
    let account: Account
    let canRemember: Bool
    let save: (MonthLineEdit) throws -> Void

    @Environment(LibraryStore.self) private var library
    @Environment(\.locale) private var locale
    @State private var kind: StatementClass?
    @State private var other: AccountID?
    @State private var note: String
    @State private var remembers = false
    @State private var error: String?
    @FocusState private var isEditingNote: Bool

    init(line: BankLine, account: Account, canRemember: Bool, save: @escaping (MonthLineEdit) throws -> Void) {
        self.line = line
        self.account = account
        self.canRemember = canRemember
        self.save = save
        _kind = State(initialValue: line.statementClass == .spending ? nil : line.statementClass)
        _other = State(initialValue: line.statementClass == .transfer ? line.otherAccount : nil)
        _note = State(initialValue: line.note ?? "")
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.m) {
                Card {
                    VStack(alignment: .leading, spacing: Metrics.xs) {
                        TransactionHead(line: line, account: account)
                        Text(verbatim: "\(AmountFormat.mediumDate(line.date, locale: locale)) · \(account.name)")
                            .font(.app(.subheadline))
                            .foregroundStyle(Palette.secondaryInk)
                            .privacySensitiveInFeedback()
                    }
                }
                Card {
                    StatementClassButtons(selection: $kind,
                                          classes: MonthText.classes(recordsInterest: account.kind.recordsInterest)
                                              .filter { $0 != .spending })
                    if kind == .transfer {
                        OtherAccountPicker(other: $other, line: line)
                    } else if kind == .ignore {
                        Text("""
                            Left out of spending and income, such as money you paid for someone who paid you back.
                            """)
                            .font(.app(.caption))
                            .foregroundStyle(Palette.secondaryInk)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Card {
                    TextField("Note (optional)", text: $note, axis: .vertical)
                        .textFieldStyle(.plain)
                        .focused($isEditingNote)
                        .typedFieldOutline(isFocused: isEditingNote)
                    if canRemember {
                        Toggle("Remember it for the next import", isOn: $remembers)
                            .toggleStyle(.rowSwitch)
                    }
                }
                if let error {
                    Text(verbatim: error)
                        .font(.app(.footnote))
                        .foregroundStyle(Palette.critical)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Button(action: confirm) { Text("Confirm").frame(maxWidth: .infinity) }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .disabled(kind == nil)
            }
            .disabled(!library.canEdit)
            .padding(Metrics.l)
        }
        .background(Palette.page)
        .navigationTitle("Not spending")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .scrollDismissesKeyboard(.interactively)
        #endif
    }

    private func confirm() {
        guard let kind else { return }
        var edit = MonthLineEdit(line)
        edit.statementClass = kind
        edit.other = other
        edit.note = note
        edit.remembers = remembers && canRemember
        do {
            try save(edit)
        } catch {
            self.error = LibraryStore.describe(error)
        }
    }
}
