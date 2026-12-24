import Foundation
import Model

/// How the lines you checked are sorted, to suggest a category for one that
/// isn't (docs/IMPORT.md, "Categories"). The import suggests by its rules
/// and by the usual names; this knows what you did with the same shop
/// before.
public struct CategoryHistory: Sendable {
    /// A suggestion, and what it goes by.
    public struct Suggestion: Hashable, Sendable {
        public var category: CategoryID
        /// Whose lines were sorted like this: a shop, or the word several
        /// shops start with. `nil` for a usual name (``CategoryWords``).
        public var name: String?
        /// How many of its lines are in the category, and how many it has.
        public var sorted: Int
        public var lines: Int

        public init(category: CategoryID, name: String? = nil, sorted: Int = 0, lines: Int = 0) {
            self.category = category
            self.name = name
            self.sorted = sorted
            self.lines = lines
        }
    }

    private typealias Counts = [CategoryID: Int]

    private let settings: LibrarySettings
    /// By a line's words that name who it's from or to.
    private var shops: [String: Counts] = [:]
    /// By the first of them, such as a card reader's brand.
    private var firstWords: [String: Counts] = [:]

    /// How many lines a first word needs before it says anything.
    private static let fewest = 3
    /// The shortest first word that says anything.
    private static let shortest = 4

    /// From the spending in `library` that you confirmed. A split line says
    /// nothing about the next one.
    public init(_ library: Library) {
        settings = library.settings
        let visible = Set(settings.visibleCategories.map(\.id))
        for line in library.months.values.lazy.flatMap(\.lines) where line.isConfirmed && line.countedParts.isEmpty {
            guard let category = line.spendingCategory, visible.contains(category) else { continue }
            let words = TextTools.words(line.suggestedPhrase)
            guard let first = words.first else { continue }
            shops[words.joined(separator: " "), default: [:]][category, default: 0] += 1
            if first.count >= Self.shortest { firstWords[first, default: [:]][category, default: 0] += 1 }
        }
    }

    /// The category to suggest for `line`: the one most of the same shop's
    /// lines are in, else of most lines with the same first word, else of
    /// the usual names. `nil` when none says anything.
    public func suggestion(for line: BankLine) -> Suggestion? {
        let words = TextTools.words(line.suggestedPhrase)
        if let counts = shops[words.joined(separator: " ")], let found = most(counts, name: line.suggestedPhrase) {
            return found
        }
        if let first = words.first, let counts = firstWords[first], counts.values.reduce(0, +) >= Self.fewest,
           let found = most(counts, name: Self.firstWord(of: line.suggestedPhrase)),
           found.sorted * 3 >= found.lines * 2 {
            return found
        }
        return CategoryWords.suggestion(for: line.text, settings: settings)
            .map { Suggestion(category: $0) }
    }

    /// The word that ``firstWords`` knows, as the bank writes it: "SUMUP"
    /// of "SUMUP*Luca".
    private static func firstWord(of phrase: String) -> String? {
        phrase.split { !($0.isLetter || $0.isNumber) }.first.map(String.init)
    }

    private func most(_ counts: Counts, name: String?) -> Suggestion? {
        counts.max { ($0.value, $1.key) < ($1.value, $0.key) }.map {
            Suggestion(category: $0.key, name: name, sorted: $0.value, lines: counts.values.reduce(0, +))
        }
    }
}
