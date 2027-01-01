import Foundation
import Importer
import Model

// The words a broker's files use for a transaction ("Acquisto",
// "Dividend"): the ones the app doesn't know, which the Words step asks
// about, and every word of a file, in How It's Read's More Options.

/// A word of the brokers' files that the app doesn't know, and what its
/// rows become.
struct ImportAskedWord: Identifiable, Hashable, Sendable {
    /// As the first file with it writes it.
    var word: String
    /// What its rows become; `nil` while it isn't answered.
    var type: TradeType?
    /// The files that have it.
    var files: [String]
    /// Its rows in those files.
    var rows: [ImportSession.TradeTypeRow]

    var id: String { word }

    /// "1 row in broker-history.csv, Dec 21: 2 VXUS, no money in or out."
    func detail(today: CalendarDate = .today(), locale: Locale = .current) -> AmountSentence {
        let place = files.count == 1 ? files[0] : Wording.count(files.count, "file")
        var sentence = AmountSentence("\(Wording.count(rows.count, "row")) in \(place)")
        guard let row = rows.first else { return sentence + AmountSentence(".") }
        if rows.count > 1 { sentence += AmountSentence(". The first") }
        if let date = row.date {
            sentence += AmountSentence(", " + AmountFormat.shortDate(date, relativeTo: today, locale: locale))
        }
        var what: [AmountSentence] = []
        switch (row.quantity, row.instrument) {
        case (let quantity?, let instrument?):
            what.append(.amount(QuantityFormat.quantity(quantity, locale: locale)) + AmountSentence(" " + instrument))
        case (let quantity?, nil): what.append(.amount(QuantityFormat.quantity(quantity, locale: locale)))
        case (nil, let instrument?): what.append(AmountSentence(instrument))
        default: break
        }
        if let amount = row.amount, amount != 0 {
            what.append(.amount(AmountFormat.number(amount, maxDigits: 2, locale: locale)))
        } else {
            what.append(AmountSentence("no money in or out"))
        }
        return sentence + AmountSentence(": ") + what.joined(separator: ", ") + AmountSentence(".")
    }
}

/// A value of the file's type column, e.g. "Acquisto", as More Options
/// shows it.
extension TradeTypeValue {
    /// "Usual word", "Set by you", "Not mapped".
    var sourceTitle: String {
        switch source {
        case .profile: "Set by you or the profile"
        case .suggested: "The usual word"
        case .unmapped: "Not known: its rows are left out"
        }
    }

    /// Whether choosing again can go back to the suggestion.
    var canReset: Bool { source == .profile && suggestion != nil }
}

extension ImportFlow {
    // MARK: The Words step

    /// The words of the brokers' files that the app doesn't know, each
    /// once, in the files' order. A word answered stays, to change it; one a
    /// saved profile answers isn't asked again.
    var askedWords: [ImportAskedWord] {
        guard let batch else { return [] }
        var words: [ImportAskedWord] = []
        for file in batch.files where file.hasTrades && file.account != nil {
            let known = Set((library.importProfiles[file.session.profile.id]?.tradeTypes ?? [:]).keys.map(Self.folded))
            for value in file.session.tradeTypeValues
            where value.suggestion == nil && !known.contains(Self.folded(value.value)) {
                let rows = file.session.rows(ofTradeType: value.value)
                if let index = words.firstIndex(where: { Self.folded($0.word) == Self.folded(value.value) }) {
                    words[index].files.append(file.name)
                    words[index].rows += rows
                    if value.type == nil { words[index].type = nil }
                } else {
                    words.append(ImportAskedWord(word: value.value, type: value.type, files: [file.name], rows: rows))
                }
            }
        }
        return words
    }

    /// Spellings that differ only in case and accents are one word, as in
    /// the importer.
    private static func folded(_ word: String) -> String {
        word.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Says what a word's rows are, in every file that has it;
    /// ``TradeTypeWords/ignore`` leaves them out. Remembered with the
    /// broker, like the rest of how its file is read.
    mutating func answer(word: String, with type: TradeType) {
        let files = Set((batch?.files ?? []).filter { file in
            file.hasTrades && file.session.tradeTypeValues.contains { Self.folded($0.value) == Self.folded(word) }
        }.map(\.id))
        editBatchSessions { id, session in
            if files.contains(id) { session.setTradeType(type, for: word) }
        }
    }

    /// "What is “Journaled shares”?", or "What are these?" for several words.
    var wordsTitle: String {
        let words = askedWords
        guard words.count == 1, let word = words.first else { return "What are these?" }
        return "What is “\(word.word)”?"
    }

    /// What the answers are for: "Remembered for this broker's next file.
    /// Every other word in it is one the app knows."
    var wordsNote: String {
        let files = Set(askedWords.flatMap(\.files)).count
        return files > 1 ? "Remembered for these brokers' next files. Every other word in them is one the app knows."
            : "Remembered for this broker's next file. Every other word in it is one the app knows."
    }

    /// "Moved in", "Leave It Out": a choice for a word.
    static func wordChoiceName(_ type: TradeType) -> String {
        switch type {
        case TradeTypeWords.ignore: "Leave It Out"
        case .transferIn: "Moved in"
        case .transferOut: "Moved out"
        case .deposit: "Paid in"
        case .withdrawal: "Taken out"
        default: TradeTypeDisplay.name(type)
        }
    }

    // MARK: More Options

    /// Every value of the type column, in the order the file has them, with
    /// the trade type its rows become.
    var typeRows: [TradeTypeValue] { session?.tradeTypeValues ?? [] }

    /// Whether the file has a type column; without one, a negative quantity is a sell.
    var hasTypeColumn: Bool { session?.tradeTypeColumn != nil }

    /// The choices for a word, in menu order: the trade types, then leaving
    /// the rows out (``TradeTypeWords/ignore``).
    static let typeChoices: [TradeType] = TradeTypeWords.choices + [TradeTypeWords.ignore]

    /// Maps a type value; its rows follow. Remembered in the profile, if
    /// saved. ``TradeTypeWords/ignore`` leaves its rows out; `nil` goes back
    /// to what the usual words suggest.
    mutating func setTradeType(_ type: TradeType?, for value: String) {
        editSession { $0.setTradeType(type, for: value) }
    }

    /// How the file's amounts are signed: the profile's setting (default: auto).
    var amountSign: TradeAmountSign {
        session?.profile.defaults.amountSign ?? .auto
    }

    mutating func setAmountSign(_ sign: TradeAmountSign) {
        editSession { $0.profile.defaults.amountSign = sign == .auto ? nil : sign }
    }

    /// How signs and quantities were read, e.g. "“Importo”: amounts are
    /// signed, so their signs were kept…".
    var tradeSignNotes: [String] {
        (preview?.issues ?? []).filter { issue in
            switch issue.kind {
            case .tradeAmountSigns, .negativeQuantities, .cashDirectionBySign, .ignoredTradeRows: true
            default: false
            }
        }.map(\.description)
    }

    /// "Buy", "Leave It Out", "Choose…" while not mapped.
    static func typeChoiceName(_ type: TradeType?) -> String {
        type.map(wordChoiceName) ?? "Choose…"
    }

    static func amountSignName(_ sign: TradeAmountSign) -> String {
        switch sign {
        case .fromType: "Without signs: from the type"
        case .asWritten: "Signed: as written"
        default: "Automatic"
        }
    }
}
