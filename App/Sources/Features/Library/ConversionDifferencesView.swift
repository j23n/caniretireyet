import Model
import RecordStorage
import SwiftUI

/// What a launch shows when an earlier version's library came out different in
/// the new store (`LibraryConversion`): each difference, and *Use It Anyway*.
struct ConversionDifferencesView: View {
    let differences: [LibraryConversion.Difference]
    let names: [AccountID: String]

    @Environment(LibraryStore.self) private var library
    @Environment(\.locale) private var locale
    @State private var isConfirming = false

    var body: some View {
        let words = ConversionWords(names: names, locale: locale)
        let lines = differences.map(words.line)
        VStack(spacing: Metrics.l) {
            VStack(spacing: Metrics.s) {
                Text("Your library didn’t move over exactly")
                    .font(.app(.title2).bold())
                    .foregroundStyle(Palette.ink)
                Text("This version of Last Monday stores it in a new way. Nothing has changed yet: your files are as they were.")
                    .foregroundStyle(Palette.secondaryInk)
            }
            .multilineTextAlignment(.center)
            ScrollView {
                VStack(alignment: .leading, spacing: Metrics.s) {
                    ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                        AmountSentenceText(line)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .textSelection(.enabled)
                .padding(Metrics.m)
            }
            .background(Palette.card, in: RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous))
            HStack(spacing: Metrics.m) {
                ShareLink("Share the List", item: lines.map(\.text).joined(separator: "\n"))
                Button("Use It Anyway") { isConfirming = true }
                    .buttonStyle(.borderedProminent)
            }
        }
        .padding(Metrics.xl)
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Palette.page)
        .confirmationDialog("Use your library with these differences?", isPresented: $isConfirming, titleVisibility: .visible) {
            Button("Use It Anyway") {
                Task { await library.acceptConversion() }
            }
        } message: {
            Text("The old files stay on this device.")
        }
    }
}

/// The differences in words.
struct ConversionWords {
    var names: [AccountID: String] = [:]
    var locale = Locale.current

    func line(_ difference: LibraryConversion.Difference) -> AmountSentence {
        switch difference {
        case .unreadable(let paths): "Files that can’t be read: \(paths.joined(separator: ", "))"
        case .setup: "Settings, accounts or plans"
        case .transactions(let account): "\(name(account)): its transactions or trades"
        case .prices: "Prices or exchange rates"
        case .worth(let account, let date, let before, let after):
            "\(name(account)) on \(day(date)): \(amount: number(before)) before, \(amount: number(after)) now"
        case .holdings(let account, let date): "\(name(account)) on \(day(date)): what it held"
        case .moneyInOut(let account, let money, let before, let after):
            "\(name(account)), \(name(money)): \(amount: number(before)) before, \(amount: number(after)) now"
        }
    }

    private func name(_ account: AccountID) -> String { names[account] ?? account.rawValue }

    private func name(_ money: LibraryConversion.Money) -> String {
        switch money {
        case .moneyIn: "money in"
        case .moneyOut: "money out"
        case .oneOff: "one-offs"
        case .tax: "tax"
        case .interest: "interest"
        }
    }

    private func day(_ date: CalendarDate) -> String { AmountFormat.mediumDate(date, locale: locale) }
    private func number(_ amount: Decimal) -> String { amount.formatted(.number.precision(.fractionLength(2)).locale(locale)) }
}

#Preview("Differences") {
    ConversionDifferencesView(differences: [
        .setup, .worth("conto-fineco", "2026-09-30", before: 4210.55, after: 4200.55), .holdings("directa", "2026-08-31"),
    ], names: ["conto-fineco": "Conto Fineco", "directa": "Directa"])
    .previewEnvironment()
}
