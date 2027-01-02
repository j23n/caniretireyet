import Glance
import Model
import Planner
import SwiftUI
import Tracker

/// *The latest* (UI.md, "Today"): what changed last, from what came in to
/// net worth, and the next milestone.
struct TodayLatest: View {
    let plan: PlanDocument?
    let results: PlanResults?
    let today: CalendarDate

    @Environment(LibraryStore.self) private var library
    @Environment(PlanStore.self) private var plans
    @Environment(SpendingStore.self) private var spendingStore
    @Environment(AppNavigation.self) private var navigation

    var body: some View {
        let moved = library.valuator.changeSinceLastCheckIn(asOf: today).map { library.valuator.whatMoved($0) }
        VStack(alignment: .leading, spacing: Metrics.m) {
            SectionHeader("The latest")
                .padding(.horizontal, Metrics.xs)
            if let moved { changed(moved) }
            milestone
        }
    }

    private func changed(_ moved: WhatMoved) -> some View {
        NavigationLink {
            WhatChangedScreen(moved: moved, today: today)
        } label: {
            WhatChangedTile(moved: moved, month: spendingStore.spent(in: moved), today: today)
        }
        .buttonStyle(.plain)
        .accessibilityHint("Shows all of it")
    }

    @ViewBuilder
    private var milestone: some View {
        if let plan {
            Button {
                navigation.showSoFar()
            } label: {
                MilestoneTile(content: MilestoneTileContent(TodayMilestones.of(plan, results: results, library: library,
                                                                               plans: plans),
                                                            hasResults: results != nil, library: library),
                              planName: plan.name, today: today)
                    .frame(minHeight: Self.tileHeight)
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityHint("Shows your milestones on So far")
        }
    }

    private static let tileHeight: CGFloat = 112
}

// MARK: - What changed

/// "🗓️ What changed in November" as a card: a bar for each of
/// ``TodayMoved/whatChanged(_:)``'s lines, each from where the one before
/// left off, with its name and amount under it.
struct WhatChangedTile: View {
    let moved: WhatMoved
    /// What Spending says was spent in the same month.
    let month: WhatMoved.SpentInMonth?
    let today: CalendarDate

    @Environment(\.locale) private var locale

    var body: some View {
        ColorTile(padding: Metrics.l) {
            HStack(spacing: Metrics.s) {
                TileLabel(TodayText.whatChangedTitle(from: moved.from, to: moved.to, today: today, locale: locale),
                          emoji: "🗓️")
                    .privacySensitiveInFeedback()
                Spacer(minLength: Metrics.s)
                RowChevron()
            }
            WhatChangedSteps(lines: TodayMoved.whatChanged(moved, month: month))
                .padding(.top, Metrics.m)
        }
        .accessibilityElement(children: .combine)
    }
}

/// *What changed*'s bars and what's under them. While amounts are hidden
/// the bars keep their proportions; in a feedback screenshot they hide.
struct WhatChangedSteps: View {
    let lines: [TodayMovedLine]
    var height: CGFloat = 136

    private var gap: CGFloat { lines.count > 5 ? 6 : 10 }

    var body: some View {
        VStack(spacing: Metrics.s) {
            bars
                .frame(minHeight: height, maxHeight: .infinity)
                .privacySensitiveInFeedback()
                .accessibilityHidden(true)
            EqualColumns(spacing: gap) {
                ForEach(lines) { line in
                    VStack(spacing: 1) {
                        Text(line.title)
                            .font(.app(.caption))
                            .foregroundStyle(Palette.secondaryInk)
                        AmountText(line.amount, signed: !(line.kind == .cameIn || line.kind == .saved))
                            .font(.app(.footnote).weight(.semibold))
                            .foregroundStyle(Palette.ink)
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .combine)
                }
            }
            // As many as eight have to fit beside each other.
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        }
    }

    private var bars: some View {
        let steps = TodayMoved.steps(lines), levels = TodayMoved.levels(lines)
        let low = min(steps.map(\.lowerBound).min() ?? 0, 0)
        let high = max(steps.map(\.upperBound).max() ?? 0, 0)
        let colors = lines.map(\.kind.color)
        return Canvas { context, size in
            let span = (high - low).doubleValue
            guard span > 0, !steps.isEmpty else { return }
            let width = (size.width - gap * CGFloat(steps.count - 1)) / CGFloat(steps.count)
            func y(_ value: Decimal) -> CGFloat {
                1 + (size.height - 2) * CGFloat(1 - (value - low).doubleValue / span)
            }
            for (index, step) in steps.enumerated() {
                let x = CGFloat(index) * (width + gap)
                let top = y(step.upperBound)
                let bar = CGRect(x: x, y: top, width: width, height: max(y(step.lowerBound) - top, 3))
                context.fill(Path(roundedRect: bar, cornerRadius: 5), with: .color(colors[index]))
                guard index + 1 < steps.count else { continue }
                var lead = Path()
                lead.move(to: CGPoint(x: x + width, y: y(levels[index])))
                lead.addLine(to: CGPoint(x: x + width + gap, y: y(levels[index])))
                context.stroke(lead, with: .color(Palette.mutedInk), lineWidth: 1)
            }
            if low < 0 {
                var zero = Path()
                zero.move(to: CGPoint(x: 0, y: y(0)))
                zero.addLine(to: CGPoint(x: size.width, y: y(0)))
                context.stroke(zero, with: .color(Palette.axis), lineWidth: 1)
            }
        }
    }
}

/// All of what changed (UI.md, "What changed"): the bars, your
/// pay with everything that went into it, and what moved net worth.
struct WhatChangedScreen: View {
    let moved: WhatMoved
    let today: CalendarDate

    @Environment(LibraryStore.self) private var library
    @Environment(SpendingStore.self) private var spendingStore
    @Environment(AppNavigation.self) private var navigation
    @Environment(\.pageLayout) private var layout
    @Environment(\.locale) private var locale

    var body: some View {
        let month = spendingStore.spent(in: moved)
        let lines = TodayMoved.whatChanged(moved, month: month)
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.m) {
                Card {
                    WhatChangedSteps(lines: lines, height: 200)
                    SavingAsTimeText(saved: moved.saved, markets: moved.markets,
                                     yearlySpending: library.mainPlan?.spending.retired)
                    if let words = TodayMoved.elsewhereWords(month, in: lines, currency: library.baseCurrency,
                                                              locale: locale) {
                        AmountSentenceText(words)
                            .font(.app(.footnote))
                            .foregroundStyle(Palette.secondaryInk)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                TileGrid {
                    if let pay = moved.pay {
                        TodayPayTile(moved: moved, pay: pay, month: month)
                            .tileSize(.wide)
                    }
                    TodayMovedTile(moved: moved)
                        .tileSize(.wide)
                }
                CardRows {
                    Button { navigation.showAccounts() } label: {
                        EmojiRow("Accounts", emoji: "🏦", tint: CategoryTint(.blue), detail: "What each has now")
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(layout.gutter)
            .frame(maxWidth: Metrics.readableWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(Palette.page)
        .personalNavigationTitle(TodayText.whatChangedTitle(from: moved.from, to: moved.to, today: today,
                                                            locale: locale),
                                 hidden: "What changed")
    }
}

extension IdeaStore.Basis {
    /// The plan as it's saved, with its day once it's known.
    @MainActor
    init(plan: PlanDocument, library: LibraryStore, trials: TrialStore, plans: PlanStore) {
        let shown = StopDayShown.saved(plan.id, trials: trials, plans: plans)
        self.init(plan: plan, revision: library.revision, day: shown.isWorking ? nil : shown.day)
    }
}

#Preview("The latest") {
    NavigationStack {
        ScrollView {
            TodayLatest(plan: PreviewLibrary.us.settings.mainPlan.flatMap { PreviewLibrary.us.plans[$0] }, results: nil,
                        today: .today())
                .padding()
        }
        .background(Palette.page)
    }
    .previewEnvironment(PreviewLibrary.us)
}
