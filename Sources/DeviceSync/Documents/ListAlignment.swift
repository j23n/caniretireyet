import Model

/// Which elements of two versions of a list are the same one
/// (docs/SYNC.md, "What syncs"), so that a changed element is changed in
/// place instead of being replaced.
enum ListAlignment {
    /// The pairs of indexes of the elements that stay, in order. Equal ones
    /// and objects with the same `id` come first; then objects without an `id`
    /// that still look like the same one (``resemblance(_:_:)``).
    static func pairs(_ old: [JSONValue], _ new: [JSONValue]) -> [(old: Int, new: Int)] {
        // Most edits leave both ends as they are.
        var start = 0, end = 0
        while start < min(old.count, new.count), old[start] == new[start] { start += 1 }
        while end < min(old.count, new.count) - start, old[old.count - 1 - end] == new[new.count - 1 - end] { end += 1 }
        let n = old.count - start - end, m = new.count - start - end

        var weights = Array(repeating: Array(repeating: 0, count: m), count: n)
        var best = Array(repeating: Array(repeating: 0, count: m + 1), count: n + 1)
        for i in (0..<n).reversed() {
            for j in (0..<m).reversed() {
                weights[i][j] = resemblance(old[start + i], new[start + j])
                let paired = weights[i][j] > 0 ? best[i + 1][j + 1] + weights[i][j] : 0
                best[i][j] = max(paired, best[i + 1][j], best[i][j + 1])
            }
        }
        var middle: [(old: Int, new: Int)] = []
        var i = 0, j = 0
        while i < n, j < m {
            if weights[i][j] > 0, best[i][j] == best[i + 1][j + 1] + weights[i][j] {
                middle.append((start + i, start + j))
                i += 1
                j += 1
            } else if best[i][j] == best[i + 1][j] {
                i += 1
            } else {
                j += 1
            }
        }
        return (0..<start).map { ($0, $0) } + middle + (0..<end).reversed().map { (old.count - 1 - $0, new.count - 1 - $0) }
    }

    /// How much two elements look like the same one; 0 for different ones.
    /// Objects with an `id` go by that alone. Others are the same with the same
    /// `name`, or when at least half of their fields are equal, such as a job
    /// in a plan whose pay changed.
    private static func resemblance(_ old: JSONValue, _ new: JSONValue) -> Int {
        let same = 1000
        if old == new { return same }
        guard case .object(let a) = old, case .object(let b) = new else { return 0 }
        if case .string(let id)? = a["id"] { return b["id"] == .string(id) ? same : 0 }
        if case .string? = b["id"] { return 0 }
        let equal = a.count { b[$0.key] == $0.value }
        let fields = Set(a.keys).union(b.keys).count
        var isNamed = false
        if case .string(let name)? = a["name"], !name.isEmpty { isNamed = b["name"] == .string(name) }
        return isNamed || equal * 2 >= fields && equal > 0 ? 1 + equal : 0
    }
}
