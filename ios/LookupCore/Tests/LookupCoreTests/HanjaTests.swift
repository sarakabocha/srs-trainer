import Testing
@testable import LookupCore

private let hanja = try! Hanja.bundled()

@Suite struct HanjaTests {
    private func characters(_ ko: String, _ en: String) -> String { hanja.blocks(of: ko, meaning: en).map(\.character).joined() }

    @Test(arguments: [("급식", "school meal", "給食"), ("과제", "assignment", "課題"), ("남방", "button-up shirt", "南方"), ("생존하다", "survive", "生存"),
                      ("교장선생님", "principal", "校長先生"), ("교감 선생님", "vice principal", "校監先生"), ("동시", "at the same time", "同時")])
    func findsTheBlocks(ko: String, en: String, expected: String) { #expect(characters(ko, en) == expected) }

    @Test func tellsHomonymsApart() {
        #expect(characters("수도", "capital city") == "首都")
        #expect(characters("수도", "water supply") == "水道")
        #expect(characters("수도", "") == "") // unclear, so nothing
        #expect(characters("동시", "children's poetry") == "童詩")
        #expect(characters("배", "pear") == "")
    }

    @Test func nativeWordsHaveNone() {
        for ko in ["갑자기", "사랑", "바다", "설레다", "멘붕", ""] { #expect(characters(ko, "x") == "") }
    }

    @Test func labelsTheBlocks() {
        #expect(hanja.blocks(of: "급식", meaning: "").map(\.meaning) == ["give", "eat, food"])
        #expect(hanja.blocks(of: "여자", meaning: "woman").first?.sound == "여")
    }

    @Test func guessesAddOneNewBlock() {
        let words = [("급식", "school meal"), ("갑자기", "suddenly"), ("교장선생님", "principal")]
        for _ in 0..<50 {
            let found = hanja.guesses(from: words, known: ["급식", "월급"], limit: 5)
            #expect(found.map(\.source) == ["급식", "교장선생님"])
            for g in found {
                #expect(g.ko != "월급" && g.blocks.allSatisfy { $0.meaning != nil } && g.blocks.contains(g.known) && g.blocks.contains(g.new) && g.new != g.known)
                let choices = hanja.choices(for: g)
                #expect(Set(choices).count == 4 && choices.contains(g.meaning))
            }
        }
        #expect(hanja.guesses(from: words, known: [], limit: 1).count == 1)
    }

    /// Every word in the list has to be usable from some word.
    @Test func everySentenceHoldsItsWord() {
        let all = hanja.guesses(from: [("수도", "water supply"), ("학생", "student"), ("식당", "restaurant")], known: [], limit: 9) { $0 }
        #expect(all.count == 3)
        for g in all { #expect(g.sentence.map { $0.contains(g.ko) } ?? true && (g.sentence == nil) == (g.translation == nil)) }
    }
}
