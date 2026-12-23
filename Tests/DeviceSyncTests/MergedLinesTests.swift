import Foundation
import Model
import Storage
import Testing
import TestSupport
import Tracker
@testable import DeviceSync

/// The same month imported on two devices that weren't in sync yet.
@Suite struct MergedLinesTests {
    static let account: AccountID = "conto-fineco"

    /// Adds October's lines to the account, and its balance on 31 October.
    private func importOctober(on device: TestDevice, _ lines: [(CalendarDate, BankLineID, Decimal)], balance: Decimal) throws {
        let folder = LibraryFolder(root: device.library.url, files: LocalFileAccess())
        let before = try folder.load().library
        var library = before
        for (date, id, amount) in lines {
            library.upsert(BankLine(account: Self.account, date: date, id: id, amount: amount, text: "\(id)",
                                    statementClass: amount > 0 ? .income : .spending, source: .import))
        }
        library.upsert(Valuation(account: Self.account, date: "2026-10-31", balance: balance, source: .import))
        library.countLines(of: Self.account)
        try folder.save(library, previous: before)
    }

    private func value(on device: TestDevice) throws -> Valuation {
        let library = try LibraryFolder(root: device.library.url, files: LocalFileAccess()).load().library
        return try #require(library.valuations(for: Self.account).first { $0.date == "2026-10-31" })
    }

    private func opening(_ device: TestDevice) throws -> Decimal {
        let library = try LibraryFolder(root: device.library.url, files: LocalFileAccess()).load().library
        return try #require(library.valuations(for: Self.account).last { $0.date < "2026-10-31" }?.balance)
    }

    @Test func theAmountsFollowFromTheLinesOfBoth() async throws {
        let vault = try TestVault()
        let (mac, phone) = try await vault.pairOfDevices()
        let opening = try opening(mac)
        // The Mac's file ends on the 20th, and the iPhone's lacks the first line.
        try importOctober(on: mac, [("2026-10-05", "shop", -40), ("2026-10-12", "refund", 15)], balance: opening - 25)
        vault.clock.advance(60)
        try importOctober(on: phone, [("2026-10-12", "refund", 15), ("2026-10-27", "pay", 3000), ("2026-10-28", "rent", -900)],
                          balance: opening + 2075)
        vault.clock.advance(60)
        try await phone.sync.sync()
        try await vault.settle(mac, phone)

        for device in [mac, phone] {
            let value = try value(on: device)
            #expect(value.moneyIn == 3015)
            #expect(value.moneyOut == 940)
            #expect(value.balance == opening + 2075)
        }
        #expect(try mac.contents() == phone.contents())
    }

    /// The balance that the lines add up to counts, though the other is later.
    @Test func theBalanceTheLinesAddUpToCounts() async throws {
        let vault = try TestVault()
        let (mac, phone) = try await vault.pairOfDevices()
        let opening = try opening(mac)
        try importOctober(on: phone, [("2026-10-05", "shop", -40), ("2026-10-27", "pay", 3000)], balance: opening + 2960)
        try await phone.sync.sync()
        vault.clock.advance(60)
        try importOctober(on: mac, [("2026-10-05", "shop", -40)], balance: opening - 40)
        try await vault.settle(mac, phone)
        for device in [mac, phone] {
            #expect(try value(on: device).balance == opening + 2960)
            #expect(try value(on: device).moneyIn == 3000)
        }
        #expect(await mac.sync.conflicts().filter { $0.valuation?.field == "balance" }.isEmpty)
    }

    /// Only what changed is counted again: money in and out typed by hand
    /// stays when another account's lines come in, and on a device that joins.
    @Test func amountsTypedByHandStay() async throws {
        let vault = try TestVault()
        let mac = try await vault.first()
        let opening = try opening(mac)
        try importOctober(on: mac, [("2026-10-05", "shop", -40)], balance: opening - 40)
        let folder = LibraryFolder(root: mac.library.url, files: LocalFileAccess())
        let before = try folder.load().library
        var library = before
        var typed = try value(on: mac)
        (typed.moneyIn, typed.moneyOut) = (100, 140)
        library.upsert(typed)
        try folder.save(library, previous: before)
        try await mac.sync.sync()

        let phone = try vault.device("iPhone")
        try await vault.pair(phone, via: mac)
        try await vault.settle(mac, phone)
        // Another account's line comes in to the Mac.
        let phoneFolder = LibraryFolder(root: phone.library.url, files: LocalFileAccess())
        let phoneBefore = try phoneFolder.load().library
        var changed = phoneBefore
        changed.upsert(BankLine(account: "conto-deposito", date: "2026-10-09", id: "fee", amount: -2, text: "Fee",
                                statementClass: .spending, source: .import))
        try phoneFolder.save(changed, previous: phoneBefore)
        try await vault.settle(phone, mac)
        for device in [mac, phone] {
            #expect(try value(on: device).moneyIn == 100)
            #expect(try value(on: device).moneyOut == 140)
        }
    }

    /// Nothing is written over and over once it's counted.
    @Test func countingStops() async throws {
        let vault = try TestVault()
        let (mac, phone) = try await vault.pairOfDevices()
        let opening = try opening(mac)
        try importOctober(on: mac, [("2026-10-05", "shop", -40)], balance: opening - 40)
        try importOctober(on: phone, [("2026-10-06", "shop", -50)], balance: opening - 50)
        try await vault.settle(mac, phone)
        for device in [mac, phone] {
            let report = try await device.sync.sync()
            #expect(report.changedPaths.isEmpty)
        }
        #expect(try mac.contents() == phone.contents())
    }
}
