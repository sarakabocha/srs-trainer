import Foundation
import Testing
@testable import LookupCore

let dictionary: LookupDictionary = {
    let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../Sources/LookupCore/Resources/dictionary.tsv")
    return try! LookupDictionary(contentsOf: file.standardized)
}()

private func words(_ input: String) -> [String] { dictionary.suggestions(for: input).map(\.word) }
private func corrections(_ input: String) -> [String] { dictionary.suggestions(for: input).filter(\.isCorrection).map(\.word) }

@Suite struct HangulTests {
    @Test func splitsSyllablesIntoKeys() {
        #expect(Hangul.keys("눈치") == Hangul.keys("ㄴㅜㄴㅊㅣ"))
        #expect(Hangul.keys("값") == Hangul.keys("ㄱㅏㅂㅅ"))
        #expect(Hangul.keys("의") == Hangul.keys("ㅇㅡㅣ"))
        #expect(Hangul.keys("눈치 보다") == Hangul.keys("눈치보다"))
        #expect(Hangul.keys("OK 2") == Array("ok2".utf8))
        #expect(Hangul.keys(" .,😀").isEmpty)
    }

    @Test func acceptsKoreanSentAsSeparateJamo() { // how some apps and file names store it
        let split = "눈치".decomposedStringWithCanonicalMapping
        #expect(Hangul.keys(split) == Hangul.keys("눈치"))
        #expect(dictionary.meaning(of: split) != nil)
        #expect(words(split).first == "눈치")
    }

    @Test func tellsKoreanFromEnglish() {
        #expect(Hangul.isKorean("눈치") && Hangul.isKorean("ㄴ") && Hangul.isKorean("SNS하다"))
        #expect(!Hangul.isKorean("awkward") && !Hangul.isKorean("") && !Hangul.isKorean("学"))
    }
}

@Suite struct MeaningTests {
    @Test func findsWords() throws {
        #expect(dictionary.count > 48_000)
        #expect(try #require(dictionary.meaning(of: "눈")).main == "eye")
        #expect(try #require(dictionary.meaning(of: "배")).others.count == 3)
        #expect(dictionary.meaning(of: " 눈치 ") == dictionary.meaning(of: "눈치"))
    }

    @Test func putsEverydaySensesFirst() throws {
        #expect(try #require(dictionary.meaning(of: "정")).main == "jeong") // not "chisel"
        #expect(try #require(dictionary.meaning(of: "먹다")).main.hasPrefix("eat"))
    }

    @Test func leavesConjugatedAndUnknownWordsForOnlineLookup() {
        for word in ["먹었어요", "썸", "멘붕", "zzzz", "", "   ", "😀"] { #expect(dictionary.meaning(of: word) == nil, "\(word)") }
    }

    @Test func findsPhrasesHoweverTheyAreWritten() {
        for word in ["눈치 보다", "눈치보다", "눈치를 보다", "가늠을 보다", "가랑이가 째지다"] { #expect(dictionary.meaning(of: word) != nil, "\(word)") }
    }

    @Test func translatesEnglish() throws {
        #expect(try #require(dictionary.meaning(of: "to eat")).main == "먹다")
        #expect(dictionary.meaning(of: "Eat") == dictionary.meaning(of: "eat"))
        let awkward = try #require(dictionary.meaning(of: "awkward"))
        #expect(([awkward.main] + awkward.others).contains("어색하다"))
        #expect(dictionary.meaning(of: "stomachache")?.main == "배탈")
    }

    @Test func everyWordFindsItselfAndFitsTheCard() {
        var missing: [String] = [], long: [String] = []
        for e in dictionary.entries {
            let m = dictionary.meaning(of: e.word)
            if (m == nil) != e.senses.isEmpty { missing.append(e.word) }
            if let m, m.others.count > 3 || m.main.isEmpty || m.others.contains(m.main) { long.append(e.word) }
        }
        #expect(missing.isEmpty, "\(missing.prefix(10))")
        #expect(long.isEmpty, "\(long.prefix(10))")
    }
}

@Suite struct SuggestionTests {
    @Test func offersTheWordThenItsPhrases() {
        let list = words("눈치")
        #expect(list.first == "눈치" && list.contains("눈치 보다") && list.contains("눈치채다"))
        #expect(Set(words("배")).isSuperset(of: ["배", "배우다"]))
    }

    /// Every state the Korean keyboard passes through on the way to 눈치채다, including 눈ㅊ and 눈칯.
    @Test(arguments: ["눈ㅊ", "눈치", "눈칯", "눈치채", "눈치챋", "눈치채다"])
    func keepsUpWithHalfTypedSyllables(_ typed: String) {
        #expect(words(typed).contains("눈치채다"))
        #expect(corrections(typed).isEmpty)
    }

    @Test(arguments: [("찌게", "찌개"), ("설래", "설레다"), ("김치찌게", "김치찌개"), ("괜찬다", "괜찮다"), ("awkwrd", "awkward")])
    func correctsTypos(_ typed: String, _ meant: String) { #expect(corrections(typed).contains(meant)) }

    @Test(arguments: [
        ("먹었어요", "먹다"), ("들었어", "듣다"), ("답답해", "답답하다"), ("고마워", "고맙다"), ("몰라", "모르다"), ("예뻐요", "예쁘다"),
        ("봤어", "보다"), ("마셨어", "마시다"), ("됐어", "되다"), ("걸었어", "걷다"), ("갑니다", "가다"), ("안녕하세요", "안녕하다"),
    ])
    func offersTheVerbWithoutCallingItATypo(_ typed: String, _ verb: String) {
        #expect(words(typed).prefix(3).contains(verb))
        #expect(corrections(typed).isEmpty)
    }

    @Test func offersOnlyLikelyWordsWhenNothingMatches() {
        #expect(dictionary.alternatives(to: "먹었어요") == ["먹다"])
        #expect(Set(dictionary.alternatives(to: "들었어")) == ["들다", "듣다"])
        #expect(dictionary.alternatives(to: "찌게").first == "찌개")
        #expect(dictionary.alternatives(to: "멘붕").isEmpty)
    }

    @Test func fillsTheListAndHasNoRepeats() {
        for typed in ["배", "눈치", "먹었어", "찌게", "멘붕", "ㄱ", "awkward", "run", "st"] {
            let list = words(typed)
            #expect(list.count >= 5 && list.count <= LookupDictionary.maxSuggestions, "\(typed) \(list)")
            #expect(Set(list).count == list.count, "\(typed)")
        }
        #expect(words("").isEmpty && words("  ").isEmpty && words("😀").isEmpty)
    }

    /// One in 40 words, at every key: the word stays findable, and nothing it starts with is called a typo.
    @Test func neverCallsAHalfTypedWordATypo() {
        var wrong: [String] = []
        for e in dictionary.entries.enumerated().filter({ $0.offset % 40 == 0 }).map(\.element) {
            if words(e.word).first != e.word { wrong.append(e.word) }
            for end in 1...e.word.count where !corrections(String(e.word.prefix(end))).isEmpty { wrong.append("\(e.word) at \(end)") }
        }
        #expect(wrong.isEmpty, "\(wrong.count): \(wrong.prefix(10))")
    }

    /// The fast typo search against a plain edit distance, on random misspellings.
    @Test func typoSearchMatchesASlowReference() {
        func cost(_ a: [UInt8], _ b: [UInt8]) -> Int {
            var t = Array(repeating: Array(repeating: 0, count: b.count + 1), count: a.count + 1)
            for i in 0...a.count { for j in 0...b.count {
                if i == 0 || j == 0 { t[i][j] = (i + j) * 2; continue }
                let sound = Set([a[i - 1], b[j - 1]]) == [Hangul.ae, Hangul.e] ? 1 : 2
                t[i][j] = min(t[i - 1][j] + 2, t[i][j - 1] + 2, t[i - 1][j - 1] + (a[i - 1] == b[j - 1] ? 0 : sound))
            } }
            return t[a.count][b.count]
        }
        var random = SystemRandomNumberGenerator()
        let sample = KeyIndex((0..<1500).map { _ in dictionary.korean.items.randomElement(using: &random)! })
        for _ in 0..<40 {
            var typed = sample.items.randomElement(using: &random)!.keys
            typed[Int.random(in: 0..<typed.count, using: &random)] = Hangul.keys("ㅏ")[0]
            guard typed.count > 3 else { continue }
            let limit = typed.count > 6 ? 4 : 2
            for partial in [false, true] {
                let fast = sample.near(typed, limit: limit, partial: partial).map { "\($0.item.id) \($0.cost)" }
                let slow = sample.items.compactMap { item -> String? in
                    let ends = partial ? Array(0...item.keys.count) : [item.keys.count]
                    let best = ends.map { cost(typed, Array(item.keys.prefix($0))) }.min()!
                    return best <= limit ? "\(item.id) \(best)" : nil
                }
                #expect(fast == slow, "\(typed) partial \(partial)")
            }
        }
    }

    @Test func offersMoreThanAScreenful() {
        #expect(dictionary.suggestions(for: "무").count == 30)
        #expect(dictionary.suggestions(for: "무").allSatisfy { $0.word.hasPrefix("무") })
        #expect(dictionary.suggestions(for: "눈치").count >= 8)
    }

    @Test func isInstant() {
        _ = dictionary.count
        var slowest: (Duration, String) = (.zero, "")
        for typed in ["ㄱ", "가", "ㅎ", "하", "s", "be", "찌게", "멘붕", "어떻해", "김치찌게", "awkwrd", "먹었었는데요", "completly wrnog", String(repeating: "가나다", count: 40)] {
            let time = (0..<3).map { _ in ContinuousClock().measure { _ = dictionary.suggestions(for: typed) } }.min()!
            if time > slowest.0 { slowest = (time, typed) }
        }
        print("Slowest suggestion list:", slowest)
        #expect(slowest.0 < .milliseconds(16)) // one frame
    }
}

