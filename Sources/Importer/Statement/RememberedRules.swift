import Model

/// What the library remembers about the next statements' lines: every line
/// with ``phrase`` in its text is the same thing (docs/IMPORT.md, "Bank
/// statements"). The same rule of several accounts is one.
public struct RememberedRule: Hashable, Sendable, Identifiable {
    /// The words, as they were remembered first.
    public var phrase: String
    public var statementClass: StatementClass
    /// The account the money moves to or from, for a transfer.
    public var account: AccountID?
    /// What the spending is sorted into.
    public var category: CategoryID?
    /// The profiles that hold it, by ID.
    public var profiles: [ImportProfileID]

    /// The words, what they are and the profiles, which stay the same when
    /// it's sorted into another category. Sorted as a rule with the same
    /// words in other profiles is, it becomes one with that, under a new ID.
    public var id: [String] {
        TextTools.words(phrase) + [statementClass.rawValue, account?.rawValue ?? ""] + profiles.map(\.rawValue)
    }

    init(_ rule: StatementRule, in profiles: [ImportProfileID]) {
        phrase = rule.match
        statementClass = rule.statementClass
        account = rule.account
        category = rule.category
        self.profiles = profiles
    }
}

extension Library {
    /// The rules of every statement profile, by their words.
    public var rememberedRules: [RememberedRule] {
        struct Key: Hashable {
            var words: [String]
            var statementClass: StatementClass
            var account: AccountID?
            var category: CategoryID?
        }
        var found: [Key: RememberedRule] = [:]
        for profile in importProfiles.values.sorted(by: { $0.id < $1.id }) {
            for rule in profile.rules {
                let words = TextTools.words(rule.match)
                guard !words.isEmpty else { continue }
                let key = Key(words: words, statementClass: rule.statementClass, account: rule.account,
                              category: rule.category)
                if found[key] == nil {
                    found[key] = RememberedRule(rule, in: [profile.id])
                } else if found[key]?.profiles.contains(profile.id) == false {
                    found[key]?.profiles.append(profile.id)
                }
            }
        }
        // The words first; what else tells two apart keeps their order the same.
        return found.sorted { a, b in
            (a.key.words.joined(separator: " "), a.key.statementClass.rawValue, a.key.account?.rawValue ?? "",
             a.key.category?.rawValue ?? "")
                < (b.key.words.joined(separator: " "), b.key.statementClass.rawValue, b.key.account?.rawValue ?? "",
                   b.key.category?.rawValue ?? "")
        }.map(\.value)
    }

    /// Sorts the next lines with `rule`'s words into `category`, in every
    /// profile that holds it. The lines that are there keep theirs.
    public mutating func sort(_ rule: RememberedRule, into category: CategoryID) {
        for id in rule.profiles {
            importProfiles[id]?.setStatementRule(
                StatementRule(match: rule.phrase, statementClass: .spending, category: category), for: rule.phrase)
        }
    }

    /// Forgets `rule` in every profile that holds it. The lines it sorted
    /// keep what they are.
    public mutating func forget(_ rule: RememberedRule) {
        for id in rule.profiles { importProfiles[id]?.setStatementRule(nil, for: rule.phrase) }
    }
}
