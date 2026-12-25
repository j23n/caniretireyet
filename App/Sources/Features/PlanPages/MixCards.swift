import Model
import Planner
import SwiftUI

/// Stocks and cash until you stop and after (UI.md, "Stocks and cash"), and
/// what to move today to hold that. Moving the stocks tries it (``TrialStore``).
struct MixCards: View {
    let planID: PlanID
    /// Opens the target mix, asset class by asset class.
    var onTargetMix: () -> Void = {}

    @Environment(TrialStore.self) private var trials

    var body: some View {
        if let plan = trials.plan(planID) { MixContent(plan: plan, onTargetMix: onTargetMix) }
    }
}

private struct MixContent: View {
    /// The plan, with the change being tried.
    let plan: PlanDocument
    let onTargetMix: () -> Void

    @Environment(LibraryStore.self) private var library
    @Environment(PlanStore.self) private var plans
    @Environment(TrialStore.self) private var trials
    @Environment(\.locale) private var locale
    @State private var starts = Memo<StartKey, StartingMix>()

    /// What today's mix is worked out from.
    private struct StartKey: Equatable {
        var plan: PlanDocument
        var revision: Int
        var today: CalendarDate
    }

    var body: some View {
        let shown = StopDayShown.of(plan.id, trials: trials, plans: plans)
        let saved = library.library.plans[plan.id] ?? plan
        let start = start(of: saved)
        let mixes = mixes(saved, start: start, shown: shown)
        LastMondayCard(change: .of(plan.id, trials: trials, plans: plans, library: library))
        stage("Until you stop", .working, mixes: mixes)
        stage("After you stop", .retired, mixes: mixes)
        today(start: start, mixes: mixes)
        notes(mixes: mixes)
        // The target mix's sheet changes the saved plan.
        Button("Change Each Kind of Asset…", action: onTargetMix)
            .buttonStyle(.bordered)
            .disabled(plan.portfolio != saved.portfolio)
    }

    private func start(of saved: PlanDocument) -> StartingMix {
        let today = library.asOfDate
        return starts.value(for: StartKey(plan: saved, revision: library.revision, today: today)) {
            Planner.startingMix(plan: saved, library: library.library, valuator: library.valuator, today: today)
        }
    }

    private func mixes(_ saved: PlanDocument, start: StartingMix, shown: StopDayShown) -> StageMixes {
        let birthDate = library.settings.person?.birthDate
        let age = birthDate.map { $0.wholeYears(to: library.asOfDate) } ?? 0
        let stopAge = saved.retirement.age.age
            ?? birthDate.flatMap { birth in shown.day?.date.map { birth.wholeYears(to: $0) } }
        return StageMixes(saved: saved.portfolio,
                          today: PlanTargetMixModel(plan: saved, start: start, birthDate: birthDate).suggestion,
                          currentAge: age, stopAge: stopAge ?? shown.age ?? age)
    }

    // MARK: The two mixes

    private func stage(_ title: String, _ stage: PlanSpending.Stage, mixes: StageMixes) -> some View {
        let mix = mixes.mix(of: plan.portfolio, stage)
        let shares = mix.shares.mapValues(\.doubleValue)
        let percent = mix.total > 0 ? (mix[.equity] / mix.total * 100).doubleValue.rounded() : 0
        return Card(title) {
            MixBlocks(mix: mix)
            ValueSlider(title: "Stocks",
                       value: AmountSentence(AmountFormat.percent(percent / 100, digits: 0, locale: locale)),
                       position: percent, range: 0...100, step: 5) { value in
                trials.change(plan.id) { mixes.setShares(Int(value), in: stage, of: &$0.portfolio) }
            }
            .disabled(!library.canEdit)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Metrics.m) {
                    typical(shares)
                    Spacer(minLength: Metrics.m)
                    bad(shares)
                }
                VStack(alignment: .leading, spacing: 2) {
                    typical(shares)
                    bad(shares)
                }
            }
            .font(.app(.footnote))
            .foregroundStyle(Palette.secondaryInk)
        }
        .privacySensitiveInFeedback()
    }

    private func typical(_ shares: [AssetClass: Double]) -> some View {
        let growth = Planner.growth(of: shares, assumptions: plan.assumptions)
        return Text(verbatim: "about \(AmountFormat.percent(growth, locale: locale)) a year")
    }

    private func bad(_ shares: [AssetClass: Double]) -> some View {
        Text(verbatim: MixWords.badYear(Planner.badYear(of: shares, assumptions: plan.assumptions), locale: locale))
    }

    // MARK: Today

    @ViewBuilder
    private func today(start: StartingMix, mixes: StageMixes) -> some View {
        let mix = mixes.mix(of: plan.portfolio, .working)
        if let held = start.accessibleShares[.equity] ?? (start.accessibleShares.isEmpty ? nil : 0),
           let move = start.sharesToMove(toMatch: mix) {
            AmountSentenceText(MixWords.today(held: held, wanted: (mix[.equity] / mix.total).doubleValue, move: move,
                                              currency: start.currency, locale: locale))
                .font(.app(.body))
                .foregroundStyle(Palette.ink)
                .fixedSize(horizontal: false, vertical: true)
                .privacySensitiveInFeedback()
                .onCard()
        }
    }

    private func notes(mixes: StageMixes) -> some View {
        VStack(alignment: .leading, spacing: Metrics.s) {
            ForEach(mixes.changesWithAge(in: plan.portfolio)) { change in
                Text(verbatim: "From \(change.age) your plan holds "
                    + "\(AmountFormat.percent(change.mix[.equity], digits: 0, locale: locale)) in stocks.")
                    .privacySensitiveInFeedback()
            }
            Text("After inflation. One year in twenty is as bad as the bad year, or worse. Money you can only take out "
                + "later, such as a pension fund's, keeps its own mix until then.")
        }
        .font(.app(.footnote))
        .foregroundStyle(Palette.secondaryInk)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, Metrics.l)
    }
}

/// A mix as blocks side by side, as wide as their shares.
private struct MixBlocks: View {
    let mix: AssetMix

    @Environment(\.locale) private var locale

    private struct Part: Identifiable {
        var assetClass: AssetClass
        var share: Double
        var id: String { assetClass.rawValue }
    }

    private var parts: [Part] {
        let total = mix.total.doubleValue
        guard total > 0 else { return [] }
        return mix.shares.filter { $0.value > 0 }
            .map { Part(assetClass: $0.key, share: $0.value.doubleValue / total) }
            .sorted { a, b in
                // Stocks first, where the slider's start is.
                if (a.assetClass == .equity) != (b.assetClass == .equity) { return a.assetClass == .equity }
                return (b.share, a.id) < (a.share, b.id)
            }
    }

    var body: some View {
        let parts = parts
        GeometryReader { proxy in
            let room = max(0, proxy.size.width - 3 * CGFloat(max(0, parts.count - 1)))
            HStack(spacing: 3) {
                ForEach(parts) { part in
                    block(part, width: room * CGFloat(part.share))
                }
            }
        }
        .frame(height: 54)
        .clipShape(RoundedRectangle(cornerRadius: Metrics.tileRadius, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: parts.map { "\(MixWords.name($0.assetClass)) \(percent($0))" }
            .joined(separator: ", ")))
    }

    private func percent(_ part: Part) -> String { AmountFormat.percent(part.share, digits: 0, locale: locale) }

    private func block(_ part: Part, width: CGFloat) -> some View {
        let tint = MixWords.tint(part.assetClass)
        return VStack(alignment: .leading, spacing: 0) {
            if width >= 60 {
                Text(verbatim: MixWords.name(part.assetClass))
            }
            if width >= 44 {
                Text(verbatim: percent(part))
            }
        }
        .font(.app(.footnote).weight(.semibold))
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .foregroundStyle(tint.ink)
        .padding(width >= 44 ? Metrics.s : 0)
        .frame(width: width, height: 54, alignment: .leading)
        .background(tint.surface)
    }
}

/// The words and colors of ``MixCards``.
enum MixWords {
    /// "Stocks", "Bonds", "Real estate".
    static func name(_ assetClass: AssetClass) -> String {
        assetClass == .equity ? "Stocks" : PlanIssueText.assetClassName(assetClass.rawValue)
    }

    static func tint(_ assetClass: AssetClass) -> CategoryTint {
        switch assetClass {
        case .equity: CategoryTint(.blue)
        case .bonds: CategoryTint(.green)
        case .gold: CategoryTint(.orange)
        case .crypto: CategoryTint(.magenta)
        case .realEstate: CategoryTint(.violet)
        case .cash: CategoryTint(.yellow)
        default: .neutral
        }
    }

    /// "a bad year: 19% down", or "a bad year: 1% up" for cash.
    static func badYear(_ change: Double, locale: Locale = .current) -> String {
        let percent = AmountFormat.percent(abs(change), digits: 0, locale: locale)
        return "a bad year: \(percent) \(change > 0 ? "up" : "down")"
    }

    /// "You hold 81% in stocks today. Move 1.500 € out of stocks to match."
    /// Under a percentage point it matches.
    static func today(held: Double, wanted: Double, move: Double, currency: CurrencyCode, locale: Locale = .current)
        -> AmountSentence {
        let holds = AmountSentence("You hold \(AmountFormat.percent(held, digits: 0, locale: locale)) in stocks today")
        // To two digits: 1,500, 12,000.
        let size = abs(move)
        guard abs(held - wanted) >= 0.01, size >= 1 else { return holds + ", which matches." }
        let unit = max(1, pow(10, log10(size).rounded(.down) - 1))
        let amount = (size / unit).rounded() * unit
        let text = AmountFormat.amount(Decimal(wholeNumber: amount), currency: currency, locale: locale)
        return holds + ". Move \(amount: text) \(move > 0 ? "out of" : "into") stocks to match."
    }
}

#Preview("Stocks and cash") {
    TrySheet("Stocks and cash") { MixCards(planID: "base") }.previewEnvironment()
}
