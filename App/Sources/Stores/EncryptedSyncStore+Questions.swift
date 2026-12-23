import DeviceSync
import Foundation
import Model
import Tracker

/// A question the person just answered, which they can undo.
struct SyncChoice: Equatable, Sendable {
    var question: SyncQuestion
    /// The account's value as it was, for a payment that now counts once.
    var value: Valuation?
    /// Whether the two lines are two payments, which both count.
    var countsBoth = false
}

/// What two devices changed at once (docs/SYNC.md, "What the app asks").
extension EncryptedSyncStore {
    /// The questions for the person, and what's settled already. Asked again
    /// for the same library and conflicts, it isn't worked out again.
    var review: SyncReview {
        let conflicts = conflicts + reopened
        return reviews.value(for: ReviewKey(revision: library.revision, conflicts: conflicts)) {
            library.phase == .ready ? SyncReview(conflicts: conflicts, library: library.library) : SyncReview()
        }
    }

    /// The question that a value of an account is in, and the conflict itself
    /// for the balance.
    func question(for key: ValuationKey) -> (question: SyncQuestion, value: ValueConflict)? {
        for question in review.questions {
            let values: [ValueConflict] = switch question {
            case .value(let value): [value]
            case .checkIn(let checkIn): checkIn.values
            case .payment: []
            }
            let mine = values.filter { if case .value(key, _) = $0.subject { true } else { false } }
            let balance = mine.first { if case .value(_, let field) = $0.subject { field.isBalance } else { false } }
            if let value = balance ?? mine.first { return (question, value) }
        }
        return nil
    }

    /// Answers a question about values: each conflict in it gets the value
    /// chosen, on every device.
    func choose(_ question: SyncQuestion, _ answers: [SyncAnswer]) async throws {
        try await settle(answers)
        lastChoice = SyncChoice(question: question)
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

    /// Puts what counted before back, and asks again.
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
            try await settle(values.map { SyncAnswer($0.conflict, .value($0.conflict.shown)) })
            // The other devices see it as settled. Here it's asked again.
            reopened += values.map(\.conflict)
        }
        lastChoice = nil
    }

    /// Settles conflicts on every device, and loads the files that change.
    func settle(_ answers: [SyncAnswer]) async throws {
        try await writeAnswers(answers)
        reopened.removeAll { conflict in answers.contains { $0.path == conflict.path && $0.location == conflict.location } }
    }
}

/// What ``EncryptedSyncStore/review`` is worked out from.
struct ReviewKey: Equatable {
    var revision: Int
    var conflicts: [SyncConflict]
}
