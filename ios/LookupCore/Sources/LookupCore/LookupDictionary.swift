import Foundation

/// What the result card shows.
public struct Meaning: Codable, Equatable, Sendable {
    public enum Label: String, Codable, Sendable { case slang, rare, unsure }
    public var main: String
    public var others: [String]
    public var synonyms: [String]
    public var label: Label?

    public init(main: String, others: [String] = [], synonyms: [String] = [], label: Label? = nil) {
        self.main = main
        self.others = others
        self.synonyms = synonyms
        self.label = label
    }
}

public struct Suggestion: Equatable, Sendable {
    public let word: String
    public let gloss: String
    /// Show "Did you mean this?"
    public let isCorrection: Bool
}

/// Krdict in memory: lookups and suggestions in both directions, with no network.
public struct LookupDictionary: Sendable {
    struct Entry: Sendable {
        let word: String
        let isPhrase: Bool
        let senses: String // "0eye", "2mesh; net", split when needed
        let synonyms: String
        let level: Int
        let length: Int
    }
    struct Gloss: Sendable {
        let text: String
        var words: [(entry: Int, score: Int)]
        var score: Int
    }

    let entries: [Entry]
    let glosses: [Gloss]
    let korean: KeyIndex
    let english: KeyIndex

    public static let maxSuggestions = 30
    /// Too few matches are topped up to this many with looser ones.
    static let minSuggestions = 8
    static let maxSenseLength = 38, maxOthers = 3

    public var count: Int { entries.count }

    /// Slow enough to do off the main thread, once.
    public init(contentsOf url: URL) throws {
        self.init(text: try String(contentsOf: url, encoding: .utf8))
    }

    public init(text: String) {
        var entries: [Entry] = [], items: [KeyIndex.Item] = [], glosses: [Gloss] = [], glossID: [String: Int] = [:]
        var glossItems: [KeyIndex.Item] = []

        func add(_ gloss: String, entry: Int, score: Int) {
            if let id = glossID[gloss] {
                if !glosses[id].words.contains(where: { $0.entry == entry }) { glosses[id].words.append((entry, score)) }
                glosses[id].score = min(glosses[id].score, score)
            } else {
                glossID[gloss] = glosses.count
                glossItems.append(.init(keys: Hangul.keys(gloss), id: glosses.count))
                glosses.append(Gloss(text: gloss, words: [(entry, score)], score: score))
            }
        }

        for line in text.utf8.split(separator: UInt8(ascii: "\n")) {
            let f = line.split(separator: UInt8(ascii: "\t"), omittingEmptySubsequences: false).map { String(Substring($0)) }
            guard f.count == 5 else { continue }
            let id = entries.count, isPhrase = f[2] == "p"
            let senses = f[3].split(separator: "\u{1F}")
            let level = senses.first?.first?.wholeNumberValue ?? 3
            entries.append(Entry(word: f[0], isPhrase: isPhrase, senses: f[3], synonyms: f[4], level: level, length: f[0].count))
            items.append(.init(keys: Hangul.keys(f[0]), id: id))
            for other in f[1].split(separator: "|") { items.append(.init(keys: Hangul.keys(String(other)), id: id)) }
            for (i, sense) in senses.enumerated() {
                let senseLevel = sense.first?.wholeNumberValue ?? 3
                for (j, raw) in sense.dropFirst().split(separator: ";").enumerated() {
                    let gloss = Self.englishKey(String(raw))
                    if gloss.isEmpty || Hangul.isKorean(gloss) { continue }
                    let score = senseLevel * 3 + i * 2 + j * 2 + (isPhrase ? 6 : 0)
                    add(gloss, entry: id, score: score)
                    // "be picky" is also found by "picky"
                    if gloss.hasPrefix("be ") { add(String(gloss.dropFirst(3)), entry: id, score: score + 3) }
                }
            }
        }
        for i in glosses.indices { glosses[i].words.sort { ($0.score, $0.entry) < ($1.score, $1.entry) } }
        self.entries = entries
        self.glosses = glosses
        korean = KeyIndex(items)
        english = KeyIndex(glossItems)
    }

    /// "To eat", "eat" and "eat (something)" are one entry.
    static func englishKey(_ text: String) -> String {
        var s = text.lowercased().replacingOccurrences(of: "’", with: "'")
        while let open = s.firstIndex(of: "("), let close = s[open...].firstIndex(of: ")") { s.removeSubrange(open...close) }
        s = s.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        for start in ["to ", "a ", "an ", "the "] where s.hasPrefix(start) { return String(s.dropFirst(start.count)) }
        return s
    }

    // MARK: Lookup

    /// The meaning of exactly this word, or nil if it has to be looked up online.
    public func meaning(of input: String) -> Meaning? {
        if Hangul.isKorean(input) {
            guard let entry = koreanMatch(input) else { return nil }
            return meaning(of: entry)
        }
        guard let gloss = englishMatch(input) else { return nil }
        let words = glosses[gloss].words.prefix(1 + Self.maxOthers).map { entries[$0.entry].word }
        return Meaning(main: words[0], others: Array(words.dropFirst()))
    }

    private func meaning(of entry: Entry) -> Meaning? {
        let senses = shortSenses(entry)
        guard let main = senses.first else { return nil }
        return Meaning(main: main, others: Array(senses.dropFirst()), synonyms: entry.synonyms.split(separator: "|").prefix(3).map(String.init))
    }

    private func koreanMatch(_ input: String) -> Entry? {
        let word = input.precomposedStringWithCanonicalMapping.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let found = korean.matching(Hangul.keys(word)).map { entries[$0.id] }
        return found.first { $0.word == word } ?? found.min { $0.level < $1.level }
    }

    private func englishMatch(_ input: String) -> Int? {
        let key = Self.englishKey(input)
        let found = english.matching(Hangul.keys(key)).map(\.id)
        return found.first { glosses[$0].text == key } ?? found.min { glosses[$0].score < glosses[$1].score }
    }

    /// Up to four senses, each cut to the glosses that fit on a line.
    private func shortSenses(_ entry: Entry) -> [String] {
        entry.senses.split(separator: "\u{1F}").prefix(1 + Self.maxOthers).map { sense in
            var out = ""
            for gloss in sense.dropFirst().split(separator: ";") {
                let g = gloss.trimmingCharacters(in: .whitespaces)
                if out.isEmpty { out = g } else if out.count + 2 + g.count <= Self.maxSenseLength { out += ", " + g } else { break }
            }
            return out
        }
    }

    // MARK: Suggestions

    public func suggestions(for input: String) -> [Suggestion] {
        let keys = Hangul.keys(input)
        guard !keys.isEmpty else { return [] }
        return Hangul.isKorean(input) ? koreanSuggestions(input, keys) : englishSuggestions(input)
    }

    private func koreanSuggestions(_ input: String, _ keys: [UInt8]) -> [Suggestion] {
        let typed = input.precomposedStringWithCanonicalMapping.filter { !$0.isWhitespace }
        var picked: [Int] = [], corrections: Set<Int> = []
        func add(_ ids: [Int], upTo limit: Int = Self.maxSuggestions) {
            for id in ids where picked.count < limit && !picked.contains(id) { picked.append(id) }
        }
        func ranked(_ start: String, _ startKeys: [UInt8]) -> [Int] {
            best(korean.starting(with: startKeys).map(\.id)) { id in
                let e = entries[id]
                // 배 should offer 배고프다 before 백
                let sameSyllables = e.word.filter { $0 != " " }.hasPrefix(start)
                return (sameSyllables ? 0 : 40) + e.level * 6 + e.length * 2 + (e.isPhrase ? -4 : 0) + (e.senses.isEmpty ? 20 : 0)
            }
        }

        if let exact = koreanMatch(input), let id = korean.matching(keys).first(where: { entries[$0.id].word == exact.word })?.id {
            add([id])
        }
        let completions = ranked(typed, keys)
        let isWord = !picked.isEmpty, known = isWord || !completions.isEmpty
        if isWord { add(completions) }

        // A conjugated form is not a typo: 들었어 offers 들다 and 듣다 with no "Did you mean this?"
        let verbs = verbs(behind: keys)
        // 고마워 is 고맙다 before it is the start of 고마워하다
        add(isWord ? verbs : Array(verbs.prefix(3)))
        add(completions)
        if !known, verbs.isEmpty, keys.count > 3 {
            let close = korean.near(keys, limit: keys.count > 6 ? 4 : 2, partial: keys.count > 4)
                .sorted { nearScore($0, keys) < nearScore($1, keys) }
            for near in close where picked.count < 2 && !picked.contains(near.item.id) {
                corrections.insert(near.item.id)
                picked.append(near.item.id)
            }
        }
        var start = typed
        while picked.count < Self.minSuggestions, start.count > 1 {
            start.removeLast()
            add(ranked(start, Hangul.keys(start)), upTo: Self.minSuggestions)
        }
        return picked.map { id in
            Suggestion(word: entries[id].word, gloss: shortSenses(entries[id]).joined(separator: "; "), isCorrection: corrections.contains(id))
        }
    }

    private func verbs(behind keys: [UInt8]) -> [Int] {
        Conjugation.stems(of: keys).flatMap { stem in
            korean.matching(stem + Conjugation.da).map(\.id).filter { !entries[$0].isPhrase && !entries[$0].senses.isEmpty }
        }
    }

    /// For a word with no match: what it was probably meant to be, or the verb it comes from.
    public func alternatives(to input: String) -> [String] {
        let typos = suggestions(for: input).filter(\.isCorrection).map(\.word)
        guard typos.isEmpty, Hangul.isKorean(input) else { return typos }
        return verbs(behind: Hangul.keys(input)).prefix(2).map { entries[$0].word }.filter { $0 != input }
    }

    private func nearScore(_ n: KeyIndex.Near, _ typed: [UInt8]) -> Int {
        let e = entries[n.item.id]
        return n.cost * 20 + e.level * 6 + abs(n.item.keys.count - typed.count) * 2 + (e.isPhrase ? 6 : 0)
    }

    private func englishSuggestions(_ input: String) -> [Suggestion] {
        let typed = Hangul.keys(Self.englishKey(input))
        guard !typed.isEmpty else { return [] }
        var picked: [Int] = [], corrections: Set<Int> = []
        func add(_ ids: [Int], upTo limit: Int = Self.maxSuggestions) {
            for id in ids where picked.count < limit && !picked.contains(id) { picked.append(id) }
        }
        func ranked(_ keys: [UInt8]) -> [Int] {
            best(english.starting(with: keys).map(\.id)) { glosses[$0].score * 2 + glosses[$0].text.count }
        }
        if let exact = englishMatch(input) { add([exact]) }
        add(ranked(typed))
        if picked.isEmpty, typed.count > 3 {
            let close = english.near(typed, limit: typed.count > 6 ? 4 : 2, partial: typed.count > 4)
                .sorted { score($0, typed) < score($1, typed) }
            for near in close.prefix(2) { corrections.insert(near.item.id); picked.append(near.item.id) }
        }
        var start = typed
        while picked.count < Self.minSuggestions, start.count > 2 {
            start.removeLast()
            add(ranked(start), upTo: Self.minSuggestions)
        }
        return picked.map { id in
            let words = glosses[id].words.prefix(3).map { entries[$0.entry].word }
            return Suggestion(word: glosses[id].text, gloss: words.joined(separator: "; "), isCorrection: corrections.contains(id))
        }
    }

    private func score(_ n: KeyIndex.Near, _ typed: [UInt8]) -> Int {
        n.cost * 20 + glosses[n.item.id].score + abs(n.item.keys.count - typed.count) * 2
    }

    /// The lowest-scoring few, without sorting thousands of matches for a one-key search.
    private func best(_ ids: [Int], by score: (Int) -> Int) -> [Int] {
        var top: [(score: Int, id: Int)] = []
        for id in ids {
            let s = score(id)
            if top.count == Self.maxSuggestions * 2, let last = top.last, (s, id) >= (last.score, last.id) { continue }
            if top.contains(where: { $0.id == id }) { continue }
            let at = top.firstIndex { (s, id) < ($0.score, $0.id) } ?? top.count
            top.insert((s, id), at: at)
            if top.count > Self.maxSuggestions * 2 { top.removeLast() }
        }
        return top.map(\.id)
    }
}
