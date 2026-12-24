import Model
import SwiftUI
import Tracker

extension PlanLastTwelveMonths.Tile.Kind {
    /// Lilac for the savings rate, mint for what was saved, sky for what
    /// came in, peach for what was spent.
    var tint: TileTint {
        switch self {
        case .savingsRate: .lilac
        case .saved: .mint
        case .cameIn: .sky
        case .spent: .peach
        }
    }

    /// 🐷 💰 💶 🛒, the banknotes `currency`'s.
    func emoji(in currency: CurrencyCode) -> String {
        switch self {
        case .savingsRate: "🐷"
        case .saved: "💰"
        case .cameIn: AmountFormat.banknotes(currency)
        case .spent: "🛒"
        }
    }
}

/// So far's cards on money in and out, folded into one while none is
/// recorded (UI.md, "So far"): what records it, with *Open Accounts*.
struct PlanMoneyInOutEmptyCard: View {
    @Environment(LibraryStore.self) private var library
    @Environment(AppNavigation.self) private var navigation

    var body: some View {
        Card {
            Text("Each check-in records the money that came into and went out of your cash and savings accounts, "
                + "from their second value on. Your savings rate and your money in and out show here from then.")
                .font(Font.app(.subheadline))
                .foregroundStyle(Palette.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
            if navigation.layout == .tabs || firstMoneyAccount != nil {
                Button {
                    if let account = firstMoneyAccount { navigation.showAccount(account) } else { navigation.showAccounts() }
                } label: {
                    Label("Open Accounts", systemImage: AppSymbol.accounts)
                }
                .buttonStyle(.borderless)
                .font(Font.app(.footnote))
            }
        } header: {
            SectionHeader("Money in and out")
        }
    }

    /// The account whose detail opens over *All Accounts* in the sidebar
    /// layout: the first open cash or savings account.
    private var firstMoneyAccount: AccountID? {
        library.library.accounts.values.filter { $0.kind.recordsMoneyInOut && !$0.isClosed }.map(\.id).sorted().first
    }
}

#Preview("No money in and out") {
    ScrollView {
        PlanMoneyInOutEmptyCard()
            .padding()
    }
    .background(Palette.page)
    .previewEnvironment()
}

/// In place of So far's cards on money in and out while a savings or
/// investment account has a typed value that lacks what moved (UI.md, "So far";
/// `Library.accountsTurningOffTrends`): why they're off, and those
/// accounts, each opening its page.
struct PlanTrendsOffCard: View {
    let accounts: [Account]

    @Environment(AppNavigation.self) private var navigation

    var body: some View {
        Card {
            Text("Your savings rate and your money in and out are built on what came in, what went out and what "
                + "you added. Some values typed for these accounts don't say what moved since the one before, "
                + "so they're off.")
                .font(Font.app(.subheadline))
                .foregroundStyle(Palette.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(accounts) { account in
                Button {
                    navigation.showAccount(account.id)
                } label: {
                    Label(account.name, systemImage: AppSymbol.accounts)
                        .privacySensitiveInFeedback()
                }
                .buttonStyle(.borderless)
                .font(Font.app(.subheadline))
            }
            Text("To turn it on, open each account and tap its typed values to add what moved, or set its Values "
                + "to From imported files and import its statements.")
                .font(Font.app(.footnote))
                .foregroundStyle(Palette.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
        } header: {
            SectionHeader("Money in and out is off")
        }
    }
}
