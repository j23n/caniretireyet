import Foundation
import Glance
import Model
import Testing

private let english = Locale(identifier: "en_US")

/// A snapshot after check-ins at the given month ends, with their answers.
private func snapshot(checkIns: [JourneyPoint], answer: RetirementAnswer?, milestone: MilestoneGlance? = nil,
                      journey: (inout JourneyGlance) -> Void = { _ in }) -> GlanceSnapshot {
    var trip = JourneyGlance(birthDate: "1987-10-20", firstRecord: checkIns.first?.date, checkIns: checkIns,
                             planName: "Base case", planChanged: checkIns.first?.date, yearlySpending: 36525)
    journey(&trip)
    return GlanceSnapshot(currency: .eur, netWorth: nil, allocation: [],
                          retirement: answer.map { RetirementGlance(answer: $0, history: []) }, milestone: milestone,
                          journey: trip)
}

private func answer(age: Int?, readiness: Double?, date: CalendarDate? = "2042-03-12") -> RetirementAnswer {
    RetirementAnswer(confidence: 0.9, earliestAge: age, earliestDate: date, readiness: readiness)
}

private let year: [JourneyPoint] = [
    JourneyPoint(date: "2025-12-31", earliestAge: 56, readiness: 0.46),
    JourneyPoint(date: "2026-01-31", earliestAge: 56, readiness: 0.47),
    JourneyPoint(date: "2026-04-30", earliestAge: 55, readiness: 0.51),
    JourneyPoint(date: "2026-08-31", earliestAge: 54, readiness: 0.56),
    JourneyPoint(date: "2026-09-30", earliestAge: 54, readiness: 0.58),
]

private let now = NoteTime(date: "2026-10-14", hour: 9, minute: 0)

struct NotePlannerYearlyTests {
    let settings = NoteSettings(yourYear: true, birthday: true, recordsAnniversary: true, planCheckUp: true)

    func notes(_ snapshot: GlanceSnapshot, now: NoteTime = now) -> [EngagementNote.Kind: EngagementNote] {
        Dictionary(NotePlanner.notes(for: snapshot, settings: settings, now: now, locale: english)
            .map { ($0.kind, $0) }) { first, _ in first }
    }

    @Test func yourYearLooksBackOnceDecemberIsIn() throws {
        let checkIns = year + [JourneyPoint(date: "2026-12-31", earliestAge: 54, readiness: 0.6)]
        let done = snapshot(checkIns: checkIns, answer: answer(age: 54, readiness: 0.6)) {
            $0.firstRecord = "2021-10-31"
            $0.reached = ["2026-03-31", "2026-08-31", "2025-06-30"]
            $0.years = [JourneyYear(year: 2026, from: "2025-12-31", to: "2026-12-31", saved: 24350, markets: 9000)]
        }
        let note = try #require(notes(done, now: NoteTime(date: "2027-01-02", hour: 9, minute: 0))[.yourYear])
        #expect(note.time == NoteTime(date: "2027-01-03", hour: 10, minute: 0))
        #expect(note.title == "Your 2026")
        #expect(note.body == "You could retire at 54, 2 years sooner than a year ago. "
            + "You saved about 8 months of expenses and passed 2 milestones. See your year.")
        #expect(note.link == .yourYear)
    }

    @Test func yourYearHasNoNumbersUntilDecemberIsIn() throws {
        let note = try #require(notes(snapshot(checkIns: year, answer: answer(age: 54, readiness: 0.58)))[.yourYear])
        #expect(note.title == "Your 2026")
        #expect(note.body == "See how your 2026 went.")
        #expect(note.link == .yourYear)
    }

    @Test func theBirthdaySaysHowFarAwayRetiringIs() throws {
        let note = try #require(notes(snapshot(checkIns: year, answer: answer(age: 54, readiness: 0.58)))[.birthday])
        #expect(note.time == NoteTime(date: "2026-10-20", hour: 10, minute: 0))
        #expect(note.title == "39 today")
        #expect(note.body == "Your last Monday is about 15 years away: you could retire at 54, in March 2042, "
            + "in 9 of 10 futures.")
    }

    @Test func theBirthdaySaysTheDate() throws {
        var answer = answer(age: 54, readiness: 0.58)
        answer.earliestMonday = "2042-03-10"
        let snapshot = snapshot(checkIns: year, answer: answer)
        let note = try #require(notes(snapshot)[.birthday])
        #expect(note.body == "Your last Monday is \(GlanceText.lastMonday("2042-03-10", locale: english)), "
            + "about 15 years away.")
    }

    @Test func theRecordsAnniversaryTellsHowFarYouCame() throws {
        let note = try #require(notes(snapshot(checkIns: year, answer: answer(age: 54, readiness: 0.58)) {
            $0.firstRecord = "2021-10-31"
        })[.recordsAnniversary])
        #expect(note.time == NoteTime(date: "2026-10-31", hour: 10, minute: 0))
        #expect(note.title == "Five years of records")
        #expect(note.body == "Since December 2025 the age you could retire at went from 56 to 54.")
    }

    @Test func thePlanCheckUpComesAYearAfterItChanged() throws {
        let note = try #require(notes(snapshot(checkIns: year, answer: answer(age: 54, readiness: 0.58)) {
            $0.planChanged = "2025-10-31"
        })[.planCheckUp])
        #expect(note.time == NoteTime(date: "2026-10-31", hour: 10, minute: 0))
        #expect(note.title == "Base case, a year on")
        #expect(note.body.hasPrefix("Your plan last changed in October 2025."))
        #expect(note.link == .plan)
    }

    @Test func atMostOneNoteADay() {
        let all = NotePlanner.notes(
            for: snapshot(checkIns: year, answer: answer(age: 54, readiness: 0.58)) {
                $0.firstRecord = "2021-10-31"
                $0.planChanged = "2025-10-31"
            },
            settings: settings, now: now, locale: english)
        #expect(Set(all.map(\.time.date)).count == all.count)
        #expect(all.map(\.time) == all.map(\.time).sorted())
    }
    @Test func offMeansNone() {
        #expect(NotePlanner.notes(for: snapshot(checkIns: year, answer: answer(age: 54, readiness: 0.58)),
                                  settings: .off, now: now).isEmpty)
    }

    @Test func onlyTurningANoteOnAsksForPermission() {
        #expect(NoteSettings.standard.turnsOnNote(from: .off))
        #expect(!NoteSettings.off.turnsOnNote(from: .standard))
        #expect(!NoteSettings.standard.turnsOnNote(from: .standard))
    }

    /// Settings an earlier version saved had a monthly note too.
    @Test func earlierSettingsRead() throws {
        let json = #"{"monthly":true,"day":0,"hour":19,"minute":0,"yourYear":false,"birthday":true,"#
            + #""recordsAnniversary":false,"planCheckUp":false}"#
        #expect(try JSONDecoder().decode(NoteSettings.self, from: Data(json.utf8))
            == NoteSettings(yourYear: false, birthday: true))
    }
}
