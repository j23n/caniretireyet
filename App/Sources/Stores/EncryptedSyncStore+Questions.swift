import DeviceSync
import Foundation
import Model
import Tracker

/// A question the person just answered, which they can undo.
struct SyncChoice: Equatable, Sendable {
    var question: SyncQuestion
    /// The answers it got, one for each value it asked about.
    var answers: [SyncAnswer] = []
    /// The account's value as it was, for a payment that now counts once.
    var value: Valuation?
    /// Whether the two lines are two payments, which both count.
    var countsBoth = false
    /// Whether another answer or change came first, so this one doesn't
    /// count and there's nothing to undo.
    var isOvertaken = false

    /// Whether this answer was refused, and `other` still asks about a value
    /// that it was for: a sheet that stays open says so.
    func wasRefused(for other: SyncQuestion) -> Bool {
        isOvertaken && !Set(question.values.map(\.id)).isDisjoint(with: other.values.map(\.id))
    }
}

extension SyncQuestion {
    /// The values it asks about; none for a payment.
    var values: [ValueConflict] {
        switch self {
        case .value(let value): [value]
        case .checkIn(let checkIn): checkIn.values
        case .payment: []
        }
    }
}

/// What two devices changed at once (docs/SYNC.md, "What the app asks").
extension EncryptedSyncStore {
    /// What a sheet that asks `question` says about the last answer, when that
    /// was refused.
    func refusal(for question: SyncQuestion) -> String? {
        lastChoice?.wasRefused(for: question) == true ? SyncQuestionText.answeredAlready : nil
    }

    /// The questions for the person, and what's settled already. Asked again
    /// for the same library and conflicts, it isn't worked out again.
    var review: SyncReview {
        reviews.value(for: ReviewKey(revision: library.revision, conflicts: conflicts, reopened: reopened)) {
            guard library.phase == .ready else { return SyncReview() }
            // One that was undone isn't asked any more once the value changed,
            // or once two devices changed it again.
            let again = reopened.filter { value in !conflicts.contains { $0.id == value.id } && value.counts(in: library.library) }
            return SyncReview(conflicts: conflicts + again.map(\.conflict), library: library.library)
        }
    }

    /// The question that a value of an account is in, and the conflict itself
    /// for the balance.
    func question(for key: ValuationKey) -> (question: SyncQuestion, value: ValueConflict)? {
        for question in review.questions {
            let mine = question.values.filter { if case .value(key, _) = $0.subject { true } else { false } }
            let balance = mine.first { if case .value(_, let field) = $0.subject { field.isBalance } else { false } }
            if let value = balance ?? mine.first { return (question, value) }
        }
        return nil
    }

    /// Answers a question about values: each conflict in it gets the value
    /// chosen, on every device. Throws when another answer came first; the
    /// banner says so too, because the question's sheet closes.
    func choose(_ question: SyncQuestion, _ answers: [SyncAnswer]) async throws {
        do { try await settle(answers) } catch EncryptedLibraryError.answeredAlready(let late) {
            lastChoice = SyncChoice(question: question, isOvertaken: true)
            throw EncryptedLibraryError.answeredAlready(late)
        }
        lastChoice = SyncChoice(question: question, answers: answers)
    }

    /// The two lines are one payment, so one of them stops counting.
    func countOnce(_ payment: RepeatedPayment) throws {
        let value = library.library.valuations(for: payment.account).first { $0.date == payment.stretch.through }
        try library.update { $0.countOnce(payment) }
        lastChoice = SyncChoice(question: .payment(payment), value: value)
    }

    /// They're two payments, so nobody asks again.
    func countBoth(_ payment: RepeatedPayment) throws {
        try library.update { $0.countBoth(payment) }
        lastChoice = SyncChoice(question: .payment(payment), countsBoth: true)
    }

    /// Puts what counted before back, and asks again. When the value changed
    /// since the answer, it changes nothing and the banner says so.
    func undo(_ choice: SyncChoice) async throws {
        let values: [ValueConflict]
        switch choice.question {
        case .value(let value): values = [value]
        case .checkIn(let checkIn): values = checkIn.values
        case .payment(let payment):
            try library.update { library in
                library.upsert(payment.kept)
                library.upsert(payment.repeated)
                if let value = choice.value { library.upsert(value) }
            }
            values = []
        }
        if !values.isEmpty {
            let answers: [SyncAnswer] = values.compactMap { value in
                let given = choice.answers.first { $0.path == value.conflict.path && $0.location == value.conflict.location }
                guard case .value(let current)? = given?.choice else { return nil }
                return SyncAnswer(value.conflict, .value(value.conflict.shown), replacing: current)
            }
            do { try await writeAnswers(answers) } catch EncryptedLibraryError.answeredAlready {
                lastChoice = SyncChoice(question: choice.question, isOvertaken: true)
                return
            }
            // The other devices see it as settled. Here it's asked again.
            reopened += values
        }
        lastChoice = nil
    }

    /// Settles conflicts on every device, and loads the files that change.
    /// Changes nothing and throws when one of them was settled or changed
    /// meanwhile, on this device or another.
    func settle(_ answers: [SyncAnswer]) async throws {
        func forget(_ answers: [SyncAnswer]) {
            reopened.removeAll { value in answers.contains { $0.path == value.conflict.path && $0.location == value.conflict.location } }
        }
        let asked = answers.map { answer in
            // One that was undone is settled already, with the value that counted before.
            guard let again = reopened.map(\.conflict).first(where: { $0.path == answer.path && $0.location == answer.location }),
                  !conflicts.contains(where: { $0.path == answer.path && $0.location == answer.location })
            else { return answer }
            return SyncAnswer(again, answer.choice, replacing: again.shown)
        }
        do { try await writeAnswers(asked) } catch EncryptedLibraryError.answeredAlready(let late) {
            // The others are still asked.
            forget(late)
            throw EncryptedLibraryError.answeredAlready(late)
        }
        forget(answers)
    }
}

/// What ``EncryptedSyncStore/review`` is worked out from.
struct ReviewKey: Equatable {
    var revision: Int
    var conflicts: [SyncConflict]
    var reopened: [ValueConflict]
}
