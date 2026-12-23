import DeviceSync
import Foundation
import Model
import Testing
import Tracker
@testable import CanIRetireYet

/// The words for what two devices changed at once (UI.md, "Changed on two
/// devices"), with the made-up library.
struct SyncQuestionTextTests {
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()

    /// A Monday.
    private static let now = Date(timeIntervalSince1970: 1_791_208_800) // 2026-10-05 14:00
    private static let saturday = Date(timeIntervalSince1970: 1_791_062_040) // 2026-10-03 21:14

    private let text = SyncQuestionText(library: PreviewLibrary.library, locale: Locale(identifier: "en_IE"), now: Self.now, calendar: Self.calendar)

    private func conflict(_ account: String, _ values: [String], field: String = "balance") -> SyncConflict {
        let devices = ["MacBook", "iPhone", "iPad"]
        return SyncConflict(path: "history/2026/2026-09.json", location: ["valuations", "2026-09-30|\(account)", field],
                            versions: values.enumerated().map {
                                .init(value: .string($1), writtenAt: Self.saturday - Double($0) * 86_400, writer: "\($0)", device: devices[$0])
                            })
    }

    private func review(_ conflicts: [SyncConflict]) -> SyncReview {
        SyncReview(conflicts: conflicts, library: PreviewLibrary.library, now: Self.now, calendar: Self.calendar)
    }

    @Test func twoBalances() throws {
        let question = try #require(review([conflict("fondo-pensione", ["17875.12", "18775.12"])]).questions.first)
        guard case .value(let value) = question else { Issue.record("\(question)"); return }
        #expect(text.title(question) == PreviewLibrary.library.accounts["fondo-pensione"]?.name)
        #expect(text.detail(question).text == "Two balances for 30 September")
        #expect(text.action(question) == "Choose")
        #expect(text.question(value) == "Which balance is right?")
        #expect(text.value(value.versions[0].value, of: value) == .amount("€17,875.12"))
        #expect(text.written(value.versions[0]) == "MacBook · Saturday, 21:14")
        #expect(text.others(value).text == "also €18,775.12 on your iPhone")
        // The amounts are kept apart from the words, so the eye hides them.
        let explanation = text.explanation(value)
        #expect(explanation.text == "This is for Fondo pensione on 30 September. "
            + "You typed it on two devices before they could sync. On 30 June it was €17,990.35.")
        #expect(explanation.hasAmounts)
        #expect(text.outcome(SyncChoice(question: question)) == "Chosen. Your other devices follow.")
        #expect(text.outcome(SyncChoice(question: question, isOvertaken: true)) == SyncQuestionText.answeredAlready)
    }

    @Test func aCheckInDoneTwice() throws {
        let question = try #require(review([conflict("fondo-pensione", ["1", "2"]), conflict("conto-deposito", ["3", "4"])]).questions.first)
        guard case .checkIn(let checkIn) = question else { Issue.record("\(question)"); return }
        #expect(text.title(question) == "September check-in")
        #expect(text.detail(question).text == "Done on two devices, 2 balances differ")
        #expect(text.action(question) == "Compare")
        #expect(text.explanation(checkIn) == "2 balances you typed differ. What you imported is together already.")
        #expect(checkIn.devices.map(\.name) == ["iPhone", "MacBook"])
    }

    @Test func aPlansAmountIsByTheMonth() throws {
        let plan = try #require(PreviewLibrary.library.settings.mainPlan)
        let conflict = SyncConflict(path: "plans/\(plan.rawValue).json", location: ["spending", "retired"],
                                    versions: [.init(value: "36000", device: "MacBook"), .init(value: "33600", device: "iPhone")])
        let question = try #require(review([conflict]).questions.first)
        guard case .value(let value) = question else { Issue.record("\(question)"); return }
        #expect(text.detail(question).text == "Two amounts for spending when retired")
        #expect(text.value("36000", of: value).text == "€3,000 a month")
        #expect(text.written(value.versions[0]) == "MacBook")
    }

    @Test func aPaymentThatsInTwice() throws {
        let library = Self.libraryWithARepeatedPayment
        let text = SyncQuestionText(library: library, locale: Locale(identifier: "en_IE"), now: Self.now, calendar: Self.calendar)
        let payment = try #require(library.repeatedPayments().first)
        #expect(text.title(.payment(payment)) == "Conto")
        #expect(text.detail(.payment(payment)).text == "Two imports, off by €42.90")
        #expect(text.explanation(payment).hasPrefix("You imported August on two devices."))
        #expect(text.imported(payment.kept) == "MacBook, imported Saturday")
        #expect(text.countedOnce(payment).text == "Counted once, August adds up to the bank's €3,057.10.")
        #expect(text.consequence(payment).hasPrefix("The other 2 lines are already together."))
        #expect(text.chosen(.payment(payment)) == "Counted once. August adds up.")
    }

    @Test func whatsSettled() throws {
        let name = try #require(PreviewLibrary.library.accounts["fondo-pensione"]?.name)
        func settled(_ conflict: SyncConflict) throws -> SettledChange { try #require(review([conflict]).settled.first) }
        func account(_ field: String) -> SyncConflict {
            SyncConflict(path: "accounts/fondo-pensione.json", location: [field],
                         versions: [.init(value: "One", writtenAt: Self.saturday, device: "MacBook"),
                                    .init(value: "Other", writtenAt: Self.saturday - 60, device: "iPhone")])
        }
        let note = try settled(account("notes"))
        #expect(text.title(note) == "Note on \(name)")
        #expect(text.detail(note).text == "Written on two devices. The later one stays.")
        let renamed = try settled(account("name"))
        #expect(text.title(renamed) == name)
        #expect(text.detail(renamed).text == "You also named it “Other” on your iPhone. The later name stays.")
        var deleted = conflict("fondo-pensione", ["1"])
        deleted.wasDeleted = true
        deleted.location.removeLast()
        let kept = try settled(deleted)
        #expect(text.title(kept) == "\(name), 30 September")
        #expect(text.detail(kept).text == "Deleted on your MacBook, but changed on another. It stays.")
        func revived(_ path: String) -> SyncConflict {
            SyncConflict(path: path, location: [], versions: [.init(value: .null, writtenAt: Self.saturday, device: "MacBook"),
                                                              .init(value: .null, writtenAt: Self.saturday + 60, device: "iPhone")], wasDeleted: true)
        }
        let account = try settled(revived("accounts/fondo-pensione.json"))
        #expect(text.title(account) == name)
        #expect(text.detail(account).text
            == "Deleted on your MacBook, but changed on your iPhone. It stays, without what was deleted with it.")
        let id = try #require(PreviewLibrary.library.plans.keys.min())
        let plan = try settled(revived("plans/\(id).json"))
        #expect(text.title(plan) == PreviewLibrary.library.plans[id]?.name)
        #expect(text.detail(plan).text == "Deleted on your MacBook, but changed on your iPhone. It stays.")
    }

    /// A made-up August with a dinner that the second file books a day later.
    static let libraryWithARepeatedPayment: Library = {
        var library = Library(accounts: [Account(id: "conto", name: "Conto", kind: .cash, currency: .eur, opened: "2020-01-01")])
        library.upsert(Valuation(account: "conto", date: "2026-07-31", balance: 1000))
        library.upsert(Valuation(account: "conto", date: "2026-08-31", balance: Decimal(string: "3057.1")))
        func add(_ date: CalendarDate, _ id: BankLineID, _ cents: Int, _ mark: ImportMark) {
            library.upsert(BankLine(account: "conto", date: date, id: id, amount: Decimal(cents) / 100,
                                    statementClass: cents > 0 ? .income : .spending, source: .import, importMark: mark))
        }
        add("2026-08-01", "rent", -90_000, "2026-10-03 aaaaaaaa MacBook")
        add("2026-08-14", "dinner", -4_290, "2026-10-03 aaaaaaaa MacBook")
        add("2026-08-15", "dinner-2", -4_290, "2026-10-04 bbbbbbbb iPhone")
        add("2026-08-27", "pay", 300_000, "2026-10-03 aaaaaaaa MacBook")
        return library
    }()
}

/// Answering the questions in the app.
@MainActor
struct SyncQuestionStoreTests {
    private func store(_ library: Library) throws -> EncryptedSyncStore {
        let defaults = try #require(UserDefaults(suiteName: "SyncQuestionStoreTests"))
        return EncryptedSyncStore(library: .inMemory(library), preferences: AppPreferences(defaults: defaults), isEnabled: false)
    }

    @Test func anAccountsPageFindsTheQuestionAboutItsValue() throws {
        let sync = try store(PreviewLibrary.library)
        let key = ValuationKey(account: "fondo-pensione", date: "2026-09-30")
        #expect(sync.question(for: key)?.value == nil)
        sync.showConflicts([SyncConflict(path: "history/2026/2026-09.json", location: ["valuations", "2026-09-30|fondo-pensione", "balance"],
                                         versions: [.init(value: "1", device: "MacBook"), .init(value: "2", device: "iPhone")])])
        #expect(sync.review.questions.count == 1)
        #expect(sync.question(for: key)?.value.versions.map(\.value) == ["1", "2"])
    }

    /// The question comes back after Undo, until its value changes.
    @Test func anUndoneQuestionGoesOnceItsValueChanges() throws {
        let sync = try store(PreviewLibrary.library)
        let key = ValuationKey(account: "fondo-pensione", date: "2026-09-30")
        var value = try #require(sync.library.library.valuations(for: key.account).first { $0.date == key.date })
        let balance = try #require(value.balance)
        func conflict(_ other: String) -> SyncConflict {
            SyncConflict(path: "history/2026/2026-09.json", location: ["valuations", "2026-09-30|fondo-pensione", "balance"],
                         versions: [.init(value: .string("\(balance)"), device: "MacBook"), .init(value: .string(other), device: "iPhone")])
        }
        sync.reopened = [ValueConflict(conflict: conflict("1"), subject: .value(key, .balance))]
        #expect(sync.question(for: key)?.value.conflict == conflict("1"))
        // Two devices changed it again: only that is asked.
        sync.showConflicts([conflict("2")])
        #expect(sync.review.questions.count == 1)
        #expect(sync.question(for: key)?.value.conflict == conflict("2"))
        sync.showConflicts([])
        value.balance = balance + 1
        try sync.library.update { $0.upsert(value) }
        #expect(sync.review.questions.isEmpty)
    }

    /// A check-in's sheet stays open for the accounts that are left.
    @Test func aRefusedAnswerIsSaidWhereItsValuesAreStillAsked() throws {
        func question(_ accounts: String...) throws -> SyncQuestion {
            let conflicts = accounts.map {
                SyncConflict(path: "history/2026/2026-09.json", location: ["valuations", "2026-09-30|\($0)", "balance"],
                             versions: [.init(value: "1"), .init(value: "2")])
            }
            return try #require(SyncReview(conflicts: conflicts, library: PreviewLibrary.library).questions.first)
        }
        let sync = try store(PreviewLibrary.library)
        let checkIn = try question("conto-deposito", "fondo-pensione"), left = try question("fondo-pensione")
        sync.lastChoice = SyncChoice(question: checkIn)
        #expect(sync.refusal(for: left) == nil)
        sync.lastChoice = SyncChoice(question: checkIn, isOvertaken: true)
        #expect(sync.refusal(for: left) == SyncQuestionText.answeredAlready)
        sync.lastChoice = SyncChoice(question: try question("conto-deposito"), isOvertaken: true)
        #expect(sync.refusal(for: left) == nil)
    }

    @Test func aPaymentCountsOnceUntilItsUndone() async throws {
        let before = SyncQuestionTextTests.libraryWithARepeatedPayment
        let sync = try store(before)
        guard case .payment(let payment)? = sync.review.questions.first else { Issue.record("no question"); return }
        try sync.countOnce(payment)
        #expect(sync.review.questions.isEmpty)
        let choice = try #require(sync.lastChoice)
        try await sync.undo(choice)
        #expect(sync.lastChoice == nil)
        #expect(sync.library.library == before)
        #expect(sync.review.questions == [.payment(payment)])
    }

    @Test func twoPaymentsAreAskedAboutAgainOnceUndone() async throws {
        let before = SyncQuestionTextTests.libraryWithARepeatedPayment
        let sync = try store(before)
        guard case .payment(let payment)? = sync.review.questions.first else { Issue.record("no question"); return }
        try sync.countBoth(payment)
        #expect(sync.review.questions.isEmpty)
        let choice = try #require(sync.lastChoice)
        #expect(choice.countsBoth)
        try await sync.undo(choice)
        #expect(sync.library.library == before)
        #expect(sync.review.questions == [.payment(payment)])
    }
}
