/// Works back from a conjugated form to the verbs it could come from: 고마워 to 고맙다, 몰라 to 모르다.
/// Used only to suggest words, so a wrong guess is harmless: guesses that aren't dictionary words are ignored.
enum Conjugation {
    static let da = Hangul.keys("다")

    /// How an ending may start. 게 and 기 are left out, so 찌게 still counts as a typo for 찌개.
    private static let endings = [
        "아", "어", "았", "었", "으", "은", "을", "습니", "ㅂ니", "는", "네", "니", "고", "지", "ㅆ", "면", "자", "세", "시", "셔", "셨", "요",
    ].map(Hangul.keys)
    /// 간, 갈: only as the very end
    private static let lastKeys = ["ㄴ", "ㄹ"].map(Hangul.keys)

    /// What the end of a stem turns into when 아 or 어 follows, and what it was.
    private static let changes: [(now: [UInt8], was: [UInt8])] = [
        ("ㅎㅐ", "ㅎㅏ"), ("ㅇㅝ", "ㅂ"), ("ㅇㅘ", "ㅂ"), ("ㅇㅜ", "ㅂ"), ("ㄹㄹㅏ", "ㄹㅡ"), ("ㄹㄹㅓ", "ㄹㅡ"),
        ("ㅘ", "ㅗ"), ("ㅝ", "ㅜ"), ("ㅕ", "ㅣ"), ("ㅙ", "ㅚ"), ("ㅏ", "ㅡ"), ("ㅓ", "ㅡ"), ("ㅏ", "ㅏ"), ("ㅓ", "ㅓ"), ("ㅐ", "ㅐ"),
    ].map { (Hangul.keys($0.0), Hangul.keys($0.1)) }

    /// Possible stems, longest match first.
    static func stems(of typed: [UInt8]) -> [[UInt8]] {
        guard typed.count > 2 else { return [] }
        var out: [[UInt8]] = []
        func add(_ stem: [UInt8]) { if stem.count > 1, !out.contains(stem) { out.append(stem) } }
        let d = Hangul.keys("ㄷ")[0], l = Hangul.keys("ㄹ")[0], silent = Hangul.keys("ㅇ")[0]
        for cut in stride(from: typed.count, through: 2, by: -1) {
            let head = Array(typed[..<cut]), rest = typed[cut...]
            // 고마워, 했어요: the vowel ending has merged with the stem, and only past tense or 요 can follow
            if rest.isEmpty || rest.starts(with: Hangul.keys("ㅆ")) || rest.elementsEqual(Hangul.keys("요")) || rest.starts(with: Hangul.keys("서")) {
                for change in changes where head.count > change.now.count && head.suffix(change.now.count) == change.now[...] {
                    if change.now == change.was, rest.isEmpty { continue }
                    add(head.dropLast(change.now.count) + change.was)
                }
            }
            guard !rest.isEmpty, endings.contains(where: { rest.starts(with: $0) }) || lastKeys.contains(Array(rest)) else { continue }
            add(head)
            if head.last == l, rest.first == silent { add(head.dropLast() + [d]) } // 들어 from 듣다
        }
        return out
    }
}
