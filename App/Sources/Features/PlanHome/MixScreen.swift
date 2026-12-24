import Model
import Planner
import SwiftUI

/// Shares and bonds until you stop and after (UI.md, "Shares and bonds"),
/// and what to move today to hold that. Moving the shares tries it
/// (``TrialStore``).
struct MixScreen: View {
    @Environment(LibraryStore.self) private var library
    @Environment(PlanStore.self) private var plans
    @Environment(TrialStore.self) private var trials
    @Environment(AppNavigation.self) private var navigation
    @Environment(\.pageLayout) private var layout
    @Environment(\.locale) private var locale
    @State private var starts = Memo<StartKey, StartingMix>()

    /// What today's mix is worked out from.
    private struct StartKey: Equatable {
        var plan: PlanDocument
        var revision: Int
        var today: CalendarDate
    }

    private var saved: PlanDocument? { library.mainPlan ?? library.sortedPlans.first }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.l) {
                if let saved, let plan = trials.plan(saved.id) {
                    let shown = StopDayShown.of(saved.id, trials: trials, plans: plans)
                    let start = start(of: saved)
                    let mixes = mixes(saved, start: start, shown: shown)
                    StopDayBadge(shown: shown)
                    stage("Until you stop", .working, plan: plan, mixes: mixes)
                    stage("After you stop", .retired, plan: plan, mixes: mixes)
                    today(plan, start: start, mixes: mixes)
                    notes(plan, mixes: mixes)
                    Button("Change Each Kind of Asset") {
                        navigation.showPlan(at: PlanRoute(sheet: .targetMix))
                    }
                    .buttonStyle(.calm(.quiet))
                }
            }
            .padding(.horizontal, layout.gutter)
            .padding(.vertical, Metrics.s)
            .frame(maxWidth: Metrics.readableWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(Palette.page)
        .navigationTitle("Shares and Bonds")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .primaryAction) { HideAmountsButton() }
        }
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
        let stopAge = birthDate.flatMap { birth in shown.day?.date.map { birth.wholeYears(to: $0) } }
        return StageMixes(saved: saved.portfolio,
                          today: PlanTargetMixModel(plan: saved, start: start, birthDate: birthDate).suggestion,
                          currentAge: age, stopAge: stopAge ?? shown.age ?? saved.retirement.age.age ?? age)
    }

    // MARK: The two mixes

    private func stage(_ title: String, _ stage: PlanSpending.Stage, plan: PlanDocument, mixes: StageMixes)
        -> some View {
        let mix = mixes.mix(of: plan.portfolio, stage)
        let shares = mix.shares.mapValues(\.doubleValue)
        let percent = mix.total > 0 ? (mix[.equity] / mix.total * 100).doubleValue.rounded() : 0
        return VStack(alignment: .leading, spacing: Metrics.m) {
            Text(verbatim: title)
                .font(.app(.headline))
                .foregroundStyle(Palette.ink)
                .accessibilityAddTraits(.isHeader)
            MixBlocks(mix: mix)
            CalmSlider(title: "Shares",
                       value: AmountSentence(AmountFormat.percent(percent / 100, digits: 0, locale: locale)),
                       position: percent, range: 0...100, step: 5, tint: BlockTint(.violet).solid) { value in
                trials.change(plan.id) { mixes.setShares(Int(value), in: stage, of: &$0.portfolio) }
            }
            .disabled(!library.canEdit)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Metrics.m) {
                    typical(shares, plan: plan)
                    Spacer(minLength: Metrics.m)
                    bad(shares, plan: plan)
                }
                VStack(alignment: .leading, spacing: 2) {
                    typical(shares, plan: plan)
                    bad(shares, plan: plan)
                }
            }
            .font(.app(.callout))
            .foregroundStyle(Palette.secondaryInk)
        }
        .privacySensitiveInFeedback()
        .calmCard()
    }

    private func typical(_ shares: [AssetClass: Double], plan: PlanDocument) -> some View {
        let growth = Planner.growth(of: shares, assumptions: plan.assumptions)
        return Text(verbatim: "about \(AmountFormat.percent(growth, locale: locale)) a year")
    }

    private func bad(_ shares: [AssetClass: Double], plan: PlanDocument) -> some View {
        Text(verbatim: MixWords.badYear(Planner.badYear(of: shares, assumptions: plan.assumptions), locale: locale))
    }

    // MARK: Today

    @ViewBuilder
    private func today(_ plan: PlanDocument, start: StartingMix, mixes: StageMixes) -> some View {
        let mix = mixes.mix(of: plan.portfolio, .working)
        if let held = start.accessibleShares[.equity] ?? (start.accessibleShares.isEmpty ? nil : 0),
           let move = start.sharesToMove(toMatch: mix) {
            AmountSentenceText(MixWords.today(held: held, wanted: (mix[.equity] / mix.total).doubleValue, move: move,
                                              currency: start.currency, locale: locale))
                .font(.app(.body))
                .foregroundStyle(Palette.ink)
                .fixedSize(horizontal: false, vertical: true)
                .privacySensitiveInFeedback()
                .calmCard()
        }
    }

    private func notes(_ plan: PlanDocument, mixes: StageMixes) -> some View {
        VStack(alignment: .leading, spacing: Metrics.s) {
            ForEach(mixes.changesWithAge(in: plan.portfolio)) { change in
                Text(verbatim: "From \(change.age) your plan holds "
                    + "\(AmountFormat.percent(change.mix[.equity], digits: 0, locale: locale)) in shares.")
                    .privacySensitiveInFeedback()
            }
            Text("After inflation. One year in twenty is as bad as the bad year, or worse. Money you can only take out "
                + "later, such as a pension fund's, keeps its own mix until then.")
        }
        .font(.app(.footnote))
        .foregroundStyle(Palette.secondaryInk)
        .fixedSize(horizontal: false, vertical: true)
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
                // Shares first, where the slider's start is.
                if (a.assetClass == .equity) != (b.assetClass == .equity) { return a.assetClass == .equity }
                return (b.share, a.id) < (a.share, b.id)
            }
    }

    var body: some View {
        let parts = parts
        GeometryReader { proxy in
            let room = max(0, proxy.size.width - 4 * CGFloat(max(0, parts.count - 1)))
            HStack(spacing: 4) {
                ForEach(parts) { part in
                    block(part, width: room * CGFloat(part.share))
                }
            }
        }
        .frame(height: 96)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: parts.map { "\(MixWords.name($0.assetClass)) \(percent($0))" }
            .joined(separator: ", ")))
    }

    private func percent(_ part: Part) -> String { AmountFormat.percent(part.share, digits: 0, locale: locale) }

    private func block(_ part: Part, width: CGFloat) -> some View {
        let tint = MixWords.tint(part.assetClass)
        return VStack(alignment: .leading, spacing: 0) {
            if width >= 70 {
                Text(verbatim: MixWords.name(part.assetClass))
                    .font(.app(.footnote).weight(.semibold))
                Spacer(minLength: 0)
            }
            if width >= 44 {
                Text(verbatim: percent(part))
                    .font(.app(.title3).bold())
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .foregroundStyle(tint.ink)
        .padding(width >= 44 ? Metrics.s : 0)
        .frame(width: width, height: 96, alignment: .topLeading)
        .background(tint.surface,
                    in: RoundedRectangle(cornerRadius: min(Calm.blockRadius, width / 2), style: .continuous))
    }
}

/// The words and colors of ``MixScreen``.
enum MixWords {
    /// "Shares", "Bonds", "Real estate".
    static func name(_ assetClass: AssetClass) -> String {
        assetClass == .equity ? "Shares" : PlanIssueText.assetClassName(assetClass.rawValue)
    }

    static func tint(_ assetClass: AssetClass) -> BlockTint {
        switch assetClass {
        case .equity: BlockTint(.violet)
        case .bonds: BlockTint(.green)
        case .gold: BlockTint(.yellow)
        case .crypto: BlockTint(.magenta)
        case .realEstate: BlockTint(.orange)
        case .cash: BlockTint(.blue)
        default: .neutral
        }
    }

    /// "a bad year: 19% down", or "a bad year: 1% up" for cash.
    static func badYear(_ change: Double, locale: Locale = .current) -> String {
        let percent = AmountFormat.percent(abs(change), digits: 0, locale: locale)
        return "a bad year: \(percent) \(change > 0 ? "up" : "down")"
    }

    /// "You hold 81% shares today. Move 1.500 € out of shares to match."
    /// Under a percentage point it matches.
    static func today(held: Double, wanted: Double, move: Double, currency: CurrencyCode, locale: Locale = .current)
        -> AmountSentence {
        let holds = AmountSentence("You hold \(AmountFormat.percent(held, digits: 0, locale: locale)) shares today")
        // To two digits: 1,500, 12,000.
        let size = abs(move)
        guard abs(held - wanted) >= 0.01, size >= 1 else { return holds + ", which matches." }
        let unit = max(1, pow(10, log10(size).rounded(.down) - 1))
        let amount = (size / unit).rounded() * unit
        let text = AmountFormat.amount(Decimal(wholeNumber: amount), currency: currency, locale: locale)
        return holds + ". Move \(amount: text) \(move > 0 ? "out of" : "into") shares to match."
    }
}

#Preview("Shares and bonds") {
    NavigationStack { MixScreen() }.previewEnvironment()
}
