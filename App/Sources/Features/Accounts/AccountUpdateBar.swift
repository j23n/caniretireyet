import Model
import SwiftUI
import Tracker

/// Whether an account got anything new since its last value, on its page, and *Update* (UI.md,
/// "Update"); once it's updated today, what it got and *Undo*.
struct AccountUpdateBar: View {
    let account: Account

    @Environment(LibraryStore.self) private var library
    @Environment(AccountUpdateStore.self) private var updates
    @Environment(AppNavigation.self) private var navigation
    @Environment(\.locale) private var locale

    var body: some View {
        let today = CalendarDate.today()
        if let done = updates.done(on: today).first(where: { $0.account == account.id }) {
            AccountUpdateRow(done: done)
        } else {
            HStack(spacing: Metrics.m) {
                Text(verbatim: words(on: today))
                    .font(.app(.subheadline))
                    .foregroundStyle(Palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .privacySensitiveInFeedback()
                Spacer(minLength: Metrics.s)
                Button("Update") { navigation.update([account.id]) }
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(.capsule)
                    .disabled(!library.canEdit)
                    .accessibilityHint("Asks what’s new in this account")
            }
        }
    }

    /// "Anything new since 24 Dec?".
    private func words(on today: CalendarDate) -> String {
        guard let last = library.valuator.upToDateThrough(of: account.id, on: today) else { return "Nothing in it yet" }
        return last == today ? "Up to date" : "Anything new since \(UpdateWords(today: today, locale: locale).date(last))?"
    }
}
