import Foundation

/// What SRS Trainer needs to fill in a new word.
extension LookupDictionary {
    /// Up to four short meanings, the most useful first. Empty if the dictionary doesn't have the word.
    public func flashcardMeanings(of ko: String) -> [String] {
        guard Hangul.isKorean(ko), let found = meaning(of: ko) else { return [] }
        var out: [String] = []
        for text in ([found.main] + found.others).map(Self.withoutNotes) where !text.isEmpty && !out.contains(text) { out.append(text) }
        return out
    }

    /// For a form the dictionary doesn't list: the words it may come from, so 없었다 gives 없다 and 고양이가 gives 고양이.
    public func baseWords(of ko: String) -> [String] {
        let word = ko.precomposedStringWithCanonicalMapping.trimmingCharacters(in: .whitespacesAndNewlines)
        guard Hangul.isKorean(word) else { return [] }
        let nouns = Self.particles.filter { word.count > $0.count && word.hasSuffix($0) }.map { String(word.dropLast($0.count)) }
        var out: [String] = []
        // 가는 is more likely 가다 than 가, so one-syllable nouns come last
        let likely = nouns.filter { $0.count > 1 } + [word + "다"] + alternatives(to: word) + nouns.filter { $0.count == 1 }
        for base in likely where base != word && !out.contains(base) && !flashcardMeanings(of: base).isEmpty { out.append(base) }
        return Array(out.prefix(3))
    }

    /// Longest first
    private static let particles = ["에서는", "에서", "에게", "한테", "까지", "부터", "으로", "이랑", "처럼", "하고",
                                    "은", "는", "이", "가", "을", "를", "에", "도", "만", "의", "로", "와", "과", "랑"]

    /// "gross domestic product (GDP)" without the note, but "(not) at all" keeps its "not".
    public static func withoutNotes(_ text: String) -> String {
        text.replacingOccurrences(of: "(not)", with: "not")
            .replacingOccurrences(of: #"\s*\([^)]*\)?"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: " ,", with: ",")
            .trimmingCharacters(in: CharacterSet(charactersIn: " ,;."))
    }
}
