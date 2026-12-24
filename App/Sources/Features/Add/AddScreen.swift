import Model
import SwiftUI
import Tracker

/// What the "+" of the new design opens, as a sheet (UI.md, "Adding"): a
/// tile for each thing to add, and the month to finish.
struct AddScreen: View {
    @Environment(LibraryStore.self) private var library
    @Environment(CheckInStore.self) private var checkIn
    @Environment(AppNavigation.self) private var navigation
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let status = checkIn.status
        let choices = AddChoice.allCases.filter { $0.isOffered(in: library.library, on: .today()) }
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.l) {
                VStack(spacing: 6) {
                    // The first one is as wide as two, so that no gap is left.
                    if choices.count.isMultiple(of: 2) {
                        grid(choices)
                    } else {
                        grid(Array(choices.prefix(1)), columns: 1)
                        grid(Array(choices.dropFirst()))
                    }
                }
                .disabled(!library.canEdit)
                Button { navigation.finishMonth() } label: {
                    Text(verbatim: CalmWords.checkIn(status, locale: locale)).frame(maxWidth: .infinity)
                }
                .buttonStyle(.calm(CalmWords.finishesMonth(status) ? .main : .quiet))
            }
            .padding(Metrics.l)
        }
        .background(Palette.page)
        .navigationTitle("Add")
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
            }
        }
        .navigationDestination(for: AddChoice.self) { AddAccountChoiceScreen(choice: $0) }
        .navigationDestination(for: AddCashPage.self) { AddCashPageScreen(page: $0) { dismiss() } }
        #if os(macOS)
        .frame(minWidth: 440, idealWidth: 480, minHeight: 520, idealHeight: 640)
        #endif
    }

    private func grid(_ choices: [AddChoice], columns: Int = 2) -> some View {
        let count = dynamicTypeSize.isAccessibilitySize ? 1 : columns
        let rows = stride(from: 0, to: choices.count, by: count).map { start in
            Array(choices[start..<min(start + count, choices.count)])
        }
        return VStack(spacing: 6) {
            ForEach(rows, id: \.self) { row in
                HStack(spacing: 6) {
                    ForEach(row) { button($0) }
                }
                // A row's tiles are as tall as its tallest.
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// With several accounts it asks which one first.
    @ViewBuilder
    private func button(_ choice: AddChoice) -> some View {
        let accounts = choice.accounts(in: library.library, on: .today())
        if accounts.count > 1 {
            NavigationLink(value: choice) { tile(choice) }
                .buttonStyle(.plain)
        } else if choice == .cash {
            NavigationLink(value: accounts.first.map { AddCashPage.pay($0.id) } ?? .newWallet) { tile(choice) }
                .buttonStyle(.plain)
        } else {
            Button { navigation.add(choice, to: accounts.first?.id) } label: { tile(choice) }
                .buttonStyle(.plain)
        }
    }

    private func tile(_ choice: AddChoice) -> some View {
        let tint = BlockTint(choice.color)
        let shape = RoundedRectangle(cornerRadius: Calm.cardRadius, style: .continuous)
        return VStack(alignment: .leading, spacing: Metrics.xs) {
            Text(verbatim: choice.emoji)
                .font(.app(.largeTitle))
                .accessibilityHidden(true)
            Spacer(minLength: Metrics.s)
            Text(verbatim: choice.title)
                .font(.app(.title3).bold())
            Text(verbatim: choice.detail)
                .font(.app(.callout))
        }
        .multilineTextAlignment(.leading)
        .foregroundStyle(tint.ink)
        .padding(Metrics.l)
        .frame(maxWidth: .infinity, minHeight: 150, maxHeight: .infinity, alignment: .leading)
        .background(tint.surface, in: shape)
        .contentShape(shape)
        .accessibilityElement(children: .combine)
    }
}

/// *Paid in cash* on its own, as a sheet: the page of the one wallet there
/// is, a new one's, or first which wallet it was.
struct AddCashScreen: View {
    @Environment(LibraryStore.self) private var library
    @Environment(\.dismiss) private var dismiss
    /// The wallets when it opened: one made here goes on where it is.
    @State private var wallets: [AccountID]?

    var body: some View {
        let wallets = wallets ?? AddChoice.cash.accounts(in: library.library, on: .today()).map(\.id)
        Group {
            if wallets.count > 1 {
                AddAccountChoiceScreen(choice: .cash)
            } else {
                AddCashPageScreen(page: wallets.first.map { .pay($0) } ?? .newWallet) { dismiss() }
            }
        }
        .onAppear { self.wallets = wallets }
        .navigationDestination(for: AddCashPage.self) { AddCashPageScreen(page: $0) { dismiss() } }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
            }
        }
        #if os(macOS)
        .frame(minWidth: 440, idealWidth: 480, minHeight: 520, idealHeight: 640)
        #endif
    }
}

/// Where *Paid in cash* leads, inside the sheet.
private enum AddCashPage: Hashable {
    case pay(AccountID), newWallet
}

private struct AddCashPageScreen: View {
    let page: AddCashPage
    let close: () -> Void

    var body: some View {
        switch page {
        case .pay(let id): CashPaymentScreen(id: id, close: close)
        case .newWallet: AddWalletAndPayScreen(close: close)
        }
    }
}

/// A wallet to pay from, made first, and then what was paid.
private struct AddWalletAndPayScreen: View {
    let close: () -> Void

    @State private var wallet: AccountID?

    var body: some View {
        if let wallet {
            CashPaymentScreen(id: wallet, close: close)
        } else {
            AddAccountDetailsScreen(choice: .wallet, close: close, added: { wallet = $0 })
        }
    }
}

/// Which account a balance, a trade or something paid in cash is for.
private struct AddAccountChoiceScreen: View {
    let choice: AddChoice

    @Environment(LibraryStore.self) private var library
    @Environment(AppNavigation.self) private var navigation

    var body: some View {
        ScrollView {
            VStack(spacing: Metrics.xs) {
                ForEach(choice.accounts(in: library.library, on: .today())) { account in
                    row(account).privacySensitiveInFeedback()
                }
            }
            .calmCard()
            .padding(Metrics.l)
        }
        .background(Palette.page)
        .navigationTitle("Which account?")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    @ViewBuilder
    private func row(_ account: Account) -> some View {
        let emoji = AccountsHomeWords.emoji(account.kind)
        let tint = BlockTint(AccountsHomeWords.color(account.kind))
        let detail = account.institution.map { AmountSentence($0) }
        if choice == .cash {
            NavigationLink(value: AddCashPage.pay(account.id)) {
                CalmRowLabel(title: account.name, emoji: emoji, tint: tint, detail: detail)
            }
            .buttonStyle(.plain)
        } else {
            CalmRow(account.name, emoji: emoji, tint: tint, detail: detail) { navigation.add(choice, to: account.id) }
        }
    }
}

#Preview("Add") {
    NavigationStack { AddScreen() }.previewEnvironment()
}

#Preview("A balance, of which account") {
    NavigationStack { AddAccountChoiceScreen(choice: .balance) }.previewEnvironment()
}
