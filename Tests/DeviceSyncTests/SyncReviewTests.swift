import Foundation
import Model
import Storage
import SyncKit
import Testing
import TestSupport
@testable import DeviceSync

/// What the app asks about after two devices changed the same things, and what
/// it says is settled.
@Suite struct SyncReviewTests {
    private let october: CalendarDate = "2026-10-31"

    private func library(of device: TestDevice) throws -> Library {
        try LibraryFolder(root: device.library.url, files: LocalFileAccess()).load().library
    }

    private func change(_ device: TestDevice, _ body: (inout Library) -> Void) throws {
        let folder = LibraryFolder(root: device.library.url, files: LocalFileAccess()), before = try folder.load().library
        var library = before
        body(&library)
        try folder.save(library, previous: before)
    }

    private func review(on device: TestDevice, _ clock: TestClock) async throws -> SyncReview {
        SyncReview(conflicts: await device.sync.conflicts(), library: try library(of: device), now: clock.now)
    }

    private func balance(_ account: AccountID, _ amount: Decimal) -> Valuation {
        Valuation(account: account, date: october, balance: amount, source: .manual)
    }

    @Test func twoTypedBalancesAreAskedAbout() async throws {
        let vault = try TestVault()
        let (mac, phone) = try await vault.pairOfDevices()
        try change(phone) { $0.upsert(balance("fondo-pensione", 18_775)) }
        try await phone.sync.sync()
        vault.clock.advance(60)
        try change(mac) { $0.upsert(balance("fondo-pensione", 17_875)) }
        try await vault.settle(mac, phone)

        for device in [mac, phone] {
            let review = try await review(on: device, vault.clock)
            guard case .value(let question)? = review.questions.first, review.questions.count == 1 else {
                Issue.record("\(review.questions)")
                return
            }
            #expect(question.subject == .value(ValuationKey(account: "fondo-pensione", date: october), .balance))
            #expect(question.versions.map(\.value) == ["17875", "18775"])
            #expect(question.versions.map(\.device) == ["Mac", "iPhone"])
            let chosen = try #require(question.applying("18775", to: library(of: device)))
            #expect(chosen.valuations(for: "fondo-pensione").last?.balance == 18_775)
            #expect(try question.counts(in: library(of: device)))
            #expect(!question.counts(in: chosen))
        }

        // The iPhone's is the right one.
        let conflict = try #require(await phone.sync.conflicts().first)
        let report = try await phone.sync.settle([SyncAnswer(conflict, .value("18775"))])
        #expect(report.changedPaths == ["history/2026/2026-10.json"])
        #expect(try await review(on: phone, vault.clock).questions.isEmpty)
        try await vault.settle(phone, mac)
        for device in [mac, phone] {
            #expect(try library(of: device).valuations(for: "fondo-pensione").last?.balance == 18_775)
            #expect(try await review(on: device, vault.clock) == SyncReview())
        }
    }

    /// A wallet's lines don't say which count is right, not even when one is
    /// what they add up to.
    @Test func twoCountsOfAWalletAreAskedAbout() async throws {
        let vault = try TestVault()
        let (mac, phone) = try await vault.pairOfDevices()
        try change(mac) {
            $0.accounts["wallet"] = Account(id: "wallet", name: "Wallet", kind: .wallet, currency: .eur,
                                            opened: "2026-09-30", values: .typed)
            $0.upsert(Valuation(account: "wallet", date: "2026-09-30", balance: 50, source: .manual))
        }
        try await vault.settle(mac, phone)
        try change(phone) { $0.upsert(balance("wallet", 50)) }
        try await phone.sync.sync()
        vault.clock.advance(60)
        try change(mac) { $0.upsert(balance("wallet", 20)) }
        try await vault.settle(mac, phone)

        for device in [mac, phone] {
            guard case .value(let question)? = try await review(on: device, vault.clock).questions.first else {
                Issue.record("Nothing was asked")
                continue
            }
            #expect(question.subject == .value(ValuationKey(account: "wallet", date: october), .balance))
            #expect(question.versions.map(\.value) == ["20", "50"])
        }
    }

    @Test func theValueThatCountsAlreadyCanBeChosen() async throws {
        let vault = try TestVault()
        let (mac, phone) = try await vault.pairOfDevices()
        try change(phone) { $0.upsert(balance("fondo-pensione", 18_775)) }
        try await phone.sync.sync()
        vault.clock.advance(60)
        try change(mac) { $0.upsert(balance("fondo-pensione", 17_875)) }
        try await vault.settle(phone, mac)
        let conflict = try #require(await mac.sync.conflicts().first)
        let report = try await mac.sync.settle([SyncAnswer(conflict, .value(conflict.shown))])
        #expect(report.changedPaths.isEmpty)
        try await vault.settle(mac, phone)
        for device in [mac, phone] { #expect(await device.sync.conflicts().isEmpty) }
    }

    /// The Mac still shows the question that the iPhone answered.
    @Test func aLateAnswerDoesNotReplaceTheOneFromAnotherDevice() async throws {
        let vault = try TestVault()
        let (mac, phone) = try await vault.pairOfDevices()
        for (device, amounts) in [(phone, (18_775, 101)), (mac, (17_875, 100))] as [(TestDevice, (Decimal, Decimal))] {
            try change(device) {
                $0.upsert(balance("fondo-pensione", amounts.0))
                $0.upsert(balance("conto-deposito", amounts.1))
            }
            vault.clock.advance(60)
        }
        try await vault.settle(mac, phone)
        let seen = await mac.sync.conflicts()
        #expect(seen.count == 2)

        let pension = try #require(await phone.sync.conflicts().first { $0.location.contains("2026-10-31|fondo-pensione") })
        try await phone.sync.settle([SyncAnswer(pension, .value("18775"))])
        try await vault.settle(phone, mac)
        // One of the two is answered already, so neither counts.
        let answers = seen.map { SyncAnswer($0, .value($0.versions[0].value)) }
        let late = answers.filter { $0.location == pension.location }
        #expect(late.count == 1)
        await #expect(throws: EncryptedLibraryError.answeredAlready(late)) { try await mac.sync.settle(answers) }
        #expect(await mac.sync.conflicts().map(\.location) == seen.filter { $0.location != pension.location }.map(\.location))
        try await vault.settle(mac, phone)
        for device in [mac, phone] {
            #expect(try library(of: device).valuations(for: "fondo-pensione").last?.balance == 18_775)
        }
    }

    @Test func anAnswerIsReplacedOnlyWhileItStillCounts() async throws {
        let vault = try TestVault()
        let (mac, phone) = try await vault.pairOfDevices()
        try change(phone) { $0.upsert(balance("fondo-pensione", 18_775)) }
        vault.clock.advance(60)
        try change(mac) { $0.upsert(balance("fondo-pensione", 17_875)) }
        try await vault.settle(mac, phone)
        let conflict = try #require(await mac.sync.conflicts().first)
        try await mac.sync.settle([SyncAnswer(conflict, .value("18000"))])
        // Undone, and answered again.
        try await mac.sync.settle([SyncAnswer(conflict, .value(conflict.shown), replacing: "18000")])
        try await mac.sync.settle([SyncAnswer(conflict, .value("18775"), replacing: conflict.shown)])
        try await vault.settle(mac, phone)
        try change(phone) { $0.upsert(balance("fondo-pensione", 19_000)) }
        try await vault.settle(phone, mac)
        let undo = SyncAnswer(conflict, .value(conflict.shown), replacing: "18775")
        await #expect(throws: EncryptedLibraryError.answeredAlready([undo])) { try await mac.sync.settle([undo]) }
        #expect(try library(of: mac).valuations(for: "fondo-pensione").last?.balance == 19_000)
    }

    /// Typed on this device, and not synced yet.
    @Test func anAnswerNeverReplacesAValueTypedSince() async throws {
        let vault = try TestVault()
        let (mac, phone) = try await vault.pairOfDevices()
        try change(phone) { $0.upsert(balance("fondo-pensione", 18_775)) }
        vault.clock.advance(60)
        try change(mac) { $0.upsert(balance("fondo-pensione", 17_875)) }
        try await vault.settle(mac, phone)
        let conflict = try #require(await mac.sync.conflicts().first)
        vault.clock.advance(60)

        // While it's asked for the first time, on the iPhone.
        try change(phone) { $0.upsert(balance("fondo-pensione", 19_000)) }
        let first = try SyncAnswer(#require(await phone.sync.conflicts().first), .value("18775"))
        await #expect(throws: EncryptedLibraryError.answeredAlready([first])) { try await phone.sync.settle([first]) }
        #expect(try library(of: phone).valuations(for: "fondo-pensione").last?.balance == 19_000)

        // And once it was answered and undone, on the Mac.
        try await mac.sync.settle([SyncAnswer(conflict, .value("18775"))])
        try await mac.sync.settle([SyncAnswer(conflict, .value(conflict.shown), replacing: "18775")])
        try change(mac) { $0.upsert(balance("fondo-pensione", 19_500)) }
        let again = SyncAnswer(conflict, .value("18775"), replacing: conflict.shown)
        await #expect(throws: EncryptedLibraryError.answeredAlready([again])) { try await mac.sync.settle([again]) }
        #expect(try library(of: mac).valuations(for: "fondo-pensione").last?.balance == 19_500)
    }

    @Test func aDeviceWithoutTheLibrarySettlesNothing() async throws {
        let vault = try TestVault()
        _ = try await vault.first()
        let phone = try vault.device("iPhone")
        let answer = SyncAnswer(SyncConflict(path: "history/2026/2026-10.json", location: ["valuations", "2026-10-31|directa", "cash"],
                                             versions: [.init(value: "1", device: nil), .init(value: "2", device: nil)]), .value("1"))
        await #expect(throws: SyncError.notReady) { try await phone.sync.settle([answer]) }
    }

    @Test func aCheckInDoneTwiceIsOneQuestion() async throws {
        let vault = try TestVault()
        let (mac, phone) = try await vault.pairOfDevices()
        try change(mac) {
            $0.upsert(balance("fondo-pensione", 100))
            $0.upsert(balance("conto-deposito", 200))
            $0.upsert(Valuation(account: "directa", date: october, cash: 300))
        }
        try await mac.sync.sync()
        vault.clock.advance(60)
        try change(phone) {
            $0.upsert(balance("fondo-pensione", 101))
            $0.upsert(balance("conto-deposito", 200))
            $0.upsert(Valuation(account: "directa", date: october, cash: 301))
        }
        try await vault.settle(mac, phone)
        let review = try await review(on: mac, vault.clock)
        guard case .checkIn(let checkIn)? = review.questions.first, review.questions.count == 1 else {
            Issue.record("\(review.questions)")
            return
        }
        #expect(checkIn.date == october)
        #expect(checkIn.devices.map(\.name) == ["Mac", "iPhone"])
        #expect(checkIn.values.count == 2)
    }

    @Test func aPlansAmountsAndAgesAreAskedAbout() async throws {
        let vault = try TestVault()
        let (mac, phone) = try await vault.pairOfDevices()
        let plan = try #require(try library(of: mac).settings.mainPlan)
        try change(mac) { $0.plans[plan]?.spending.retired = 30_000 }
        try await mac.sync.sync()
        vault.clock.advance(60)
        try change(phone) { $0.plans[plan]?.spending.retired = 33_600 }
        try await vault.settle(mac, phone)
        guard case .value(let question)? = try await review(on: mac, vault.clock).questions.first,
              case .plan(plan, let field) = question.subject else {
            Issue.record("no question about the plan")
            return
        }
        #expect(field.measure == .yearly)
        #expect(field.question == "What will you spend when retired?")
        #expect(question.versions.map(\.device) == ["iPhone", "Mac"])
        #expect(try question.applying("30000", to: library(of: mac))?.plans[plan]?.spending.retired == 30_000)
        #expect(try question.applying("a lot", to: library(of: mac)) == nil)
        #expect(try question.counts(in: library(of: mac)))
    }

    /// A spending line's place in a conflict is its ID.
    @Test func aPlansSpendingLineIsAskedAboutByName() async throws {
        let vault = try TestVault()
        let (mac, phone) = try await vault.pairOfDevices()
        let plan = try #require(try library(of: mac).settings.mainPlan)
        try change(mac) { $0.plans[plan]?.spending.lines[0].working += 600 }
        try await mac.sync.sync()
        vault.clock.advance(60)
        try change(phone) { $0.plans[plan]?.spending.lines[0].working += 1_200 }
        try await vault.settle(mac, phone)
        guard case .value(let question)? = try await review(on: mac, vault.clock).questions.first,
              case .plan(plan, let field) = question.subject else {
            Issue.record("no question about the plan")
            return
        }
        #expect(field.measure == .yearly)
        #expect(field.question == "What will you spend on Home while working?")
        #expect(try question.applying("12000", to: library(of: mac))?.plans[plan]?.spending.lines[0].working == 12_000)
    }

    @Test func aNoteIsSettledAndListedForAMonth() async throws {
        let vault = try TestVault()
        let (mac, phone) = try await vault.pairOfDevices()
        try change(mac) { $0.accounts["fondo-pensione"]?.notes = "From the Mac" }
        try await mac.sync.sync()
        vault.clock.advance(60)
        try change(phone) { $0.accounts["fondo-pensione"]?.notes = "From the iPhone" }
        try await vault.settle(mac, phone)
        let listed = try await review(on: mac, vault.clock)
        #expect(listed.questions.isEmpty)
        let change = try #require(listed.settled.first)
        guard case .changed(let conflict, .account("fondo-pensione")) = change.kind else { Issue.record("\(change)"); return }
        #expect(conflict.shown == "From the iPhone")
        #expect(change.field == "note")
        #expect(!change.affectsNumbers)
        vault.clock.advance(31 * 24 * 60 * 60)
        #expect(try await review(on: mac, vault.clock) == SyncReview())
    }

    @Test func whatPayIsForIsSettledForEachJob() async throws {
        let vault = try TestVault()
        let (mac, phone) = try await vault.pairOfDevices()
        try change(mac) { $0.settings.payJobs = PayJobs(since: "2026-10") }
        try await vault.settle(mac, phone)
        try change(mac) { $0.settings.payJobs?["2026-10"] = JobAmounts([.group("groceries"): 100, .tax: 50]) }
        try await mac.sync.sync()
        vault.clock.advance(60)
        try change(phone) { $0.settings.payJobs?["2026-10"] = JobAmounts([.group("groceries"): 120, .cushion: 30]) }
        try await vault.settle(mac, phone)
        for device in [mac, phone] {
            let jobs = try #require(try library(of: device).settings.payJobs)
            #expect(jobs["2026-10"] == JobAmounts([.group("groceries"): 120, .tax: 50, .cushion: 30]))
        }
        let listed = try await review(on: mac, vault.clock)
        #expect(listed.questions.isEmpty)
        let change = try #require(listed.settled.first)
        #expect(change.field == "what your pay is for")
        #expect(!change.affectsNumbers)
    }

    @Test(arguments: [false, true]) func aValueDeletedOnOneDeviceStaysUntilItsDeletedAgain(deletes: Bool) async throws {
        let vault = try TestVault()
        let (mac, phone) = try await vault.pairOfDevices()
        try change(mac) {
            $0.upsert(balance("fondo-pensione", 100))
            $0.upsert(balance("conto-deposito", 200))
        }
        try await vault.settle(mac, phone)
        try change(phone) { $0.removeValuation(ValuationKey(account: "fondo-pensione", date: october)) }
        try change(mac) {
            var value = balance("fondo-pensione", 100)
            value.note = "from the letter"
            $0.upsert(value)
        }
        try await vault.settle(mac, phone)
        let change = try #require(try await review(on: phone, vault.clock).settled.first)
        guard case .kept(let conflict, _) = change.kind else { Issue.record("\(change)"); return }
        #expect(conflict.versions.map(\.device) == ["iPhone"])
        #expect(change.affectsNumbers)
        try await phone.sync.settle([SyncAnswer(conflict, deletes ? .delete : .keep)])
        try await vault.settle(phone, mac)
        for device in [mac, phone] {
            #expect(try library(of: device).valuations(for: "fondo-pensione").contains { $0.date == october } == !deletes)
            #expect(await device.sync.conflicts().isEmpty)
        }
    }

    /// Whole files: SyncKit brings one back that another device changed.
    @Test(arguments: [false, true]) func aPlanDeletedOnOneDeviceAndChangedOnAnotherIsListed(changesLast: Bool) async throws {
        let vault = try TestVault()
        let (mac, phone) = try await vault.pairOfDevices()
        let id = try #require(try library(of: mac).plans.keys.min())
        for device in changesLast ? [mac, phone] : [phone, mac] {
            vault.clock.advance(60)
            try change(device) { if device === mac { $0.plans[id] = nil } else { $0.plans[id]?.name = "Renamed" } }
        }
        try await vault.settle(mac, phone)
        for device in [mac, phone] {
            #expect(try library(of: device).plans[id]?.name == "Renamed")
            let listed = try await review(on: device, vault.clock)
            #expect(listed.questions.isEmpty)
            let change = try #require(listed.settled.first)
            guard case .kept(let conflict, .plan(id)) = change.kind, listed.settled.count == 1 else { Issue.record("\(listed)"); return }
            #expect(conflict.versions.map(\.device) == ["Mac", "iPhone"])
        }
        // Changing it on the Mac accepts it, and deleting it settles it too.
        try change(mac) { if changesLast { $0.plans[id]?.name = "Kept" } else { $0.plans[id] = nil } }
        try await vault.settle(mac, phone)
        for device in [mac, phone] {
            #expect(try library(of: device).plans[id]?.name == (changesLast ? "Kept" : nil))
            #expect(try await review(on: device, vault.clock) == SyncReview())
        }
    }

    @Test func anAccountThatComesBackLacksItsValues() async throws {
        let vault = try TestVault()
        let (mac, phone) = try await vault.pairOfDevices()
        try change(mac) { library in
            library.accounts["fondo-pensione"] = nil
            for value in library.valuations(for: "fondo-pensione") { library.removeValuation(value.key) }
        }
        try await mac.sync.sync()
        vault.clock.advance(20 * 24 * 60 * 60)
        try change(phone) { $0.accounts["fondo-pensione"]?.name = "Renamed" }
        try await vault.settle(mac, phone)
        for device in [mac, phone] {
            let library = try library(of: device)
            #expect(library.accounts["fondo-pensione"]?.name == "Renamed")
            #expect(library.valuations(for: "fondo-pensione").isEmpty)
            let change = try #require(try await review(on: device, vault.clock).settled.first)
            guard case .kept(_, .account("fondo-pensione")) = change.kind else { Issue.record("\(change)"); return }
        }
        // For 30 days from the deletion.
        vault.clock.advance(11 * 24 * 60 * 60)
        #expect(try await review(on: mac, vault.clock) == SyncReview())
    }

    @Test func aPlanDeletedAndMadeAgainOnOneDeviceIsntListed() async throws {
        let vault = try TestVault()
        let (mac, phone) = try await vault.pairOfDevices()
        let plan = try #require(try library(of: mac).plans.values.min { $0.id < $1.id })
        try change(mac) { $0.plans[plan.id] = nil }
        try await vault.settle(mac, phone)
        #expect(try library(of: phone).plans[plan.id] == nil)
        try change(mac) { $0.plans[plan.id] = plan }
        try await vault.settle(mac, phone)
        for device in [mac, phone] {
            #expect(try library(of: device).plans[plan.id] == plan)
            #expect(try await review(on: device, vault.clock) == SyncReview())
        }
    }

    @Test func aMonthImportedOnTwoDevicesThatAddsUpIsListed() throws {
        var library = Library(accounts: [Account(id: "conto", name: "Conto", kind: .cash, currency: .eur, opened: "2020-01-01")])
        library.upsert(Valuation(account: "conto", date: "2026-09-30", balance: 100))
        library.upsert(Valuation(account: "conto", date: october, balance: 60))
        func line(_ id: BankLineID, _ device: String) -> BankLine {
            BankLine(account: "conto", date: "2026-10-05", id: id, amount: -20, statementClass: .spending, source: .import,
                     importMark: ImportMark(on: october, device: device))
        }
        library.upsert(line("shop", "MacBook"))
        library.upsert(line("train", "MacBook"))
        let now = try #require(ISO8601DateFormatter().date(from: "2026-11-05T12:00:00Z"))
        #expect(SyncReview(conflicts: [], library: library, now: now) == SyncReview())
        library.upsert(line("train", "iPhone"))
        let change = try #require(SyncReview(conflicts: [], library: library, now: now).settled.first)
        guard case .imported(let month) = change.kind else { Issue.record("\(change)"); return }
        #expect(month.devices == ["MacBook", "iPhone"])
        #expect(month.lines == 2)
        // One that doesn't add up isn't settled.
        library.upsert(Valuation(account: "conto", date: october, balance: 61))
        #expect(SyncReview(conflicts: [], library: library, now: now).settled.isEmpty)
    }
}
