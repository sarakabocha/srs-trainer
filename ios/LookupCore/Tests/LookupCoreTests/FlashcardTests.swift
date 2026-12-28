import Testing
@testable import LookupCore

@Suite struct FlashcardTests {
    @Test func givesShortMeanings() {
        #expect(dictionary.flashcardMeanings(of: "갑자기") == ["suddenly, all of a sudden"])
        #expect(dictionary.flashcardMeanings(of: " 바다 ") == ["sea"])
        #expect(dictionary.flashcardMeanings(of: "배").contains("pear"))
        #expect(dictionary.flashcardMeanings(of: "sea").isEmpty)
        #expect(dictionary.flashcardMeanings(of: "멘붕").isEmpty)
    }

    @Test func leavesOutNotes() {
        #expect(LookupDictionary.withoutNotes("gross domestic product (GDP)") == "gross domestic product")
        #expect(LookupDictionary.withoutNotes("(not) at all, completely") == "not at all, completely")
        #expect(LookupDictionary.withoutNotes("(construction) be completed") == "be completed")
        let bracketed = dictionary.entries.filter { $0.senses.contains("(") || $0.senses.contains(")") }.map(\.word)
        #expect(bracketed.count > 50)
        #expect(bracketed.filter { word in dictionary.flashcardMeanings(of: word).contains { $0.contains("(") || $0.contains(")") } } == [])
    }

    @Test(arguments: [("고양이가", "고양이"), ("없었다", "없다"), ("먹었어요", "먹다"), ("고마워요", "고맙다"), ("회의에", "회의"), ("조용했다", "조용하다"), ("나가", "나가다")])
    func findsTheWordBehindAForm(form: String, base: String) { #expect(dictionary.baseWords(of: form).contains(base), "\(dictionary.baseWords(of: form))") }

    @Test func putsTheLikelierWordFirst() {
        #expect(dictionary.baseWords(of: "가는").first == "가다")
        #expect(dictionary.baseWords(of: "고양이가").first == "고양이")
    }
}
