import Testing
@testable import TrainerCore

@Suite struct EndingTests {
    @Test(arguments: [
        ("부끄럽다", "부끄러워서", "~아/어서"), ("부끄럽다", "부끄럽지", "~지"), ("부끄럽다", "부끄러워하지", "~아/어하지"), ("부끄럽다", "부끄러운", "~(으)ㄴ"),
        ("부끄럽다", "부끄러우면", "~(으)면"), ("부끄럽다", "부끄러웠어요", "~았/었어요"), ("부끄럽다", "부끄럽습니다", "~ㅂ/습니다"),
        ("가다", "가서", "~아/어서"), ("가다", "가요", "~아/어요"), ("가다", "가", "~아/어"), ("가다", "가고", "~고"), ("가다", "가면", "~(으)면"), ("가다", "가도", "~아/어도"),
        ("가다", "가도록", "~도록"), ("가다", "가지", "~지"), ("가다", "갔는데", "~았/었는데"), ("가다", "갈게요", "~(으)ㄹ게요"), ("가다", "갈", "~(으)ㄹ"),
        ("가다", "간", "~(으)ㄴ"), ("가다", "간다", "~ㄴ/는다"), ("가다", "갑니다", "~ㅂ/습니다"), ("가다", "가세요", "~(으)세요"), ("가다", "가니까", "~(으)니까"), ("가다", "가는", "~는"),
        ("먹다", "먹는다", "~ㄴ/는다"), ("먹다", "먹습니다", "~ㅂ/습니다"), ("먹다", "먹으려고", "~(으)려고"), ("먹다", "먹을까", "~(으)ㄹ까"), ("먹다", "먹어 봐", "~아/어 봐"),
        ("만들다", "만들고", "~고"), ("만들다", "만들지", "~지"), ("만들다", "만드는", "~는"), ("만들다", "만드세요", "~(으)세요"), ("만들다", "만듭니다", "~ㅂ/습니다"),
        ("만들다", "만들면", "~(으)면"), ("만들다", "만들게요", "~(으)ㄹ게요"), ("만들다", "만들었어", "~았/었어"), ("만들다", "만든다", "~ㄴ/는다"),
        ("듣다", "들어서", "~아/어서"), ("듣다", "들으면", "~(으)면"), ("듣다", "듣는데", "~는데"), ("모르다", "몰라서", "~아/어서"), ("짓다", "지었다", "~았/었다"),
        ("포기하다", "포기했어", "~았/었어"), ("포기하다", "포기해야", "~아/어야"), ("포기하다", "포기하지", "~지"), ("신경 쓰다", "신경 써서", "~아/어서"),
        ("마르다", "말라서", "~아/어서"), ("예쁘다", "예뻐졌어", "~아/어졌어"), ("떨어지다", "떨어지고", "~고"), ("떨어지다", "떨어지면", "~(으)면"),
    ]) func namesTheEnding(_ verb: String, _ form: String, _ ending: String) {
        #expect(Verb(verb)?.ending(of: form) == ending, "\(form)")
    }

    @Test func noEndingToName() {
        #expect(Verb("가다")?.ending(of: "가다") == nil)
        #expect(Verb("가다")?.ending(of: "왔어") == nil) // another word altogether
        let noun = PracticeSentence(ko: "오늘 **급식**에 떡볶이가 나왔어.", en: "e")
        #expect(noun.ending(of: "급식") == nil && !noun.isConjugated("급식"))
        let sea = PracticeSentence(ko: "여름에는 **바다**에 가요.", en: "e")
        #expect(sea.ending(of: "바다") == nil && !sea.isConjugated("바다"))
        // Its spelling doesn't say how it conjugates, so the card only says it's another form
        let red = PracticeSentence(ko: "얼굴이 **빨개서** 놀랐어.", en: "e")
        #expect(red.ending(of: "빨갛다") == nil && red.isConjugated("빨갛다"))
    }

    /// The answer must not show in its own hint.
    @Test func neverGivesTheWordAway() {
        for word in ["부끄럽다", "만들다", "듣다", "포기하다", "먹다"] {
            let verb = Verb(word)!
            for form in [verb.form(.eo("서")), verb.form(.ss("어요")), verb.form(.eu("면")), verb.form(.l("게요")), verb.form(.plain("고"))] {
                #expect(verb.ending(of: form).map { !$0.contains(word.dropLast()) } == true, "\(form)")
            }
        }
    }
}
