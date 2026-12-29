import Foundation

/// The Chinese characters behind Korean words, and new words to work out from them.
public struct Hanja: Sendable {
    public struct Block: Hashable, Sendable {
        /// 給
        public let character: String
        /// 급, as it sounds in this word
        public let sound: String
        /// "give". Nil for a character without an English label.
        public let meaning: String?
    }

    /// A word made only of blocks whose meanings add up.
    public struct Guess: Hashable, Sendable, Identifiable {
        public let ko: String
        public let meaning: String
        public let blocks: [Block]
        /// From the dictionary. Nil if none fits.
        public let sentence: String?
        /// The sentence in English, written for this app.
        public let translation: String?
        /// The block already met, and the learner's word it's in.
        public let known: Block
        public let source: String
        /// The only block not met yet.
        public let new: Block
        public var id: String { ko + blocks.map(\.character).joined() }
    }

    private struct Origin: Sendable { let hanja: String; let level: Int; let english: String }
    private struct Candidate: Sendable { let ko: String; let hanja: String; let meaning: String; let sentence: String; let translation: String }

    private var origins: [String: [Origin]] = [:]
    private var labels: [Character: String] = [:]
    private var candidates: [Candidate] = []

    public init(words: String, blocks: String, guesses: String) {
        for f in Self.rows(words) where f.count == 4 { origins[f[0], default: []].append(Origin(hanja: f[1], level: Int(f[2]) ?? 2, english: f[3])) }
        for f in Self.rows(blocks) where f.count == 2 { labels[Character(f[0])] = f[1] }
        candidates = Self.rows(guesses).filter { $0.count == 5 }.map { Candidate(ko: $0[0], hanja: $0[1], meaning: $0[2], sentence: $0[3], translation: $0[4]) }
    }

    private static func rows(_ text: String) -> [[String]] {
        text.utf8.split(separator: UInt8(ascii: "\n")).map { line in
            line.split(separator: UInt8(ascii: "\t"), omittingEmptySubsequences: false).map { String(Substring($0)) }
        }
    }

    // MARK: A word's blocks

    /// 급식 gives 給 give + 食 eat. Empty for a word without Hanja, or when it isn't clear which of two words is meant.
    public func blocks(of ko: String, meaning: String) -> [Block] {
        let word = ko.precomposedStringWithCanonicalMapping.trimmingCharacters(in: .whitespacesAndNewlines)
        if let found = origins[word] { return pick(found, meaning).map { split(word, $0) } ?? [] }
        // 교장 선생님 and 교장선생님 are 교장 + 선생님, neither of which the dictionary lists together
        let parts = word.split(separator: " ").map(String.init)
        if parts.count > 1 { return parts.flatMap { blocks(of: $0, meaning: meaning) } }
        for tail in ["선생님", "하다", "되다"] where word.count > tail.count + 1 && word.hasSuffix(tail) {
            let stem = String(word.dropLast(tail.count))
            guard let found = origins[stem] else { continue }
            return (pick(found, meaning).map { split(stem, $0) } ?? []) + (origins[tail]?.first.map { split(tail, $0.hanja) } ?? [])
        }
        return []
    }

    /// The word meant, by its English. If that doesn't tell, the only one a beginner would meet; else none, since a wrong
    /// character would teach a false connection.
    private func pick(_ found: [Origin], _ meaning: String) -> String? {
        if found.count == 1 { return found[0].hanja }
        let wanted = Self.stems(meaning)
        let scores = found.map { wanted.intersection(Self.stems($0.english)).count }
        let best = scores.max() ?? 0
        let fits = found.indices.filter { scores[$0] == best }
        if best > 0, fits.count == 1 { return found[fits[0]].hanja }
        let level = fits.map { found[$0].level }.min()
        let easiest = fits.filter { found[$0].level == level }
        return easiest.count == 1 ? found[easiest[0]].hanja : nil
    }

    private static func stems(_ english: String) -> Set<String> {
        Set(english.lowercased().split { !$0.isLetter }.filter { $0.count > 2 && !["the", "and", "for", "one", "someone", "something"].contains($0) }.map { String($0.prefix(5)) })
    }

    private func split(_ word: String, _ hanja: String) -> [Block] {
        zip(word, hanja).compactMap { sound, character in
            guard sound != character else { return nil }
            return Block(character: String(character), sound: String(sound), meaning: labels[character])
        }
    }

    // MARK: Guess the word

    /// New words that share a block with `words`, at most one for each, in the order given. Leaves out `known` words.
    public func guesses(from words: [(ko: String, en: String)], known: Set<String>, limit: Int,
                        shuffle: ([Guess]) -> [Guess] = { $0.shuffled() }) -> [Guess] {
        var out: [Guess] = []
        for word in words where out.count < limit {
            let mine = blocks(of: word.ko, meaning: word.en).filter { $0.meaning != nil }
            guard !mine.isEmpty else { continue }
            let fits = candidates.compactMap { c -> Guess? in
                guard !known.contains(c.ko), !out.contains(where: { $0.ko == c.ko }), !word.ko.contains(c.ko), !c.ko.contains(word.ko) else { return nil }
                let blocks = split(c.ko, c.hanja)
                // One new block at a time
                let old = blocks.filter { b in mine.contains { $0.character == b.character } }
                guard let first = old.first, blocks.count - old.count == 1, let new = blocks.first(where: { !old.contains($0) }) else { return nil }
                return Guess(ko: c.ko, meaning: c.meaning, blocks: blocks, sentence: c.sentence.isEmpty ? nil : c.sentence,
                             translation: c.translation.isEmpty ? nil : c.translation, known: first, source: word.ko, new: new)
            }
            if let one = shuffle(fits).first { out.append(one) }
        }
        return out
    }

    /// The right meaning and three wrong ones. One of those shares a block, so that one block isn't enough.
    public func choices(for guess: Guess) -> [String] {
        let characters = Set(guess.blocks.map(\.character))
        let others = candidates.filter { $0.ko != guess.ko && $0.meaning != guess.meaning && Self.stems($0.meaning).isDisjoint(with: Self.stems(guess.meaning)) }.shuffled()
        let near = others.filter { !characters.isDisjoint(with: $0.hanja.map(String.init)) }
        var out = [guess.meaning]
        for meaning in (near.prefix(1) + others.prefix(20)).map(\.meaning) where out.count < 4 && !out.contains(meaning) { out.append(meaning) }
        return out.shuffled()
    }
}

#if SWIFT_PACKAGE
extension Hanja {
    /// The files shipped inside the app.
    public static func bundled() throws -> Hanja {
        func text(_ name: String) throws -> String {
            guard let url = Bundle.module.url(forResource: name, withExtension: "tsv") else { throw CocoaError(.fileNoSuchFile) }
            return try String(contentsOf: url, encoding: .utf8)
        }
        return try Hanja(words: text("hanja"), blocks: text("blocks"), guesses: text("guesses"))
    }
}
#endif
