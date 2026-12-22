import Model

/// A three-way merge of JSON: what changed from `base` to `theirs`, applied
/// to `current`. Where both changed the same value, `theirs` counts. Lists of
/// keyed records merge record by record.
enum JSONMerge {
    static func merge(base: JSONValue?, theirs: JSONValue?, current: JSONValue?, shape: DocumentShape) -> JSONValue? {
        merge(base, theirs, current, records: shape.records)
    }

    private static func merge(_ base: JSONValue?, _ theirs: JSONValue?, _ current: JSONValue?, records: [String: RecordRule]) -> JSONValue? {
        if theirs == base { return current }
        if current == base { return theirs }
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
