import Glance
import Model
import Planner
import SwiftUI

/// How every try ends (UI.md, "Undo and Keep"): what the changes being
/// tried do to your last Monday, with *Undo* and *Keep*. It's there while
/// there's a trial (``TrialStore``), over Budget, Ahead and Ahead's sheets,
/// and says why when one ended on its own. Holding *Keep*, or its arrow on
/// the Mac, offers *Keep as a New Plan…*.
struct TrialBar: View {
    /// Whether the move is told in Mondays, as a budget's is.
    var inMondays = false
    /// Called once the changes are kept, such as to close a sheet.
    var onKeep: () -> Void = {}

    @Environment(TrialStore.self) private var trials
    @Environment(LibraryStore.self) private var library
    @Environment(PlusStore.self) private var plus
    @Environment(AppNavigation.self) private var navigation
    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isNaming = false
    @State private var newName = ""

    var body: some View {
        Group {
            if let notice = trials.notice {
                bar {
                    Text(verbatim: notice)
                        .font(.app(.subheadline))
                        .foregroundStyle(Palette.ink)
                        // A failed save's message has the plan's ID, from its name.
                        .privacySensitiveInFeedback()
                    Spacer(minLength: Metrics.xs)
                    Button("OK") { trials.notice = nil }
                        .buttonStyle(.bordered)
                }
            } else if trials.trial != nil {
                bar {
                    words
                    Spacer(minLength: Metrics.xs)
                    Button("Undo") { trials.undo() }
                        .buttonStyle(.bordered)
                    keep
                }
            }
        }
        .animation(reduceMotion ? nil : .snappy, value: trials.trial == nil && trials.notice == nil)
        .alert("Keep as a new plan", isPresented: $isNaming) {
            TextField("Name", text: $newName)
            Button("Keep") { keepAsNewPlan() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("A new plan with what you're trying. This plan stays as it was.")
        }
    }

    @ViewBuilder
    private var keep: some View {
        Group {
            #if os(macOS)
            // The Mac draws a menu with an action of its own as a gray button.
            Button("Keep") { keepInPlan() }
                .buttonStyle(.borderedProminent)
            Menu {
                keepAsNew
            } label: {
                Label("More ways to keep it", systemImage: "chevron.down")
                    .labelStyle(.iconOnly)
            }
            .menuStyle(.button)
            .buttonStyle(.bordered)
            .menuIndicator(.hidden)
            #else
            Menu {
                keepAsNew
            } label: {
                Text("Keep")
            } primaryAction: {
                keepInPlan()
            }
            .menuStyle(.button)
            .buttonStyle(.borderedProminent)
            .accessibilityHint("Hold it to keep the change as a new plan")
            #endif
        }
        .fixedSize()
        .disabled(trials.outcome.hasFailed || !library.canEdit)
    }

    private var keepAsNew: some View {
        Button("Keep as a New Plan…") {
            newName = ""
            plus.unlock(.morePlans) { isNaming = true }
        }
    }

    private func keepInPlan() {
        trials.keep()
        // A save the library refused leaves the trial and says why.
        if trials.trial == nil { onKeep() }
    }

    private func keepAsNewPlan() {
        do {
            guard let id = try trials.keepAsNewPlan(named: newName) else { return }
            onKeep()
            navigation.showPlan(id)
        } catch {
            trials.notice = LibraryStore.describe(error)
        }
    }

    @ViewBuilder
    private var words: some View {
        switch trials.outcome {
        case .failed(let reason):
            Text(verbatim: reason)
                .font(.app(.footnote))
                .foregroundStyle(Palette.negative)
                .privacySensitiveInFeedback()
        case .working(let effect):
            HStack(spacing: Metrics.s) {
                ProgressView().controlSize(.small)
                Text(verbatim: effect.map { lines($0).title } ?? "Working it out…")
                    .font(.app(.callout).weight(.semibold))
                    .foregroundStyle(Palette.secondaryInk)
            }
            .privacySensitiveInFeedback()
        case .found(let effect):
            let lines = lines(effect)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: lines.title)
                    .font(.app(.subheadline).weight(.semibold))
                    .foregroundStyle(color(effect))
                    .contentTransition(.numericText())
                if let detail = lines.detail {
                    Text(verbatim: detail)
                        .font(.app(.caption))
                        .foregroundStyle(Palette.secondaryInk)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .privacySensitiveInFeedback()
            .accessibilityElement(children: .combine)
        }
    }

    private func lines(_ effect: TrialEffect) -> TrialWords.Lines {
        TrialWords.lines(effect, inMondays: inMondays, birthDate: library.settings.person?.birthDate, locale: locale)
    }

    private func color(_ effect: TrialEffect) -> Color {
        guard effect.pick == nil, let sooner = effect.mondaysSooner, sooner != 0 else { return Palette.ink }
        return sooner > 0 ? Palette.positive : Palette.warning
    }

    private func bar(@ViewBuilder content: () -> some View) -> some View {
        let shape = RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous)
        return HStack(spacing: Metrics.s) { content() }
            .padding(.leading, Metrics.l)
            .padding(.trailing, Metrics.s)
            .padding(.vertical, Metrics.s)
            .frame(maxWidth: 560)
            .background {
                // Solid, so the rows it's over don't show through its words.
                shape.fill(Palette.card)
                    .shadow(color: .black.opacity(0.18), radius: 14, y: 4)
            }
            .overlay { shape.strokeBorder(Palette.border, lineWidth: 0.5) }
            .accessibilityElement(children: .contain)
    }
}

extension View {
    /// The bar that ends what's tried, over the bottom of a page.
    func trialBar(inMondays: Bool = false, padding: CGFloat = Metrics.l, onKeep: @escaping () -> Void = {})
        -> some View {
        safeAreaInset(edge: .bottom) {
            TrialBar(inMondays: inMondays, onKeep: onKeep)
                .padding(.horizontal, padding)
                .padding(.bottom, Metrics.s)
        }
    }
}

/// A trial's effect in words.
enum TrialWords {
    /// What the bar says: the move, or the day picked, and a line under it.
    struct Lines: Equatable {
        var title: String
        var detail: String?
    }

    /// "9 months later" over "November 12, 2040, at 52"; for a day picked
    /// "April 13, 2037, at 49" over "Works in 5 of 10 futures".
    static func lines(_ effect: TrialEffect, inMondays: Bool, birthDate: CalendarDate?, locale: Locale = .current)
        -> Lines {
        func dated(_ date: CalendarDate) -> String {
            let day = AmountFormat.longDate(date, locale: locale)
            return birthDate.map { "\(day), at \($0.wholeYears(to: date))" } ?? day
        }
        if let pick = effect.pick { return Lines(title: dated(pick.day), detail: works(pick)) }
        return Lines(title: text(effect, inMondays: inMondays, locale: locale), detail: effect.after.date.map(dated))
    }

    /// "Works in 5 of 10 futures", rounded down, so it never says more than
    /// was found; "Works in 37 of 100 futures" between two tenths, where the
    /// tenth would hide much of it.
    static func works(_ pick: StopChance) -> String {
        let of100 = pick.worksOf100
        return of100 % 10 == 0 ? "Works in \(of100 / 10) of 10 futures" : "Works in \(of100) of 100 futures"
    }

    static func text(_ effect: TrialEffect, inMondays: Bool = true, locale: Locale = .current) -> String {
        if let sooner = effect.mondaysSooner {
            if sooner == 0 { return "The date stays the same" }
            let length = inMondays ? Wording.count(abs(sooner), "Monday")
                : StopWords.length(ofWeeks: abs(sooner), locale: locale)
            return length + (sooner > 0 ? " sooner" : " later")
        }
        switch effect.after {
        case .never: return effect.before == .never ? "Still no date that works" : "No date works with this"
        case .now: return "You could stop today"
        case .monday(let date): return "You could stop on \(AmountFormat.mediumDate(date, locale: locale))"
        }
    }
}
