import Foundation
import Importer
import Model
import Testing
import Tracker
@testable import CanIRetireYet

/// Bringing in a bank's files (UI.md, "Files from the bank"): what each line
/// becomes, and the words, on a made-up month of the example library.
struct FilesTests {
    private static let file = (name: ImportPreviewData.octoberFileName, data: Data(ImportPreviewData.october.utf8))

    private func flow(_ library: Library = PreviewLibrary.library) -> ImportFlow {
        var flow = ImportFlow(library: library)
        flow.open(files: [Self.file])
        return flow
    }

    private var words: FilesWords {
        FilesWords(accounts: PreviewLibrary.library.accounts, locale: Locale(identifier: "en_US"))
    }

    @Test func whatEachLineBecomes() throws {
        let flow = flow()
        #expect(flow.blockers.isEmpty)
        let brought = try #require(flow.brought)
        #expect(brought.lines.count == 14 && brought.newCount == 14)
        #expect(brought.lines(.toSort).map(\.line.suggestedPhrase) 
            == ["Luca", "Studio Ferri", "Asilo nido ottobre", "Bottega Linden", "Luca"])
        #expect(brought.lines(.cameIn).map(\.line.amount) == [3400])
        #expect(brought.monthToSort == "2026-10")
        // The same ones sorting then goes through.
        let library = try #require(flow.planned?.library)
        let month = Valuator(library: library).budgetMonth("2026-10", in: library)
        #expect(Set(SortQueue.unsorted(month).map(\.id)) == Set(brought.lines(.toSort).map(\.id)))
        #expect(FilesWords.title(brought) == "14 lines, and 5 need you")
        #expect(FilesWords.bringIn(brought) == "Bring In 14 Lines" && FilesWords.doneTitle(brought) == "14 lines are in")
        #expect(FilesWords.doneTitle(LinesBroughtIn([], before: Library(), after: Library())) == "The balance is in")
        #expect(words.sort(brought) == "Sort the 5")
        #expect(words.detail(.toSort, brought.lines(.toSort)) == "Luca, Bottega Linden, Asilo nido ottobre and 1 more")
        #expect(words.detail(.moved, brought.lines(.moved)) == "Giroconto a Conto deposito, not spent")
    }

    @Test func theSameFileAgain() throws {
        var library = try #require(flow().planned?.library)
        let again = try #require(flow(library).brought)
        #expect(again.newCount == 0 && again.lines(.here).count == 14)
        #expect(FilesWords.title(again) == "14 lines, all already here")
        // One the library lacks is brought in, the others stay.
        let gone = try #require(again.lines.first { $0.line.text == "Studio Ferri" }?.line)
        library.months["2026-10"]?.lines.removeAll { $0.key == gone.key }
        let one = try #require(flow(library).brought)
        #expect(one.newCount == 1 && one.lines(.toSort).map(\.id) == [gone.key])
        #expect(FilesWords.title(one) == "14 lines, and 1 needs you")
        #expect(FilesWords.bringIn(one) == "Bring In 1 Line" && words.sort(one) == "Sort It")
    }

    @Test func aFileWithoutItsAccount() {
        var flow = ImportFlow(library: PreviewLibrary.library)
        flow.open(files: [(ImportPreviewData.statementFileName, Data(ImportPreviewData.statement.utf8))])
        #expect(flow.batchFileWithoutAccount != nil && flow.brought?.lines.isEmpty != false)
        #expect(FilesWords.bringIn(flow.brought) == "Bring It In")
    }

    @Test func sortingTwoMonths() {
        let lines: [BankLine] = ["2026-10-30", "2026-11-02", "2026-11-03"].enumerated().map { index, date in
            BankLine(account: "conto-fineco", date: date, id: BankLineID(rawValue: "\(index)"), amount: -10,
                     text: "Luca", statementClass: .spending)
        }
        var after = PreviewLibrary.library
        after.save(lines)
        let brought = LinesBroughtIn(lines, before: PreviewLibrary.library, after: after)
        #expect(words.sort(brought) == "Sort November’s 2")
        var moved = lines[0]
        moved.otherAccount = "conto-deposito"
        #expect(words.detail(.moved, [.init(line: moved, kind: .moved)]) == "Conto deposito, not spent")
    }

    @Test func names() {
        #expect(FilesWords.names([]) == nil && FilesWords.names(["", ""]) == nil)
        #expect(FilesWords.names(["Luca", "LUCA", "Emil"]) == "Luca and Emil")
        #expect(FilesWords.names(["A", "B", "C", "D", "E"]) == "A, B, C and 2 more")
        #expect(FilesWords.column(.field(.debit)) == "Money Out" && FilesWords.column(.ignore) == "Skip")
        #expect(FilesWords.remembered(bank: "Stadtbank") == "The app reads every Stadtbank file this way.")
    }
}
