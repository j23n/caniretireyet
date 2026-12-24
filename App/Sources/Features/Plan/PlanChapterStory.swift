import Foundation
import Model
import Planner
import Tracker

/// A chapter in words (UI.md, "Ahead"): what happens in it, its values
/// marked; what a month looks like; and, once calculated, what can go
/// wrong. Amounts are a month's, in today's money, from the plan's yearly
/// ones, and hide with the eye (``AmountSentence``).
struct PlanChapterStory: Hashable, Sendable {
    /// A piece of a sentence: words, or a value, which reads in bold.
    enum Run: Hashable, Sendable {
        case text(AmountSentence)
        case value(AmountSentence)

        /// Its words and amounts.
        var sentence: AmountSentence {
            switch self {
            case .text(let sentence), .value(let sentence): sentence
            }
        }
    }

    /// A month's money in a chapter, as one bar of parts.
    struct Bar: Hashable, Sendable {
        enum Role: Hashable, Sendable {
            /// Pay that's spent.
            case spent
            /// Pay that's saved.
            case saved
            /// Pay, all spent.
            case pay
            /// What comes from savings.
            case fromSavings
            /// The tax on what's sold.
            case tax
            /// What pensions pay.
            case pensions
            /// Pensions beyond what's spent.
            case spare
        }

        struct Segment: Hashable, Sendable {
            var value: Double
            var role: Role
        }

        var segments: [Segment]
        /// The words under it: "Spent 3.000 €" on the left, "Saved 1.500 €"
        /// on the right, which is about `trailingRole`.
        var leading: AmountSentence
        var trailing: AmountSentence
        var trailingRole: Role?
        /// What it shows, for VoiceOver.
        var label: AmountSentence
        /// The month in one line, under the chapter's row: "4.500 €
        /// take-home, 3.000 € spent, 1.500 € saved a month", "3.000 € a
        /// month from your savings", "1.900 € from pensions, 1.100 € from
        /// savings".
        var summary = AmountSentence()

        var total: Double { segments.reduce(0) { $0 + $1.value } }

        /// What comes in a month: pay, or what pensions and other income pay.
        var takeHome: Double { value(of: [.spent, .saved, .pay, .pensions, .spare]) }
        /// What's spent a month.
        var spending: Double { value(of: [.spent, .pay, .fromSavings, .pensions]) }
        /// What's saved a month; below zero when it comes from savings,
        /// the tax on what's sold included.
        var saved: Double { value(of: [.saved, .spare]) - value(of: [.fromSavings, .tax]) }

        private func value(of roles: Set<Role>) -> Double {
            segments.filter { roles.contains($0.role) }.reduce(0) { $0 + $1.value }
        }
    }

    var story: [Run]
    var bar: Bar?
    /// What can go wrong in it, once calculated: sentences.
    var risks: [String]
}

extension PlanChapterStory {
    /// The words for the chapter at `index` of `model`. `results` add the
    /// tax on what's sold to retirement's bar, what an uncertain windfall
    /// is worth to the answer, and where and when futures run out.
    init(chapterAt index: Int, in model: PlanChaptersModel, results: PlanResults?, words: PlanWords) {
        let chapter = model.chapters.chapters[index]
        story = Self.sentences(chapter, model: model, words: words, results: results).enumerated()
            .flatMap { offset, sentence in offset == 0 ? sentence : [Run.text(" ")] + sentence }
        bar = Self.bar(chapter, model: model, results: results, words: words)
        risks = results.map { Self.risks(chapter, details: $0.details) } ?? []
    }

    // MARK: What happens

    static func sentences(_ chapter: PlanChapter, model: PlanChaptersModel, words: PlanWords,
                          results: PlanResults?) -> [[Run]] {
        let plan = model.plan
        var sentences: [[Run]] = []
        switch chapter.kind {
        case .working(let index) where plan.work.indices.contains(index):
            let phase = plan.work[index]
            if let net = phase.pay(in: model.start.year) {
                let spend = plan.spending.working
                var sentence: [Run] = [.text("You take home "), .value(words.monthly(net)),
                                       .text(" a month and spend "), .value(words.monthly(spend))]
                let saving = net - spend
                if saving > 0 {
                    sentence.append(.text(", so you save about \(words.monthly(saving))."))
                } else if saving < 0 {
                    sentence.append(.text(", so about \(words.monthly(-saving)) a month comes from your savings."))
                } else {
                    sentence.append(.text(", so you save nothing."))
                }
                sentences.append(sentence)
            } else {
                let name = plan.workName(index)
                sentences.append([.text("Your pay after tax as "), .value(AmountSentence(name)),
                                  .text(" isn't set yet.")])
            }
        case .working:
            break
        case .betweenWork:
            sentences.append([.text("You don't work in these years, and spend "),
                              .value(words.monthly(plan.spending.working)),
                              .text(" a month from your savings.")])
        case .bridge, .pensions:
            if chapter.items.contains(.retirement) {
                var sentence: [Run] = [.text("You stop working ")]
                if plan.retirement.age == .earliest {
                    sentence += [.value("as early as you can"),
                                 .text(", at \(model.retirementAge) in \(model.retirementYear),")]
                } else {
                    sentence += [.value("at \(model.retirementAge)"),
                                 .text(", in \(model.retirementYear),")]
                }
                let otherIncome = PlanChapterMoney.otherIncomePaid(
                    at: chapter.years.lowerBound, retirementYear: model.retirementYear, plan: plan,
                    birthYear: model.chapters.birthYear)
                let allFromSavings = chapter.kind == .bridge && otherIncome == 0
                sentence += [.text(" and spend "), .value(words.monthly(plan.spending.retired)),
                             .text(allFromSavings ? " a month, all from your savings." : " a month.")]
                sentences.append(sentence)
            }
            for case .spendingPhase(let index) in chapter.items where plan.spending.phases.indices.contains(index) {
                let phase = plan.spending.phases[index]
                sentences.append([.text("From \(phase.fromAge) you spend "),
                                  .value(AmountSentence(words.percent(phase.factor))),
                                  .text(" of that: \(words.monthly(plan.spending.retired * phase.factor)) a month.")])
            }
            for case .pension(let index) in chapter.items where plan.pensions.indices.contains(index) {
                let pension = plan.pensions[index]
                let name = plan.pensionName(index)
                let amount: AmountSentence = pension.perYear.map { words.monthly($0) } ?? "an amount to enter"
                let age = pension.fromAge.map { "\($0)" } ?? "an age to enter"
                sentences.append([.value(AmountSentence(name)), .text(" pays "), .value(amount),
                                  .text(" a month from "), .value(AmountSentence(age)), .text(".")])
            }
        }
        for case .income(let index) in chapter.items where plan.income.indices.contains(index) {
            sentences.append(incomeSentence(plan.income[index], name: plan.incomeName(index), words: words))
        }
        if !chapter.isRetired {
            for case .contribution(let index) in chapter.items + chapter.continuing
                where plan.contributions.indices.contains(index) && !plan.contributions[index].isOneOff {
                let contribution = plan.contributions[index]
                sentences.append([.value(words.monthly(contribution.perYear)), .text(" a month goes into "),
                                  .value(AmountSentence(model.accountName(contribution.account))), .text(".")])
            }
        }
        for case .contribution(let index) in chapter.items
            where plan.contributions.indices.contains(index) && plan.contributions[index].isOneOff {
            let contribution = plan.contributions[index]
            sentences.append([.text("In \(contribution.year ?? chapter.years.lowerBound) you put "),
                              .value(words.amount(contribution.amount ?? 0)),
                              .text(" into "), .value(AmountSentence(model.accountName(contribution.account))),
                              .text(".")])
        }
        for case .event(let index) in chapter.items where plan.events.indices.contains(index) {
            sentences.append(eventSentence(plan.events[index], words: words,
                                           without: results?.details.agesWithout.withoutWindfall(index),
                                           earliest: results?.headline.earliestAge))
        }
        if chapter.items.contains(.end) {
            sentences.append([.text("The plan ends at "), .value("\(plan.effectiveEndAge)"), .text(".")])
        }
        if sentences.isEmpty {
            sentences.append([.text(chapter.isRetired ? "Your pensions keep paying, and your savings cover the rest."
                                                      : "Your work keeps paying.")])
        }
        return sentences
    }

    /// "[Rent] pays [800 €] a month from 57 until 65.", "[Part-time] pays
    /// [1.500 €] a month from when you stop working until 60."
    static func incomeSentence(_ income: PlanIncome, name: String, words: PlanWords) -> [Run] {
        let amount: AmountSentence = income.perYear.map { words.monthly($0) } ?? "an amount to enter"
        let from: String = switch income.from {
        case .age(let age): " a month from \(age)"
        case .retirement: " a month from when you stop working"
        case nil: " a month"
        }
        let until = income.untilAge.map { " until \($0)" } ?? ""
        return [.value(AmountSentence(name)), .text(" pays "), .value(amount), .text(AmountSentence(from + until + "."))]
    }

    /// "In [2031] you spend [25.000 €] on [New car].", "At [62] you may
    /// receive [150.000 €] from [Inheritance], [80%] likely; without it,
    /// your earliest age would be 56."
    ///
    /// - Parameters:
    ///   - without: the earliest age if an uncertain windfall never came.
    ///   - earliest: the plan's own earliest age.
    static func eventSentence(_ event: PlanEvent, words: PlanWords, without: AgeWithout?, earliest: Int?) -> [Run] {
        var sentence: [Run]
        switch event.timing {
        case .year(let year): sentence = [.text("In "), .value("\(year)")]
        case .age(let age): sentence = [.text("At "), .value("\(age)")]
        }
        let likely = event.effectiveProbability < 1
        if event.amount < 0 {
            sentence += [.text(" you spend "), .value(words.amount(-event.amount)), .text(" on "),
                         .value(AmountSentence(event.name))]
        } else {
            sentence += [.text(likely ? " you may receive " : " you receive "), .value(words.amount(event.amount)),
                         .text(" from "), .value(AmountSentence(event.name))]
        }
        if likely {
            sentence += [.text(", "), .value(AmountSentence(words.percent(event.effectiveProbability))),
                         .text(" likely")]
            if event.amount > 0, let without, earliest != nil {
                sentence.append(.text(AmountSentence("; " + withoutSentence(without, earliest: earliest))))
            }
        }
        sentence.append(.text("."))
        return sentence
    }

    /// "without it, your earliest age would be 56", "without it, your
    /// earliest age stays 54", "without it, no age works out".
    static func withoutSentence(_ without: AgeWithout, earliest: Int?) -> String {
        guard let age = without.earliestAge else { return "without it, no age works out" }
        return age == earliest ? "without it, your earliest age stays \(age)"
            : "without it, your earliest age would be \(age)"
    }

    // MARK: What can go wrong

    /// Where and when futures run out in the chapter, from the results: the
    /// money you can draw running out before a locked account opens (in the
    /// bridge), and the age by which most of the chapter's failures happen.
    static func risks(_ chapter: PlanChapter, details: PlanResultDetails) -> [String] {
        var sentences: [String] = []
        if let bridge = PlanChapterMoney.lockedBridge(in: chapter, details: details),
           let age = bridge.accessibleFromAge {
            let perHundred = Int(wholeNumber: bridge.share * 100)
            let often = perHundred < 1 ? "fewer than 1 in 100 futures" : "\(perHundred) in 100 futures"
            sentences.append("In \(often), the money you can draw runs out before \(bridge.name) opens at \(age).")
        }
        if let age = PlanChapterMoney.mostFailuresBefore(in: chapter, details: details) {
            sentences.append("Most of the futures that run out here do so before \(age).")
        }
        return sentences
    }

    // MARK: Each month

    /// A month's money at the chapter's start: pay spent and saved while
    /// working; what comes from savings (and its tax) and what pensions pay
    /// once retired. `nil` without pay to show.
    static func bar(_ chapter: PlanChapter, model: PlanChaptersModel, results: PlanResults?, words: PlanWords)
        -> Bar? {
        let plan = model.plan
        switch chapter.kind {
        case .working(let index):
            guard plan.work.indices.contains(index), let net = plan.work[index].pay(in: model.start.year) else {
                return nil
            }
            let spend = plan.spending.working
            let pay = words.monthlyValue(net)
            let spent = words.monthlyValue(spend)
            if net >= spend {
                return Bar(segments: [Bar.Segment(value: spent, role: .spent), Bar.Segment(value: pay - spent, role: .saved)],
                           leading: "Spent \(words.monthly(spend))",
                           trailing: "Saved \(words.monthly(net - spend))", trailingRole: .saved,
                           label: "Pay of \(words.monthly(net)) a month: \(words.monthly(spend)) spent, "
                               + "\(words.monthly(net - spend)) saved",
                           summary: "\(words.monthly(net)) take-home, \(words.monthly(spend)) spent, "
                               + "\(words.monthly(net - spend)) saved a month")
            }
            return Bar(segments: [Bar.Segment(value: pay, role: .pay), Bar.Segment(value: spent - pay, role: .fromSavings)],
                       leading: "Pay \(words.monthly(net))",
                       trailing: "\(words.monthly(spend - net)) from savings", trailingRole: .fromSavings,
                       label: "You spend \(words.monthly(spend)) a month: your pay covers \(words.monthly(net)), "
                           + "your savings \(words.monthly(spend - net))",
                       summary: "\(words.monthly(net)) take-home, \(words.monthly(spend - net)) a month from savings")
        case .betweenWork:
            let spend = plan.spending.working
            return Bar(segments: [Bar.Segment(value: words.monthlyValue(spend), role: .fromSavings)],
                       leading: "Spent \(words.monthly(spend))", trailing: "All from savings", trailingRole: .fromSavings,
                       label: "\(words.monthly(spend)) a month, all from your savings",
                       summary: "\(words.monthly(spend)) a month from your savings")
        case .bridge, .pensions:
            let spend = plan.spending.retired * (chapter.spendingFactor ?? 1)
            let paidPensions = PlanChapterMoney.pensionsPaid(at: chapter.years.lowerBound, plan: plan,
                                                             birthYear: model.chapters.birthYear)
            let other = PlanChapterMoney.otherIncomePaid(at: chapter.years.lowerBound,
                                                         retirementYear: model.retirementYear, plan: plan,
                                                         birthYear: model.chapters.birthYear)
            // What pensions and other income pay, named by what's in it.
            let pensions = paidPensions + other
            let source = other == 0 ? "Pensions" : paidPensions == 0 ? "Other income" : "Income"
            let pays = other == 0 ? "pay" : "pays"
            if pensions == 0 {
                let fromSavings = words.monthlyValue(spend)
                let tax = PlanChapterMoney.monthlyTax(in: chapter, results: results)
                guard let tax, tax >= 1 else {
                    return Bar(segments: [Bar.Segment(value: fromSavings, role: .fromSavings)],
                               leading: "\(words.monthly(spend)) from savings", trailing: "", trailingRole: nil,
                               label: "\(words.monthly(spend)) a month from your savings",
                               summary: "\(words.monthly(spend)) a month from your savings")
                }
                return Bar(segments: [Bar.Segment(value: fromSavings, role: .fromSavings),
                                      Bar.Segment(value: tax, role: .tax)],
                           leading: "\(words.amount(monthly: fromSavings + tax)) from savings",
                           trailing: "\(words.amount(monthly: tax)) of it tax, on average", trailingRole: .tax,
                           label: "\(words.amount(monthly: fromSavings + tax)) a month from your savings: "
                               + "\(words.monthly(spend)) to spend and \(words.amount(monthly: tax)) of tax "
                               + "a month on average",
                           summary: "\(words.amount(monthly: fromSavings + tax)) a month from your savings, "
                               + "\(words.amount(monthly: tax)) of it tax")
            }
            let paid = words.monthlyValue(pensions)
            let spent = words.monthlyValue(spend)
            if pensions >= spend {
                return Bar(segments: [Bar.Segment(value: spent, role: .pensions),
                                      Bar.Segment(value: paid - spent, role: .spare)],
                           leading: "\(source) \(words.monthly(pensions))",
                           trailing: "\(words.monthly(pensions - spend)) to spare", trailingRole: .spare,
                           label: "\(source) \(pays) \(words.monthly(pensions)) a month, "
                               + "\(words.monthly(pensions - spend)) more than you spend",
                           summary: "\(words.monthly(pensions)) from \(source.lowercased()), "
                               + "\(words.monthly(pensions - spend)) to spare")
            }
            return Bar(segments: [Bar.Segment(value: paid, role: .pensions),
                                  Bar.Segment(value: spent - paid, role: .fromSavings)],
                       leading: "\(source) \(words.monthly(pensions))",
                       trailing: "\(words.monthly(spend - pensions)) from savings", trailingRole: .fromSavings,
                       label: "Of the \(words.monthly(spend)) you spend a month, \(source.lowercased()) \(pays) "
                           + "\(words.monthly(pensions)) and your savings \(words.monthly(spend - pensions))",
                       summary: "\(words.monthly(pensions)) from \(source.lowercased()), "
                           + "\(words.monthly(spend - pensions)) from savings")
        }
    }

    // MARK: The target mix

    /// "80% in shares", or the mix in words without shares, or "as they are
    /// today" without a target mix.
    static func mixPhrase(_ item: PlanChapter.Item, plan: PlanDocument, words: PlanWords) -> String {
        var mix = plan.portfolio.targetMix
        if case .targetMixStep(let index) = item, plan.portfolio.targetMixByAge.indices.contains(index) {
            mix = plan.portfolio.targetMixByAge[index].mix
        }
        guard let mix, mix.total > 0 else { return "as they are today" }
        let equity = (mix.shares[.equity] ?? 0) / mix.total
        guard equity > 0 else { return PlanTargetMixModel.mixSummary(mix, locale: words.locale).lowercased() }
        return "\(words.percent(equity)) in shares"
    }
}
