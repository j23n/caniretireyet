import Model
import Testing
import Tracker

@Suite struct FileLanesTests {
    @Test func sixMonthsUpToToday() {
        let lanes = FileLanes([.init(id: "a", covers: ["2026-08-01"..."2026-12-02"])], today: "2027-01-14")
        #expect(lanes.days == "2026-08-01"..."2027-01-14")
        #expect(lanes.months.map(\.month) == ["2026-08", "2026-09", "2026-10", "2026-11", "2026-12", "2027-01"])
        #expect(lanes.months.allSatisfy { $0.isNamed })
        #expect(lanes.months.first?.at == 0)
        let parts = lanes.lanes[0].parts
        #expect(parts.count == 1)
        #expect(parts[0].from == 0)
        #expect(abs(parts[0].to - 124.0 / 167) < 1e-9)
    }

    @Test func filesFromFurtherBackShowUpToAYear() {
        let lanes = FileLanes([.init(id: "a", added: ["2026-06-10"..."2027-01-10"])], today: "2027-01-14")
        #expect(lanes.months.count == 8)
        #expect(lanes.months.filter(\.isNamed).count == 4)
        let old = FileLanes([.init(id: "a", added: ["2019-06-10"..."2027-01-10"])], today: "2027-01-14")
        #expect(old.months.count == 12)
        #expect(old.lanes[0].parts == [.init(kind: .added, from: 0, to: old.lanes[0].parts[0].to)])
    }

    @Test func whatsMissingGoesOverTheRest() {
        let lanes = FileLanes([.init(id: "a", covers: ["2026-08-01"..."2026-12-02"], added: ["2026-12-10"..."2027-01-13"],
                                     missing: ["2026-12-03"..."2026-12-09"], typed: ["2026-09-30", "2020-01-01"])],
                              today: "2027-01-14")
        #expect(lanes.lanes[0].parts.map(\.kind) == [.covered, .added, .missing])
        #expect(lanes.lanes[0].parts[0].to == lanes.lanes[0].parts[2].from)
        #expect(lanes.lanes[0].parts[2].to == lanes.lanes[0].parts[1].from)
        #expect(lanes.lanes[0].dots.count == 1)
    }

    @Test func rangesJoinAndSubtract() {
        #expect(FileLanes.joined(["2026-02-01"..."2026-02-10", "2026-01-01"..."2026-01-31", "2026-03-01"..."2026-03-02"])
            == ["2026-01-01"..."2026-02-10", "2026-03-01"..."2026-03-02"])
        #expect(FileLanes.subtracting(["2026-01-10"..."2026-01-20"], from: ["2026-01-01"..."2026-01-31"])
            == ["2026-01-01"..."2026-01-09", "2026-01-21"..."2026-01-31"])
        #expect(FileLanes.subtracting(["2026-01-01"..."2026-02-20"], from: ["2026-01-01"..."2026-01-31"]).isEmpty)
    }

    @Test func nothingIsStillAnAxis() {
        let lanes = FileLanes([], today: "2027-01-31")
        #expect(lanes.months.count == 6)
        #expect(lanes.lanes.isEmpty)
    }
}
