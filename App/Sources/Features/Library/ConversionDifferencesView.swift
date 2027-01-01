import Model
import RecordStorage
import SwiftUI

/// What a launch, or *Bring In a Folder…*, shows when an earlier version's
/// library came out different in the new store (`LibraryConversion`): each
/// difference, and *Use It Anyway*.
struct ConversionDifferencesView: View {
    let differences: [LibraryConversion.Difference]
    /// Closes it without using the library. Without it, there's no other way on.
    var cancel: (() -> Void)?
    let accept: () async -> Void

    @Environment(\.locale) private var locale
    @State private var isConfirming = false

    var body: some View {
        let words = ConversionWords(locale: locale)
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
                        Text(verbatim: line)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .privacySensitive()
                .textSelection(.enabled)
                .padding(Metrics.m)
            }
            .background(Palette.card, in: RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous))
            HStack(spacing: Metrics.m) {
                if let cancel { Button("Cancel", role: .cancel, action: cancel) }
                ShareLink("Share the List", item: lines.joined(separator: "\n"))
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
                Task { await accept() }
            }
        } message: {
            Text("The old files stay on this device.")
        }
    }
}

/// The differences in words.
struct ConversionWords {
    var locale = Locale.current

    func line(_ difference: LibraryConversion.Difference) -> String {
        switch difference {
        case .unreadable(let paths): "Files that can’t be read: \(paths.joined(separator: ", "))"
        case .setup: "Settings, accounts or plans"
        case .transactions(let account): "\(account): its transactions or trades"
        case .prices: "Prices or exchange rates"
        case .worth(let account, let date, let before, let after):
            "\(account) on \(day(date)): \(number(before)) before, \(number(after)) now"
        case .holdings(let account, let date): "\(account) on \(day(date)): what it held"
        case .moneyInOut(let account, let money, let before, let after):
            "\(account), \(name(money)): \(number(before)) before, \(number(after)) now"
        }
    }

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
    ]) {}
    .previewEnvironment()
}
