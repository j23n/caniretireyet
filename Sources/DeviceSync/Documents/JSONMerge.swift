import Model

/// A three-way merge of JSON: what changed from `base` to `theirs`, applied
/// to `current`. Where both changed the same value, `theirs` counts, but a
/// deletion never takes an edit with it. Lists of keyed records merge record
/// by record, and other lists element by element (``ListAlignment``).
enum JSONMerge {
    static func merge(base: JSONValue?, theirs: JSONValue?, current: JSONValue?, shape: DocumentShape) -> JSONValue? {
        merge(base, theirs, current, records: shape.records)
    }

    private static func merge(_ base: JSONValue?, _ theirs: JSONValue?, _ current: JSONValue?, records: [String: RecordRule]) -> JSONValue? {
        if theirs == base { return current }
        if current == base { return theirs }
        if theirs == nil, case .object? = current { return current }
        if case .array(let theirItems)? = theirs, case .array(let currentItems)? = current {
            return .array(mergeLists(base?.arrayValue ?? [], theirItems, currentItems))
        }
        guard case .object(let theirMembers)? = theirs, case .object(let currentMembers)? = current else { return theirs }
        let baseMembers = base?.objectValue ?? [:]
        var result: [String: JSONValue] = [:]
        for key in Set(theirMembers.keys).union(currentMembers.keys).union(baseMembers.keys) {
            let value: JSONValue?
            if let rule = records[key] {
                value = mergeRecords(baseMembers[key], theirMembers[key], currentMembers[key], rule: rule)
            } else {
                value = merge(baseMembers[key], theirMembers[key], currentMembers[key], records: [:])
            }
            result[key] = value
        }
        return .object(result)
    }

    /// `current`, with the elements that `theirs` changed, added and deleted.
    private static func mergeLists(_ base: [JSONValue], _ theirs: [JSONValue], _ current: [JSONValue]) -> [JSONValue] {
        let theirIndex = Dictionary(uniqueKeysWithValues: ListAlignment.pairs(base, theirs).map { ($0.old, $0.new) })
        let currentIndex = Dictionary(uniqueKeysWithValues: ListAlignment.pairs(base, current).map { ($0.old, $0.new) })
        // What stands in for each element of `current`, and what goes after it
        // (-1: before all of them).
        var result = current.map(Optional.some)
        var added: [Int: [JSONValue]] = [:]
        var baseIndex: [Int: Int] = [:]
        for (old, new) in theirIndex { baseIndex[new] = old }
        for (old, item) in base.enumerated() where theirIndex[old] == nil {
            if let place = currentIndex[old] { result[place] = merge(item, nil, current[place], records: [:]) }
        }
        var place = -1
        for (index, item) in theirs.enumerated() {
            if let old = baseIndex[index] {
                if let there = currentIndex[old] {
                    result[there] = merge(base[old], item, current[there], records: [:])
                    place = there
                } else if item != base[old] {
                    // Edited here, deleted there.
                    added[place, default: []].append(item)
                }
            } else if !current.contains(item) {
                added[place, default: []].append(item)
            }
        }
        return (added[-1] ?? []) + result.enumerated().flatMap { ($0.element.map { [$0] } ?? []) + (added[$0.offset] ?? []) }
    }

    private static func mergeRecords(_ base: JSONValue?, _ theirs: JSONValue?, _ current: JSONValue?, rule: RecordRule) -> JSONValue? {
        func keyed(_ value: JSONValue?) -> [String: JSONValue] {
            var result: [String: JSONValue] = [:]
            for item in value?.arrayValue ?? [] { result[LibraryDocument.recordKey(item, rule)] = item }
            return result
        }
        let b = keyed(base), t = keyed(theirs), c = keyed(current)
        var merged: [String: JSONValue] = [:]
        for key in Set(b.keys).union(t.keys).union(c.keys) {
            merged[key] = merge(b[key], t[key], c[key], records: rule.nested)
        }
        guard !merged.isEmpty || theirs != nil || current != nil else { return nil }
        return .array(merged.keys.sorted().compactMap { merged[$0] })
    }
}
