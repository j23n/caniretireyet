import Foundation

/// What stays the same in the names a bank gives its files.
enum FileName {
    /// Words that any bank's files have, which say nothing of the account.
    private static let usual: Set<String> = [
        "activity", "all", "csv", "data", "download", "downloads", "export", "exported", "file", "history", "list",
        "report", "statement", "statements", "table", "transaction", "transactions", "movimenti", "estratto", "lista",
        "elenco", "umsatze", "umsatz", "kontoauszug", "copy", "copia", "kopie", "tsv", "txt", "new", "my", "the",
        "jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec",
    ]

    /// The words of a file's name without its dates, its counter and its
    /// extension: `ExampleBank5521_Activity_20261115_20261220 (2).csv` is
    /// `examplebank5521 activity`. A number of four digits stays when it
    /// isn't a year: it's most often the end of an account's number.
    static func signature(_ name: String) -> [String] {
        var base = (name as NSString).deletingPathExtension
        while let counter = base.range(of: #"\s*\(\d+\)\s*$"#, options: .regularExpression) {
            base.removeSubrange(counter)
        }
        return TextTools.words(base).filter { word in
            guard word.allSatisfy(\.isNumber) else { return true }
            guard word.count == 4, let number = Int(word) else { return false }
            return !(1990...2099).contains(number)
        }
    }

    /// Whether a signature says more than that it's a bank's file.
    static func isTelling(_ signature: [String]) -> Bool {
        signature.contains { !usual.contains($0) && $0.count > 1 }
    }
}
