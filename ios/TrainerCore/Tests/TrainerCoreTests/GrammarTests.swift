import Foundation
import Testing
@testable import TrainerCore

private let calendar: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "America/New_York")!
    c.firstWeekday = 1
    return c
}()
private let sunday = "2026-12-27"
private let cham = Pattern.all[0]

private func drill(_ verb: String, _ id: String, before: String = "막 그걸", pattern: Pattern = cham) -> Drill {
    let form = Verb(verb)!.form(pattern.endings[0]) + pattern.tails[0]
    return Drill(pattern, verb: verb, situation: "Something happens.", ko: "\(before) **\(form)**.", en: "English \(id)", id: id)!
}

@Suite struct VerbTests {
    @Test(arguments: [
        // verb, (으)려던, (으)ㄹ걸, (으)ㄴ, 는, 아/어, past 걸
        ("가다", "가려던", "갈걸", "간", "가는", "가", "갔을걸"),
        ("먹다", "먹으려던", "먹을걸", "먹은", "먹는", "먹어", "먹었을걸"),
        ("듣다", "들으려던", "들을걸", "들은", "듣는", "들어", "들었을걸"),
        ("걷다", "걸으려던", "걸을걸", "걸은", "걷는", "걸어", "걸었을걸"),
        ("받다", "받으려던", "받을걸", "받은", "받는", "받아", "받았을걸"),
        ("만들다", "만들려던", "만들걸", "만든", "만드는", "만들어", "만들었을걸"),
        ("놀다", "놀려던", "놀걸", "논", "노는", "놀아", "놀았을걸"),
        ("돕다", "도우려던", "도울걸", "도운", "돕는", "도와", "도왔을걸"),
        ("눕다", "누우려던", "누울걸", "누운", "눕는", "누워", "누웠을걸"),
        ("입다", "입으려던", "입을걸", "입은", "입는", "입어", "입었을걸"),
        ("짓다", "지으려던", "지을걸", "지은", "짓는", "지어", "지었을걸"),
        ("씻다", "씻으려던", "씻을걸", "씻은", "씻는", "씻어", "씻었을걸"),
        ("하다", "하려던", "할걸", "한", "하는", "해", "했을걸"),
        ("전화하다", "전화하려던", "전화할걸", "전화한", "전화하는", "전화해", "전화했을걸"),
        ("보다", "보려던", "볼걸", "본", "보는", "봐", "봤을걸"),
        ("주다", "주려던", "줄걸", "준", "주는", "줘", "줬을걸"),
        ("고치다", "고치려던", "고칠걸", "고친", "고치는", "고쳐", "고쳤을걸"),
        ("쓰다", "쓰려던", "쓸걸", "쓴", "쓰는", "써", "썼을걸"),
        ("잠그다", "잠그려던", "잠글걸", "잠근", "잠그는", "잠가", "잠갔을걸"),
        ("부르다", "부르려던", "부를걸", "부른", "부르는", "불러", "불렀을걸"),
        ("모르다", "모르려던", "모를걸", "모른", "모르는", "몰라", "몰랐을걸"),
        ("따르다", "따르려던", "따를걸", "따른", "따르는", "따라", "따랐을걸"),
        ("보내다", "보내려던", "보낼걸", "보낸", "보내는", "보내", "보냈을걸"),
        ("쉬다", "쉬려던", "쉴걸", "쉰", "쉬는", "쉬어", "쉬었을걸"),
        ("있다", "있으려던", "있을걸", "있은", "있는", "있어", "있었을걸"),
        ("놓다", "놓으려던", "놓을걸", "놓은", "놓는", "놓아", "놓았을걸"),
    ]) func conjugates(verb: String, ryeo: String, l: String, n: String, neun: String, eo: String, past: String) throws {
        let v = try #require(Verb(verb))
        #expect(v.form(.eu("려던")) == ryeo)
        #expect(v.form(.l("걸")) == l)
        #expect(v.form(.n("")) == n)
        #expect(v.form(.neun("는")) == neun)
        #expect(v.form(.eo("")) == eo)
        #expect(v.form(.past("걸")) == past)
        for ending: Ending in [.eu("려던"), .l("걸"), .n(""), .neun("는"), .plain("고"), .eo(""), .past("걸")] {
            #expect(v.mistake(ending) != v.form(ending))
            #expect(!v.rule(for: ending).isEmpty)
        }
    }

    @Test func leavesOutUnclearVerbs() {
        for text in ["묻다", "이르다", "그렇다", "푸르다", "먹어", "", "다", "eat다"] { #expect(Verb(text) == nil) }
    }

    @Test func commonMistakes() {
        #expect(Verb("듣다")!.mistake(.eu("려던")) == "듣으려던")
        #expect(Verb("만들다")!.mistake(.eu("려던")) == "만들으려던")
        #expect(Verb("만들다")!.mistake(.neun("는")) == "만들는")
    }
}

@Suite struct PatternTests {
    @Test func everyExampleFollowsItsOwnRule() throws {
        #expect(Pattern.all.count == 47)
        #expect(Set(Pattern.all.map(\.id)).count == 47)
        #expect(Set(Pattern.all.map(\.lesson)).isSuperset(of: 167...205))
        for pattern in Pattern.all {
            let marked = try #require(Blanks.parts(of: pattern.ko).first(where: \.isBlank)?.text)
            #expect(pattern.found(in: Blanks.plain(pattern.ko)) == marked, "\(pattern.title)")
            #expect(pattern.models.allSatisfy { pattern.base($0)?.form(pattern.endings[0]) != nil }, "\(pattern.title)")
            for tail in pattern.tails { for ending in pattern.endings {
                let word = pattern.takesNouns ? (pattern.id == "je-hoe" ? "3" : "사과") : { if case .adjective = ending { "편하다" } else { "하다" } }()
                let form = try #require(pattern.base(word)?.form(ending), "\(pattern.title)")
                let text = "그때 " + form + tail + "."
                #expect(pattern.found(in: text) != nil, "\(text)")
            } }
        }
        #expect(cham.example("먹다") == "먹으려던 참이다")
    }

    /// The word each example of the later weeks is made with.
    private static let words = [
        "gineunyo": "잘하다", "gi-maryeon": "실수하다", "l-gyeom": "하다", "jocha": "점심", "da-sipda": "늦다", "neun-deda": "싸다", "geona-malgeona": "웃다", "goseoya": "쓰다",
        "dapda": "너", "l-kka-sipda": "막히다", "keonyeong": "휴가", "ryeoni": "오다", "llak-mallak": "들다", "chigo": "한국인", "deuthada": "오다", "na-mana": "보다", "majeo": "버스",
        "neun-dung": "먹다", "myeon-sipda": "쉬다", "burida": "고집", "goseo": "씻다", "guyo": "좋다", "inama": "잠시", "na-na": "앉다", "geoni": "알다", "ropda": "향기",
        "rirago": "만나다", "ryeom": "쉬다", "eunama": "적다", "je-hoe": "10", "danda": "뛰다", "euna-written": "다하다", "ba": "말하다", "gi-geujieopda": "외롭다", "oni": "위험하다",
    ]

    @Test func everyLaterWeekCanBePracticed() throws {
        for pattern in Pattern.all.dropFirst(12) {
            let word = try #require(Self.words[pattern.id], "\(pattern.id)")
            let drill = try #require(Drill(pattern, verb: word, situation: "s", ko: pattern.ko, en: pattern.en), "\(pattern.title)")
            #expect(drill.isRight(drill.answer(.form), .form) && drill.isRight(drill.whole, .form) && !drill.rule.isEmpty)
            let decoy = try #require(drill.decoy, "\(pattern.title)")
            #expect(!drill.isRight(decoy, .form), "\(pattern.title) \(decoy)")
            #expect(!pattern.shapes.isEmpty)
        }
    }

    @Test func nounsAndNewEndings() {
        func form(_ id: String, _ word: String, _ i: Int = 0) -> String? { Pattern.all.first { $0.id == id }?.base(word)?.form(Pattern.all.first { $0.id == id }!.endings[i]) }
        #expect(form("keonyeong", "밥") == "밥은커녕" && form("keonyeong", "휴가") == "휴가는커녕")
        #expect(form("inama", "조금") == "조금이나마" && form("inama", "잠시") == "잠시나마")
        #expect(form("je-hoe", "3") == "제3회" && form("je-hoe", "2", 1) == "제2차" && form("je-hoe", "사과") == nil)
        #expect(form("na-mana", "만들다") == "만드나" && form("na-mana", "듣다") == "들으나" && form("na-mana", "가다") == "가나" && form("na-mana", "돕다") == "도우나")
        #expect(form("danda", "먹다") == "먹는단다" && form("danda", "만들다") == "만든단다" && form("danda", "듣다") == "듣는단다" && form("danda", "좋다") == nil && form("danda", "좋다", 2) == "좋단다")
        #expect(form("euna-written", "가다") == "갔으나" && form("euna-written", "돕다") == "도왔으나")
        #expect(form("oni", "먹다") == nil && form("oni", "드리다") == "드리오니")
        #expect(form("neun-deda", "좋다") == nil && form("neun-deda", "좋다", 1) == "좋은")
        #expect(form("ryeom", "듣다") == "들으렴" && form("ryeom", "만들다") == "만들렴")
    }

    /// Whatever ending a sentence has, it's on the card and not asked for.
    @Test func endingsAreNeverAskedFor() throws {
        for pattern in Pattern.all { for ending in pattern.endings { for tail in pattern.tails {
            let word = pattern.takesNouns ? (pattern.id == "je-hoe" ? "3" : "사과") : { if case .adjective = ending { "편하다" } else { "듣다" } }()
            guard let form = pattern.base(word)?.form(ending) else { continue } // ~오니 takes no final consonant
            let drill = try #require(Drill(pattern, verb: word, situation: "s", ko: "그때 **\(form)\(tail)**.", en: "e"), "\(pattern.title) \(form)\(tail)")
            #expect(drill.isRight(form, .form) || form == word, "\(form)\(tail)")
            if pattern.id == "da-boni" { continue } // see `blanks`
            #expect(drill.answer(.form) == form, "\(form)\(tail)")
            #expect(drill.parts(.form) == [.text("그때 "), .blank] + (tail.isEmpty ? [] : [.text(tail)]) + [.text(".")])
        } } }
    }

    @Test func endingsThatMeanTheSame() throws {
        func make(_ id: String, _ word: String, _ ko: String) throws -> Drill {
            try #require(Drill(Pattern.all.first { $0.id == id }!, verb: word, situation: "s", ko: ko, en: "e"))
        }
        let rest = try make("ryeom", "쉬다", "오늘은 푹 **쉬렴**.")
        #expect(rest.isRight("쉬려무나", .form) && !rest.isRight("쉬으렴", .form))
        let like = try make("dapda", "너", "그 말 참 **너다워요**.")
        #expect(like.isRight("너답네요", .form) && !like.isRight("너다운", .form) && !like.isRight("너답어요", .form))
        let late = try make("da-sipda", "늦다", "좀 **늦었다 싶었어**.")
        #expect(late.isRight("늦었다", .form) && late.isRight("늦었다 싶었어", .form) && !late.isRight("늦었다 싶으면", .form) && !late.isRight("늦다", .form))
    }

    @Test func otherWordsAreNotThePattern() {
        #expect(Pattern.all[2].found(in: "그걸 샀어요.") == nil)
        #expect(Pattern.all[3].found(in: "라면에서 김에 밥을 싸요.") == nil)
        #expect(cham.found(in: "참이었어.") == nil)
    }
}

@Suite struct DrillTests {
    @Test func onlyRightFormsGetIn() {
        func make(_ verb: String, _ ko: String, _ pattern: Pattern = cham) -> Drill? { Drill(pattern, verb: verb, situation: "s", ko: ko, en: "e") }
        #expect(make("듣다", "그 노래를 **들으려던 참이었어**.") != nil)
        #expect(make("듣다", "그 노래를 **듣으려던 참이었어**.") == nil)
        #expect(make("만들다", "저녁을 **만들으려던 참이었어**.") == nil)
        #expect(make("먹다", "밥을 **먹으려던** 참이었어.") == nil) // the pattern isn't all marked
        #expect(make("먹다", "밥을 **먹으려던 참**.") == nil)
        #expect(make("먹다", "밥을 **먹으려던 참이었어**요.") == nil)
        #expect(make("먹다", "밥을 먹으려던 참이었어.") == nil)
        #expect(make("좋다", "날씨가 **좋는 바람에** 나갔어요.", Pattern.all[1]) == nil)
        #expect(make("바쁘다", "아마 **바쁠걸요**.", Pattern.all[2]) != nil)
    }

    @Test func blanks() throws {
        let d = drill("먹다", "a")
        #expect(d.answer(.form) == "먹으려던")
        #expect(d.parts(.form) == [.text("막 그걸 "), .blank, .text(" 참이었어"), .text(".")])
        let walk = try #require(Drill(Pattern.all[4], verb: "걷다", situation: "s", ko: "매일 **걷다 보니** 건강해졌어요.", en: "e"))
        #expect(walk.answer(.form) == "걷다 보니") // 걷다 alone would be the verb that's shown
        #expect(walk.isRight("걷다 보니까", .form) && !walk.isRight("걷다", .form))
        let guess = try #require(Drill(Pattern.all[2], verb: "듣다", situation: "s", ko: "음악을 **들을걸요**.", en: "e"))
        #expect(guess.answer(.form) == "들을걸" && guess.isRight("들을걸요", .form))
    }

    @Test func answers() {
        let d = drill("먹다", "a")
        #expect(d.isRight("먹으려던", .form))
        #expect(d.isRight("먹으려던 참이었어", .form))
        #expect(!d.isRight("먹려던", .form))
        #expect(d.isRight("먹으려던참이었어요", .form))
        #expect(!d.isRight("", .form))
    }

    @Test func building() throws {
        let d = try #require(Drill(cham, verb: "만들다", situation: "s", ko: "안 그래도 저녁을 **만들려던 참이었어**.", en: "e",
                                   orders: ["저녁을 안 그래도 만들려던 참이었어.", "저녁을 만들려던 참이었어."]))
        #expect(d.pieces == ["안", "그래도", "저녁을", "만들려던", "참이었어"])
        #expect(d.decoy == "만들으려던")
        #expect(d.canBuild)
        #expect(d.orders.count == 1) // the other one lost a word
        #expect(d.isRight("저녁을 안 그래도 만들려던 참이었어", .build))
        #expect(!d.isRight("만들려던 안 그래도 저녁을 참이었어", .build))
        // An ending joined to the verb stays on the wrong form too
        let guess = try #require(Drill(Pattern.all[2], verb: "듣다", situation: "s", ko: "지금 음악을 **들을걸요**.", en: "e"))
        #expect(guess.decoy == "듣을걸요")
    }
}

@Suite struct GrammarWeekTests {
    private func library() -> Library {
        var l = Library()
        l.startGrammarWeek(on: sunday, calendar: calendar)
        l.addDrills(["먹다", "가다", "듣다", "만들다", "돕다", "자다", "읽다", "보다"].enumerated().map { drill($1, "\($0)", before: "막 \($1)") })
        return l
    }

    @Test func aRoundMixesKindsOfVerbs() {
        let l = library(), round = l.drillRound()
        #expect(round.count == 5)
        #expect(Set(round.map(\.id)).count == 5)
        #expect(round.map(\.kind) == [.form, .form, .form, .form, .build])
        let kinds = round.prefix(4).compactMap { l.drill($0.id) }.compactMap { Verb($0.verb)?.kind }
        #expect(Set(kinds.map { "\($0)" }).count == 4)
    }

    @Test func sentencesDontRepeatUntilAllAreUsed() {
        var l = library()
        l.addDrills((0..<22).map { drill("전화하다", "x\($0)", before: "막 너\($0)") })
        var seen: [String] = []
        for _ in 0..<6 { for item in l.drillRound() { seen.append(item.id); l.finishDrill(item.id, missed: false, on: sunday) } }
        #expect(seen.count == 30 && Set(seen).count == 30)
        #expect(l.unusedDrills == 0)
        #expect(l.drillRound().count == 5)
    }

    @Test func missedOnesComeBackTomorrow() {
        var l = library()
        l.finishDrill("2", missed: true, on: sunday)
        l.finishDrill("2", missed: false, on: sunday) // right at the end of the same round
        #expect(l.missedDrills(on: sunday).isEmpty)
        #expect(l.missedDrills(on: "2026-12-28") == ["2"])
        #expect(l.drillRound().contains { $0.id == "2" })
        l.finishDrill("2", missed: false, on: "2026-12-28")
        #expect(l.missedDrills(on: "2026-12-29").isEmpty)
    }

    @Test func theNextPatternWaitsForAFinishedScene() throws {
        var l = library()
        l.meetPattern(on: sunday)
        l.startGrammarWeek(on: "2027-01-05", calendar: calendar)
        #expect(l.pattern == cham)
        l.add("동창", "schoolmate", on: sunday)
        l.introduce("동창", on: sunday)
        let line = Scene.Line(speaker: "", ko: "**동창**이 왔다.", en: "A schoolmate came.", words: ["동창"])
        let scene = try #require(Scene(title: "t", lines: [line], allowed: ["동창"], week: sunday, pattern: cham.id))
        l.addScenes([scene], on: sunday, calendar: calendar)
        l.finishScene(scene.id, on: "2027-01-05", storyID: 1)
        #expect(l.pattern == cham)
        l.startGrammarWeek(on: "2027-01-06", calendar: calendar)
        #expect(l.pattern == Pattern.all[1])
        #expect(!l.hasMetPattern)
        #expect(l.drills.isEmpty)
    }

    @Test func aFinishedPatternStaysThisWeek() {
        var l = library()
        l.finishPattern(cham.id)
        l.startGrammarWeek(on: "2026-12-30", calendar: calendar)
        #expect(l.pattern == cham)
        l.startGrammarWeek(on: "2027-01-03", calendar: calendar)
        #expect(l.pattern == Pattern.all[1])
        // Each round now has one sentence from the week before
        l.addDrills(["먹다", "가다", "만들다", "듣다", "오다", "자다"].enumerated().map { drill($1, "n\($0)", before: "비가 \($1)", pattern: Pattern.all[1]) })
        let round = l.drillRound()
        #expect(round.count == 5)
        #expect(round.count { l.drill($0.id)?.pattern == cham.id } == 1)
    }

    @Test func thePlanShowsHowFarItIs() {
        var l = library()
        #expect(l.patternsDone == 0)
        #expect(l.stage(of: cham) == .current && l.stage(of: Pattern.all[1]) == .ahead)
        #expect(l.nextPatternDay(after: sunday, calendar: calendar) == nil)
        l.finishPattern(cham.id)
        #expect(l.patternsDone == 1 && l.stage(of: cham) == .done)
        #expect(l.nextPatternDay(after: "2026-12-30", calendar: calendar) == "2027-01-03")
        l.startGrammarWeek(on: "2027-01-03", calendar: calendar)
        #expect(l.patternsDone == 1 && l.stage(of: Pattern.all[1]) == .current && l.stage(of: Pattern.all[2]) == .ahead)
        #expect(l.nextPatternDay(after: "2027-01-03", calendar: calendar) == nil)
    }

    @Test func anEarlierPatternCanBeReviewed() {
        var l = library()
        l.finishPattern(cham.id)
        l.startGrammarWeek(on: "2027-01-03", calendar: calendar)
        l.addDrills(["먹다", "가다", "만들다", "듣다", "오다", "자다"].enumerated().map { drill($1, "n\($0)", before: "비가 \($1)", pattern: Pattern.all[1]) })
        let round = l.drillRound(reviewing: cham)
        #expect(round.map(\.kind) == [.form, .form, .form, .form, .build])
        #expect(Set(round.map(\.id)).count == 5)
        #expect(round.allSatisfy { l.drill($0.id)?.pattern == cham.id })
        #expect(l.practiced(cham).isEmpty)
        l.finishDrill("1", missed: false, on: "2027-01-03")
        l.finishDrill("2", missed: true, on: "2027-01-04")
        #expect(l.practiced(cham).map(\.id) == ["2", "1"])
        #expect(l.unusedDrills(of: cham) == 6 && l.unusedDrills == 6)
        // Going over an old one doesn't move the plan
        #expect(l.pattern == Pattern.all[1] && l.patternsDone == 1)
        #expect(l.drillRound(reviewing: Pattern.all[5]).isEmpty)
    }

    @Test func theLastPatternStays() {
        var l = library()
        for i in 1...60 {
            l.finishPattern(l.pattern.id)
            l.startGrammarWeek(on: Days.adding(7 * i, to: sunday, calendar: calendar), calendar: calendar)
        }
        #expect(l.pattern == Pattern.all.last)
        #expect(l.patternsDone == 47 && l.nextPatternDay(after: sunday, calendar: calendar) == nil)
    }

    @Test func backupsKeepIt() throws {
        var l = library()
        l.meetPattern(on: sunday)
        l.finishDrill("2", missed: true, on: sunday)
        let file = try Backup(data: l.encoded())
        #expect(Library(restoring: file) == l)
        var other = Library()
        _ = other.merge(file, on: sunday, calendar: calendar)
        #expect(other.grammar == l.grammar)
        // A file from before the grammar
        let old = try Backup(data: Data(#"{"progress":{"words":{}},"stories":[],"weeklyLimit":10}"#.utf8))
        #expect(Library(restoring: old).pattern == cham)
    }
}

@Suite struct GrammarSessionTests {
    private let words = ["가", "나"].map { Word(ko: $0, en: "x", added: sunday) }
    private let all = Set(Session.Round.allCases)

    @Test func order() {
        let s = Session(.init(reviews: words, new: []), rounds: all, scene: "s", pattern: "p", drills: ["d1", "d2"], sentences: ["가"], shuffle: { $0 })
        #expect(s.cards.map(\.round) == [.see, .see, .say, .say, .pattern, .scene, .use, .use, .type])
        let off = Session(.init(reviews: words, new: []), rounds: all.subtracting([.use]), scene: "s", pattern: "p", drills: ["d1"], shuffle: { $0 })
        #expect(off.cards.map(\.round) == [.see, .see, .say, .say, .scene])
    }

    @Test func lateArrivals() {
        var s = Session(.init(reviews: words, new: []), rounds: all, sentences: ["가"], shuffle: { $0 })
        s.addDrills(["d1"])
        #expect(!s.cards.contains { $0.round == .use }) // no scene yet
        s.addScene("s", pattern: "p")
        s.addDrills(["d1", "d2"])
        s.addDrills(["d1", "d2"])
        #expect(s.cards.suffix(5).map(\.round) == [.pattern, .scene, .use, .use, .type])
        while s.current?.round != .type { s.advance() }
        s.addDrills(["d3"])
        #expect(s.cards.last?.ko == "d3")
    }

    @Test func aRoundOnItsOwn() {
        var s = Session(drills: ["a", "b"])
        #expect(!s.isLastOfRound)
        s.repeatCurrent()
        s.advance()
        #expect(!s.isLastOfRound)
        s.advance()
        #expect(s.current?.ko == "a" && s.isLastOfRound)
    }
}
