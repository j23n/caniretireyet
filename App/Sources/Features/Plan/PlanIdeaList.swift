import Model
import Planner
import SwiftUI

/// *Or try one of these* (UI.md, "What if"): six things many people wonder
/// about, each with the month you could stop with it. Tapping one tries it
/// beside the levers, and tapping it again stops trying it.
/// *Something else…* opens ``SomethingAheadSheet``. They come with Plus,
/// as the levers do.
struct PlanIdeaList: View {
    let session: PlanSession

    @Environment(LibraryStore.self) private var library
    @Environment(PlanStore.self) private var plans
    @Environment(TrialStore.self) private var trials
    @Environment(PlusStore.self) private var plus
    @Environment(\.locale) private var locale
    @State private var effects: [PlanIdea: Found] = [:]
    /// The ideas the plan can't run with, and what it was then.
    @State private var failed: [PlanIdea: Basis] = [:]
    @State private var showsSomethingAhead = false

    /// What the days are worked out from; no day while it's being worked out.
    private struct Basis: Equatable {
        var plan: PlanDocument
        var revision: Int
        var day: StopDay?
    }

    /// An idea's effect, and what it was worked out from.
    private struct Found {
        var effect: TrialEffect
        var basis: Basis
    }

    var body: some View {
        if let model = session.whatIfModel, let plan = session.plan {
            let options = model.ideas
            let shown = StopDayShown.saved(plan.id, trials: trials, plans: plans)
            let basis = Basis(plan: plan, revision: library.revision, day: shown.isWorking ? nil : shown.day)
            VStack(alignment: .leading, spacing: Metrics.s) {
                ForEach(options) { option in
                    row(option, isTried: session.whatIf.idea == option.idea, basis: basis)
                }
                Button("Something Else…") { showsSomethingAhead = true }
                    .buttonStyle(.borderless)
                    .font(.app(.subheadline).weight(.semibold))
                    .padding(.vertical, Metrics.xs)
                    .disabled(!session.canEdit)
            }
            .task(id: basis) { await find(options, basis: basis) }
            .sheet(isPresented: $showsSomethingAhead) {
                SomethingAheadSheet(session: session)
            }
        }
    }

    private func row(_ option: PlanIdea.Option, isTried: Bool, basis: Basis) -> some View {
        let found = effects[option.idea]
        return Button {
            plus.unlock(.whatIf) { session.toggle(option.idea) }
        } label: {
            PlanIdeaRow(option: option, isTried: isTried, effect: found?.effect,
                        isOld: found.map { $0.basis != basis } ?? false, isFailed: failed[option.idea] == basis,
                        currency: session.currency)
        }
        .buttonStyle(.plain)
        .disabled(!session.canEdit)
        .accessibilityAddTraits(isTried ? .isSelected : [])
        .accessibilityHint(isTried ? Text("Stops trying it") : Text("Tries it in your plan"))
    }

    /// The day with each idea, one after the other, once the plan's own is
    /// known; for an idea the plan has, the day without it.
    private func find(_ options: [PlanIdea.Option], basis: Basis) async {
        guard let day = basis.day else { return }
        let snapshot = library.library
        let planner = PlannerOptions(today: library.asOfDate)
        for option in options {
            var trial = PlanTrial(basis.plan)
            trial.draft = option.isIn ? option.without : option.with
            let effect = try? await Planner.effect(of: trial, library: snapshot, before: day, options: planner)
            guard !Task.isCancelled else { return }
            effects[option.idea] = effect.map { Found(effect: $0, basis: basis) }
            failed[option.idea] = effect == nil ? basis : nil
        }
    }
}

/// One idea: its name, what it changes, and the month you could stop with
/// it; outlined while it's tried.
private struct PlanIdeaRow: View {
    let option: PlanIdea.Option
    let isTried: Bool
    let effect: TrialEffect?
    /// Whether the effect is from before the plan's latest change.
    let isOld: Bool
    /// Whether the plan can't run with it.
    let isFailed: Bool
    let currency: CurrencyCode

    @Environment(\.locale) private var locale

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Metrics.tileRadius, style: .continuous)
        HStack(spacing: Metrics.m) {
            Text(verbatim: option.idea.emoji)
                .font(.app(.title3))
                .accessibilityHidden(true)
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: Metrics.s) {
                    name.lineLimit(1)
                    Spacer(minLength: Metrics.s)
                    day(.trailing).lineLimit(1)
                }
                VStack(alignment: .leading, spacing: Metrics.xs) {
                    name
                    day(.leading)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.horizontal, Metrics.m)
        .padding(.vertical, Metrics.s)
        .frame(maxWidth: .infinity, minHeight: Metrics.touchTarget, alignment: .leading)
        .background(Palette.page, in: shape)
        .overlay {
            if isTried { shape.strokeBorder(Palette.accent, lineWidth: 2) }
        }
        .contentShape(shape)
        .accessibilityElement(children: .combine)
    }

    private var name: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(verbatim: option.idea.name)
                .font(.app(.subheadline).weight(.semibold))
                .foregroundStyle(Palette.ink)
            AmountSentenceText(IdeaWords.detail(option.change, isIn: option.isIn, currency: currency, locale: locale))
                .font(.app(.footnote))
                .foregroundStyle(Palette.secondaryInk)
        }
        .multilineTextAlignment(.leading)
    }

    private func day(_ alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 1) {
            if let effect {
                Text(verbatim: IdeaWords.day(effect.after, locale: locale))
                    .font(.app(.subheadline).weight(.semibold))
                    .foregroundStyle(Palette.ink)
                Text(verbatim: IdeaWords.moved(effect, locale: locale))
                    .font(.app(.footnote))
                    .foregroundStyle(color(effect))
            } else if isFailed {
                Text("Can’t be worked out")
                    .font(.app(.footnote))
                    .foregroundStyle(Palette.secondaryInk)
            } else {
                ProgressView().controlSize(.small)
                    .accessibilityLabel("Working it out")
            }
        }
        .opacity(isOld ? 0.5 : 1)
        .privacySensitiveInFeedback()
    }

    private func color(_ effect: TrialEffect) -> Color {
        guard let sooner = effect.mondaysSooner, sooner != 0 else { return Palette.secondaryInk }
        return sooner > 0 ? Palette.positive : Palette.warning
    }
}

/// The words of ``PlanIdeaList``.
enum IdeaWords {
    /// "from 2028, 20% less pay", "410 € a month until 2047". One the plan
    /// has says so, because trying it takes it out.
    static func detail(_ change: PlanIdea.Change, isIn: Bool = false, currency: CurrencyCode,
                       locale: Locale = .current) -> AmountSentence {
        guard !isIn else { return "In your plan. See it without." }
        func amount(_ value: Decimal) -> String { AmountFormat.amount(value, currency: currency, locale: locale) }
        func monthly(_ value: Decimal, _ until: Int?) -> AmountSentence {
            let end: String = until.map { " until " + String($0) } ?? ""
            return "\(amount: amount(value)) a month\(end)"
        }
        switch change {
        case .pay(let share, let year):
            let percent = AmountFormat.percent(abs(share), digits: 0, locale: locale)
            return AmountSentence("from \(String(year)), \(percent) \(share < 0 ? "less" : "more") pay")
        case .noPay(let year): return AmountSentence("\(String(year)), no pay for a year")
        case .cost(let value, let until), .income(let value, let until): return monthly(value, until)
        case .once(let value, let year): return "\(amount: amount(value)) in \(String(year))"
        }
    }

    /// Under the date while an idea is tried: "A year off: 2031, no pay for
    /// a year."
    static func tried(_ option: PlanIdea.Option, currency: CurrencyCode, locale: Locale = .current)
        -> AmountSentence {
        guard !option.isIn else { return AmountSentence("Without this idea of your plan: \(option.idea.name).") }
        return AmountSentence("\(option.idea.name): ")
            + detail(option.change, currency: currency, locale: locale) + "."
    }

    /// "Dec 2045", "Today" or "No date".
    static func day(_ day: StopDay, locale: Locale = .current) -> String {
        switch day {
        case .monday(let date): AmountFormat.monthAndYear(date, locale: locale)
        case .now: "Today"
        case .never: "No date"
        }
    }

    /// "3.2 years later", "17 months sooner", "Same date".
    static func moved(_ effect: TrialEffect, locale: Locale = .current) -> String {
        guard let sooner = effect.mondaysSooner else {
            return effect.after == .never ? "No date works with it" : "There's no date without it"
        }
        guard sooner != 0 else { return "Same date" }
        return StopWords.length(ofWeeks: abs(sooner), locale: locale) + (sooner > 0 ? " sooner" : " later")
    }
}

#Preview("Or try one of these") {
    PlanPreviewHost(model: AppModel.preview()) { session in
        ScrollView {
            PlanIdeaList(session: session).onCard().padding()
        }
        .background(Palette.page)
    }
}
