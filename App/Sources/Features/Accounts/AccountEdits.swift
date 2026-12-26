import DeviceSync
import Model
import SwiftUI

/// A deletion on an account's pages, waiting for the user to confirm it.
enum AccountDeletion: Hashable {
    case account
    case valuation(ValuationKey)
    case trade(TradeKey)

    var buttonTitle: String {
        switch self {
        case .account: "Delete Account and Its History"
        case .valuation: "Delete Value"
        case .trade: "Delete Trade"
        }
    }
}

/// What an account's page, its values and its trades are asked to change
/// (``SwiftUICore/View/accountEdits(_:of:)`` shows and does it).
struct AccountEdits {
    /// The sheet that's open.
    var action: AccountAction?
    /// What waits for the user to confirm deleting it.
    var deletion: AccountDeletion?
    /// The question about what two devices changed that's open.
    var question: SyncQuestion?
    /// Why the last change failed, shown in an alert.
    var error: String?
}

extension View {
    /// Shows the sheets, the confirmation and the alert that `edits` asks
    /// for, and deletes what's confirmed; deleting the account closes the page.
    func accountEdits(_ edits: Binding<AccountEdits>, of account: Account) -> some View {
        modifier(AccountEditsModifier(edits: edits, account: account))
    }
}

private struct AccountEditsModifier: ViewModifier {
    @Binding var edits: AccountEdits
    let account: Account

    @Environment(LibraryStore.self) private var library
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale

    func body(content: Content) -> some View {
        content
            .sheet(item: $edits.action) { action in
                AccountActionSheet(action: action)
            }
            .syncQuestionSheet($edits.question)
            .confirmationDialog(title, isPresented: confirmsDeletion, titleVisibility: .visible,
                                presenting: edits.deletion) { deletion in
                Button(deletion.buttonTitle, role: .destructive) { delete(deletion) }
            } message: { deletion in
                Text(verbatim: message(deletion))
            }
            .alert("Couldn't change the account", isPresented: showsError, presenting: edits.error) { _ in
                Button("OK", role: .cancel) {}
            } message: { error in
                Text(error)
            }
    }

    /// Whether a deletion waits to be confirmed; dismissing the dialog drops it.
    private var confirmsDeletion: Binding<Bool> {
        Binding(get: { edits.deletion != nil }, set: { if !$0 { edits.deletion = nil } })
    }

    /// Whether the alert shows the error; dismissing it clears it.
    private var showsError: Binding<Bool> {
        Binding(get: { edits.error != nil }, set: { if !$0 { edits.error = nil } })
    }

    private var title: String {
        switch edits.deletion {
        case .account, nil: "Delete \(account.name)?"
        case .valuation: "Delete this value?"
        case .trade: "Delete this trade?"
        }
    }

    private func message(_ deletion: AccountDeletion) -> String {
        switch deletion {
        case .account:
            "This removes the account and all its values\(account.recordsTrades ? " and trades" : ""), as if it "
                + "never existed. It's for mistakes: to stop tracking an account, close it instead."
        case .valuation(let key):
            AccountValueNotes.deleteMessage(removing: key, in: library.library, locale: locale)
        case .trade(let key):
            TradeEditNotes.removal(of: key, in: library.library, locale: locale)
        }
    }

    private func delete(_ deletion: AccountDeletion) {
        Task {
            do {
                switch deletion {
                case .account:
                    try await library.deleteAccount(account.id)
                    dismiss()
                case .valuation(let key):
                    try library.removeValue(key)
                case .trade(let key):
                    try await library.removeTrade(key)
                }
            } catch {
                edits.error = LibraryStore.describe(error)
            }
        }
    }
}
