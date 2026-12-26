import Model
import SwiftUI
import Tracker

/// The time since the last check-in (UI.md, "Month by month"): where every
/// open account stands in it.
@MainActor
struct MonthSoFar {
    /// The check-in it leads to, which names it.
    let nextCheckIn: CalendarDate
    let standings: [AccountStanding]
    /// The lines of each account that has some: the part of its month that
    /// has something to check, else its latest.
    let months: [AccountID: AccountMonth]
    /// The accounts that hold what the app can price, without anything new:
    /// one tap says there were no transactions in any of them.
    let withoutTransactions: [AccountID]

    init(library: LibraryStore, nextCheckIn: CalendarDate, today: CalendarDate) {
        self.nextCheckIn = nextCheckIn
        let valuator = library.valuator
        let from = library.library.checkInDates.last { $0 < nextCheckIn }
        let standings = valuator.accountStandings(after: from, through: today)
        self.standings = standings
        months = Dictionary(uniqueKeysWithValues: standings.compactMap { standing in
            guard library.account(standing.account)?.hasMoneyMonths == true,
                  let last = library.library.accountMonth(of: standing.account, through: nextCheckIn) else { return nil }
            let parts = (library.library.partsBetweenCheckIns(of: standing.account, after: from, before: nextCheckIn)
                + [last]).filter { !$0.lines.isEmpty }
            return (parts.first { !$0.status.isDone } ?? parts.last).map { (standing.account, $0) }
        })
        withoutTransactions = standings.filter { standing in
            standing.state == .old && standing.last != nil && library.account(standing.account).map {
                $0.updateQuestion(latest: valuator.latestValuation(for: $0.id, onOrBefore: today)) == .transactions
            } ?? false
        }.map(\.account)
    }

    /// Those that need something, in their order.
    var toUpdate: [AccountID] { standings.filter { !$0.isUpToDate }.map(\.account) }

    /// "1 of 5 up to date".
    var progress: String {
        let done = standings.count(where: \.isUpToDate)
        return done == standings.count ? "All up to date" : "\(done) of \(standings.count) up to date"
    }
}

/// *December so far*: a row for each account, with what it still needs, and
/// one tap for all those without transactions.
struct MonthSoFarSection: View {
    let nextCheckIn: CalendarDate

    @Environment(LibraryStore.self) private var library
    @Environment(AccountUpdateStore.self) private var updates
    @Environment(\.locale) private var locale

    var body: some View {
        let today = CalendarDate.today()
        let month = MonthSoFar(library: library, nextCheckIn: nextCheckIn, today: today)
        let done = Dictionary(updates.done(on: today).map { ($0.account, $0) }, uniquingKeysWith: { $1 })
        VStack(alignment: .leading, spacing: Metrics.s) {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: "\(AmountFormat.monthName(nextCheckIn, locale: locale)) so far")
                    .font(.pageHeading)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: Metrics.s)
                Text(verbatim: month.progress)
                    .font(.app(.subheadline).weight(.semibold))
                    .foregroundStyle(month.toUpdate.isEmpty ? Palette.good : Palette.secondaryInk)
            }
            CardRows {
                ForEach(month.standings) { standing in
                    if let done = done[standing.account] {
                        AccountUpdateRow(done: done)
                    } else if let account = library.account(standing.account) {
                        AccountStandingRow(standing: standing, account: account, month: month.months[account.id],
                                           queue: queue(from: account.id, in: month.toUpdate))
                    }
                }
            }
            if month.withoutTransactions.count > 1 {
                Button { recordNoTransactions(in: month.withoutTransactions) } label: {
                    Text(verbatim: "No transactions in \(names(month.withoutTransactions))")
                        .multilineTextAlignment(.leading)
                        .privacySensitiveInFeedback()
                }
                .textButtonStyle()
                .disabled(!library.canEdit)
            }
        }
    }

    /// The accounts to go through from `account` on.
    private func queue(from account: AccountID, in all: [AccountID]) -> [AccountID] {
        guard let index = all.firstIndex(of: account) else { return [account] }
        return Array(all[index...] + all[..<index])
    }

    /// "Brokerage and Roth IRA", or "5 accounts" for more than three.
    private func names(_ accounts: [AccountID]) -> String {
        accounts.count > 3 ? Wording.count(accounts.count, "account")
            : Wording.list(accounts.compactMap { library.account($0)?.name })
    }

    private func recordNoTransactions(in accounts: [AccountID]) {
        do {
            try updates.recordNoTransactions(in: accounts)
        } catch {
            library.reportError(LibraryStore.describe(error))
        }
    }
}

/// Where an account stands, and *Update* while it needs something. One with
/// its bank's lines opens them.
private struct AccountStandingRow: View {
    let standing: AccountStanding
    let account: Account
    let month: AccountMonth?
    let queue: [AccountID]

    @Environment(LibraryStore.self) private var library
    @Environment(AppNavigation.self) private var navigation
    @Environment(\.locale) private var locale

    var body: some View {
        HStack(spacing: Metrics.m) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: account.name)
                    .font(.app(.body).weight(.semibold))
                    .foregroundStyle(Palette.ink)
                Text(verbatim: UpdateWords(today: .today(), locale: locale).standing(standing))
                    .font(.app(.subheadline))
                    .foregroundStyle(color)
            }
            .fixedSize(horizontal: false, vertical: true)
            .privacySensitiveInFeedback()
            Spacer(minLength: Metrics.s)
            if let month {
                NavigationLink("Lines", value: MonthRoute(account: month.account, through: month.through))
                    .textButtonStyle()
                    .accessibilityLabel("Lines of \(account.name)")
            }
            if !standing.isUpToDate {
                Button("Update") { navigation.update(queue) }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
                    .disabled(!library.canEdit)
                    .accessibilityLabel("Update \(account.name)")
            }
        }
        .padding(.vertical, Metrics.m)
    }

    private var color: Color {
        switch standing.state {
        case .new: Palette.good
        case .old: Palette.warning
        case .keeps, .asksLater: Palette.secondaryInk
        }
    }
}

/// Where files are dropped on a wide page.
struct MonthFilesCard: View {
    @Environment(LibraryStore.self) private var library
    @Environment(AppNavigation.self) private var navigation
    @State private var isTargeted = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous)
        HStack(spacing: Metrics.m) {
            Image(systemName: "square.and.arrow.down")
                .font(.app(.title3))
                .foregroundStyle(Palette.accent)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("Drop your files here")
                    .font(.app(.body).weight(.semibold))
                    .foregroundStyle(Palette.ink)
                Text("As many as you have, of any month. The app finds the account and the month.")
                    .font(.app(.subheadline))
                    .foregroundStyle(Palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: Metrics.s)
            Button("Choose Files…") { navigation.startImport() }
                .disabled(!library.canEdit)
        }
        .padding(Metrics.l)
        .background(isTargeted ? Palette.accent.opacity(0.08) : .clear, in: shape)
        .overlay {
            shape.strokeBorder(isTargeted ? Palette.accent : Palette.border, style: StrokeStyle(lineWidth: 1, dash: [6, 4]))
        }
        .contentShape(shape)
        .dropDestination(for: URL.self) { urls, _ in
            guard library.canEdit, let first = urls.first else { return false }
            navigation.startImport(first, with: Array(urls.dropFirst()))
            return true
        } isTargeted: { isTargeted = $0 }
    }
}

/// What each account was worth at the last check-ins and is today. A value
/// from before its month is amber, with the month it's from.
struct AccountMonthsTable: View {
    /// The check-ins, oldest first, each with the one before it.
    let checkIns: [(from: CalendarDate?, through: CalendarDate)]

    @Environment(LibraryStore.self) private var library
    @Environment(\.locale) private var locale

    private struct Column: Identifiable {
        var id: CalendarDate { through }
        var through: CalendarDate
        var title: String
        var standings: [AccountID: AccountStanding]
    }

    /// How many check-ins fit beside *Today*.
    private static let count = 4

    var body: some View {
        let today = CalendarDate.today()
        let columns = columns(today: today)
        let accounts = library.valuator.accountStandings(after: nil, through: today)
            .compactMap { library.account($0.account) }
        if columns.count > 1 {
            Card("What each was worth") {
                Grid(alignment: .trailing, horizontalSpacing: Metrics.l, verticalSpacing: Metrics.s) {
                    GridRow {
                        Text("Account")
                            .gridColumnAlignment(.leading)
                        ForEach(columns) { Text(verbatim: $0.title) }
                    }
                    .font(.app(.caption).weight(.semibold))
                    .foregroundStyle(Palette.secondaryInk)
                    ForEach(accounts) { account in
                        Divider()
                        GridRow(alignment: .firstTextBaseline) {
                            Text(verbatim: account.name)
                                .foregroundStyle(Palette.ink)
                                .fixedSize(horizontal: false, vertical: true)
                            ForEach(columns) { column in
                                cell(column.standings[account.id], of: account, today: today)
                            }
                        }
                    }
                }
                .font(.app(.body))
                .privacySensitiveInFeedback()
            }
        }
    }

    private func columns(today: CalendarDate) -> [Column] {
        var columns = checkIns.suffix(Self.count).filter { $0.through < today }.map { checkIn in
            Column(through: checkIn.through, title: AmountFormat.monthName(checkIn.through, locale: locale),
                   standings: standings(after: checkIn.from, through: checkIn.through))
        }
        columns.append(Column(through: today, title: "Today",
                              standings: standings(after: columns.last?.through, through: today)))
        return columns
    }

    private func standings(after from: CalendarDate?, through date: CalendarDate) -> [AccountID: AccountStanding] {
        Dictionary(uniqueKeysWithValues: library.valuator.accountStandings(after: from, through: date)
            .map { ($0.account, $0) })
    }

    @ViewBuilder
    private func cell(_ standing: AccountStanding?, of account: Account, today: CalendarDate) -> some View {
        if let standing, let worth = standing.worth {
            VStack(alignment: .trailing, spacing: 2) {
                AmountText(worth, currency: account.currency, precision: .whole)
                    .foregroundStyle(standing.isUpToDate ? Palette.ink : Palette.warning)
                if !standing.isUpToDate, let last = standing.last {
                    Text(verbatim: "from \(UpdateWords(today: today, locale: locale).month(last))")
                        .font(.app(.caption))
                        .foregroundStyle(Palette.warning)
                }
            }
            .lineLimit(1)
        } else {
            Text(verbatim: "–")
                .foregroundStyle(Palette.mutedInk)
                .accessibilityLabel("No value")
        }
    }
}

/// After an import that brought in this month's lines: the accounts still
/// without anything new, each with *Update*.
struct StillToUpdateCard: View {
    /// Goes on to an account's update, once the import is closed.
    let update: ([AccountID]) -> Void

    @Environment(LibraryStore.self) private var library
    @Environment(CheckInStore.self) private var checkIn
    @Environment(\.locale) private var locale

    var body: some View {
        let status = checkIn.status
        let today = CalendarDate.today()
        let month = MonthSoFar(library: library, nextCheckIn: status.openDate ?? status.nextCheckIn, today: today)
        let left = month.standings.filter { $0.state == .old }
        if !left.isEmpty {
            VStack(alignment: .leading, spacing: Metrics.s) {
                Text("Still to update")
                    .font(.app(.subheadline).weight(.semibold))
                    .foregroundStyle(Palette.secondaryInk)
                    .accessibilityAddTraits(.isHeader)
                CardRows {
                    ForEach(left) { standing in
                        if let account = library.account(standing.account) {
                            HStack(spacing: Metrics.m) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(verbatim: account.name)
                                        .foregroundStyle(Palette.ink)
                                    Text(verbatim: UpdateWords(today: today, locale: locale).standing(standing))
                                        .font(.app(.footnote))
                                        .foregroundStyle(Palette.secondaryInk)
                                }
                                .fixedSize(horizontal: false, vertical: true)
                                .privacySensitiveInFeedback()
                                Spacer(minLength: Metrics.s)
                                Button("Update") { update([account.id]) }
                                    .buttonStyle(.bordered)
                                    .buttonBorderShape(.capsule)
                                    .disabled(!library.canEdit)
                                    .accessibilityLabel("Update \(account.name)")
                            }
                            .font(.app(.body))
                            .padding(.vertical, Metrics.m)
                        }
                    }
                }
            }
        }
    }
}
