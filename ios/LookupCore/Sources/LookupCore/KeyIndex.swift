/// Sorted keys that answer "what starts with this?" and "what is spelled almost like this?"
struct KeyIndex: Sendable {
    struct Item: Sendable {
        let keys: [UInt8]
        let id: Int
    }
    let items: [Item]

    init(_ items: [Item]) {
        self.items = items.sorted { $0.keys == $1.keys ? $0.id < $1.id : $0.keys.lexicographicallyPrecedes($1.keys) }
    }

    private func firstIndex(notBefore keys: [UInt8]) -> Int {
        var lo = 0, hi = items.count
        while lo < hi {
            let mid = (lo + hi) / 2
            if items[mid].keys.lexicographicallyPrecedes(keys) { lo = mid + 1 } else { hi = mid }
        }
        return lo
    }

    func starting(with prefix: [UInt8]) -> ArraySlice<Item> {
        guard !prefix.isEmpty, let last = prefix.last else { return [] }
        let end = firstIndex(notBefore: prefix.dropLast() + [last + 1]) // key values stay well under 255
        return items[firstIndex(notBefore: prefix)..<end]
    }

    func matching(_ keys: [UInt8]) -> ArraySlice<Item> { starting(with: keys).prefix { $0.keys == keys } }

    struct Near { let item: Item; let cost: Int; let length: Int }

    /// Items within `limit` of the typed keys, as whole words or as the start of a longer one.
    /// One wrong key costs 2, and ㅐ for ㅔ costs 1 because they sound the same.
    func near(_ typed: [UInt8], limit: Int, partial: Bool) -> [Near] {
        var out: [Near] = []
        let n = typed.count, slack = limit / 2
        var row = [Int](repeating: 0, count: n + 1)
        for item in items where item.keys.count >= n - slack {
            let keys = item.keys
            if !partial && keys.count > n + slack { continue }
            for j in 0...n { row[j] = j * 2 }
            // Best cost of the typed text against each start of this word
            var best = Int.max, length = 0
            var i = 0
            while i < min(keys.count, n + slack) {
                var diagonal = row[0], low = Int.max
                row[0] = (i + 1) * 2
                for j in 1...n {
                    let above = row[j], k = keys[i], t = typed[j - 1]
                    let swap = k == t ? 0 : (k == Hangul.ae && t == Hangul.e) || (k == Hangul.e && t == Hangul.ae) ? 1 : 2
                    row[j] = min(above + 2, row[j - 1] + 2, diagonal + swap)
                    diagonal = above
                    low = min(low, row[j])
                }
                i += 1
                if row[n] <= best, partial || i == keys.count { best = row[n]; length = i }
                if low > limit { break }
            }
            if best <= limit { out.append(Near(item: item, cost: best, length: length)) }
        }
        return out
    }
}
