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

private func library(_ count: Int, limit: Int = 10) -> Library {
    var l = Library()
    l.weeklyLimit = limit
    for i in 0..<count { l.add("단어\(i)", "word \(i)", on: sunday) }
    return l
}

@Suite struct PaceTests {
    @Test func aBigListStillGivesOnlyTheWeeksWords() {
        var l = library(200)
        var perDay: [Int] = []
        for d in 0..<7 {
            let day = Days.adding(d, to: sunday, calendar: calendar)
            let new = l.plan(on: day, calendar: calendar).new
            perDay.append(new.count)
            for w in new { l.rate(w.ko, .good, on: day, calendar: calendar) }
        }
        #expect(perDay == [2, 2, 2, 2, 2, 0, 0])
        #expect(l.plan(on: "2027-01-03", calendar: calendar).new.count == 2)
    }

    @Test func extraWordsStopAtTheLimit() {
        var l = library(50, limit: 12)
        var total = 0
        while case let new = l.extra(on: sunday, calendar: calendar).new, !new.isEmpty {
            total += new.count
            for w in new { l.introduce(w.ko, on: sunday) }
        }
        #expect(total == 12)
        #expect(l.plan(on: sunday, calendar: calendar).new.isEmpty)
    }

    @Test func limitCannotPassTwelve() {
        var l = Library()
        l.weeklyLimit = 40
        #expect(l.weeklyLimit == 12)
    }

    @Test func wordsComeInTheOrderAdded() {
        var l = library(12)
        #expect(l.waiting.prefix(3).map(\.ko) == ["단어0", "단어1", "단어2"])
        l.moveToFront("단어7")
        #expect(l.waiting.first?.ko == "단어7")
    }

    @Test func reviewsAreCappedAfterABreak() {
        var l = library(60)
        for w in l.waiting { l.introduce(w.ko, on: "2026-11-01") }
        #expect(l.plan(on: sunday, calendar: calendar).reviews.count == Library.reviewsPerDay)
    }
}

@Suite struct ScheduleTests {
    @Test func knownWordsMoveAway() {
        var w = Word(ko: "막상", en: "actually", added: sunday)
        var gaps: [Int] = []
        for _ in 0..<8 {
            Schedule.rate(&w, .good, on: sunday, calendar: calendar)
            let days = calendar.dateComponents([.day], from: Days.date(of: sunday, calendar: calendar)!, to: Days.date(of: w.nextReview!, calendar: calendar)!).day!
            gaps.append(days)
        }
        #expect(gaps == [3, 7, 14, 30, 60, 120, 240, 240])
    }

    @Test func forgottenWordsComeBackTomorrow() {
        var w = Word(ko: "막상", en: "actually", added: sunday)
        w.level = 3
        Schedule.rate(&w, .hard, on: sunday, calendar: calendar)
        #expect(w.level == 2 && w.hardCount == 1 && w.nextReview == "2026-12-28")
    }

    @Test func daysSurviveClockChanges() {
        #expect(Days.adding(1, to: "2026-10-31", calendar: calendar) == "2026-11-01")
        #expect(Days.adding(1, to: "2026-11-01", calendar: calendar) == "2026-11-02")
        #expect(Days.adding(1, to: "2026-12-31", calendar: calendar) == "2027-01-01")
    }
}

@Suite struct ImportTests {
    let web = Data("""
    {"progress":{"words":{
      "생존하다":{"ko":"생존하다","en":"survive","level":3,"hardCount":0,"nextReview":"2026-03-24","added":"2026-03-01","theme":"life"},
      "인원만큼":{"ko":"인원만큼","en":"by headcount","level":0,"hardCount":0,"nextReview":"2026-03-22","added":"2026-03-22"},
      "최근":{"ko":"최근","en":"recent","level":2,"hardCount":1,"nextReview":"2026-12-30","added":"2026-12-01"},
      "고장":{"ko":"고장"}
    },"sessions":14,"streak":3,"lastDate":"2026-03-21"},
    "stories":[{"id":1774000000000,"date":"2026-03-21","korean":"**생존하다** 이야기","english":"A story","words":[]}]}
    """.utf8)

    @Test func overdueWebWordsWaitAndKeepTheirLevel() throws {
        var l = Library()
        let r = l.merge(try Backup(data: web), on: sunday, calendar: calendar)
        #expect(r == .init(added: 3, unreadable: 1, stories: 1, paced: 1))
        #expect(l.due(on: sunday).isEmpty)
        #expect(l.words["생존하다"]?.level == 3 && l.words["생존하다"]?.isWaiting == true)
        #expect(l.words["최근"]?.isWaiting == false)
        #expect(l.sessions == 14)
    }

    @Test func returningWords() throws {
        var l = Library()
        _ = l.merge(try Backup(data: web), on: sunday, calendar: calendar)
        var known = l
        known.rate("생존하다", .good, on: sunday, calendar: calendar)
        #expect(known.words["생존하다"]?.nextReview == "2027-01-26")
        l.rate("생존하다", .hard, on: sunday, calendar: calendar)
        #expect(l.words["생존하다"]?.level == 0)
        #expect(l.introducedThisWeek(on: sunday, calendar: calendar) == 1)
    }

    @Test func importingTwiceChangesNothing() throws {
        var l = Library()
        _ = l.merge(try Backup(data: web), on: sunday, calendar: calendar)
        l.rate("인원만큼", .good, on: sunday, calendar: calendar)
        let before = l
        let r = l.merge(try Backup(data: web), on: sunday, calendar: calendar)
        #expect(l == before && r.added == 0 && r.skipped == 3)
    }

    @Test func ownFileRoundTrips() throws {
        var l = library(5, limit: 7)
        l.rate("단어1", .ok, on: sunday, calendar: calendar)
        l.words["단어2"]?.collocations = (.init(ko: "단어2", wrong: .init(ko: "c", en: "c"), options: ["a", "b", "c", "d"].map { .init(ko: $0, en: $0) }))
        l.finishSession(on: sunday, calendar: calendar)
        #expect(Library(restoring: try Backup(data: l.encoded())) == l)
        var fresh = Library()
        _ = fresh.merge(try Backup(data: l.encoded()), on: "2027-06-01", calendar: calendar)
        #expect(fresh.weeklyLimit == 7 && fresh.learning.map(\.ko) == ["단어1"])
    }

    @Test func otherFiles() throws {
        #expect(throws: Backup.Problem.self) { try Backup(data: Data("{\"a\":1}".utf8)) }
        #expect(throws: Backup.Problem.self) { try Backup(data: Data("hello".utf8)) }
        let trailing = Data("{\"words\":{\"막상\":{\"ko\":\"막상\",\"en\":\"actually\"},},\"sessions\":1}".utf8)
        #expect(try Backup(data: trailing).words.count == 1)
    }

    @Test func damagedFileIsKept() throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = LibraryFile(url: folder.appending(path: "library.json"))
        try Data("{broken".utf8).write(to: file.url)
        #expect(throws: (any Error).self) { try file.load() }
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).count == 2)
    }
}

@Suite struct PracticeTests {
    @Test func onlyForgottenWordsMove() {
        var l = library(3)
        for i in 0..<2 { l.rate("단어\(i)", .good, on: sunday, calendar: calendar) }
        let before = l
        let monday = Days.adding(1, to: sunday, calendar: calendar)
        l.practice("단어0", .good, on: sunday, calendar: calendar)
        l.practice("단어0", .ok, on: sunday, calendar: calendar)
        l.practice("단어2", .hard, on: sunday, calendar: calendar) // not started
        #expect(l == before)
        l.practice("단어1", .hard, on: sunday, calendar: calendar)
        #expect(l.words["단어1"]?.nextReview == monday && l.words["단어1"]?.hardCount == 1)
        l.practice("단어1", .hard, on: sunday, calendar: calendar)
        #expect(l.words["단어1"]?.hardCount == 1) // already coming back tomorrow
    }

    @Test func dueWordsAreRatedAsUsual() throws {
        var l = library(1)
        l.rate("단어0", .good, on: sunday, calendar: calendar)
        let due = try #require(l.words["단어0"]?.nextReview)
        var same = l
        l.practice("단어0", .good, on: due, calendar: calendar)
        same.rate("단어0", .good, on: due, calendar: calendar)
        #expect(l == same && l.words["단어0"]?.nextReview != due)
    }
}

@Suite struct HookTests {
    @Test func hooksAreKeptThroughEditsAndBackups() throws {
        var l = library(2)
        l.setHook("단어0", "  a  word\nshop ")
        #expect(l.words["단어0"]?.hook == "a word shop")
        l.edit("단어0", ko: "단어0", en: "other")
        l.guessed = ["월급", "동창"]
        #expect(Library(restoring: try Backup(data: l.encoded())) == l)
        var other = Library()
        _ = other.merge(try Backup(data: l.encoded()), on: sunday, calendar: calendar)
        #expect(other.words["단어0"]?.hook == "a word shop" && other.guessed == l.guessed)
        l.setHook("단어0", " ")
        #expect(l.words["단어0"]?.hook == nil)
    }

    @Test func askedForOnlyAfterTwoMisses() {
        var l = library(1)
        l.rate("단어0", .hard, on: sunday, calendar: calendar)
        #expect(l.words["단어0"]?.needsHook == false)
        l.rate("단어0", .hard, on: sunday, calendar: calendar)
        #expect(l.words["단어0"]?.needsHook == true)
        l.setHook("단어0", "x")
        #expect(l.words["단어0"]?.needsHook == false)
    }
}

@Suite struct ListTests {
    @Test func separators() {
        let r = WordList.parse("갑자기 suddenly\n눈치 보다 - to read the room, tread carefully\n막상: actually\n은근히—subtly\n\nhello\n설레다")
        #expect(r.entries.map(\.ko) == ["갑자기", "눈치 보다", "막상", "은근히"])
        #expect(r.entries.map(\.en) == ["suddenly", "to read the room, tread carefully", "actually", "subtly"])
        #expect(r.unreadable == ["hello", "설레다"])
    }

    @Test func answers() {
        #expect(Answer.matches("눈치보다 ", "눈치 보다"))
        #expect(!Answer.matches("눈치", "눈치 보다"))
        #expect(!Answer.matches("", "~"))
    }

    @Test func editing() {
        var l = library(3)
        l.rate("단어0", .good, on: sunday, calendar: calendar)
        let renamed = l.edit("단어0", ko: "단어", en: "word")
        #expect(renamed)
        #expect(l.words["단어"]?.level == 1 && l.words["단어0"] == nil)
        let clash = l.edit("단어", ko: "단어1", en: "x")
        #expect(!clash)
        #expect(l.words.count == 3)
    }
}

@Suite struct SessionTests {
    @Test func rounds() {
        let l = library(2)
        let s = Session(l.plan(on: sunday, calendar: calendar), rounds: [.say, .scene, .type], scene: "a", sentences: ["단어1"]) { $0 }
        #expect(s.cards.map(\.round) == [.meet, .meet, .see, .see, .say, .say, .scene, .type])
    }

    @Test func forgottenWordsRepeatAndOnlyTheFirstRatingCounts() {
        let l = library(2)
        var s = Session(l.plan(on: sunday, calendar: calendar), rounds: [.say]) { $0 }
        s.advance(); s.advance()
        let first = s.rate(.hard)
        _ = s.rate(.good)
        #expect(first && s.current?.ko == "단어0" && s.current?.round == .see)
        let again = s.rate(.good)
        #expect(!again && s.ratings["단어0"] == .hard && s.current?.round == .say)
    }

    @Test func lateArrivals() {
        let l = library(2)
        var s = Session(l.plan(on: sunday, calendar: calendar), rounds: [.say]) { $0 }
        s.addSentences(["단어1", "없음"])
        s.addScene("a"); s.addScene("b")
        #expect(s.cards.map(\.round) == [.meet, .meet, .see, .see, .say, .say, .scene, .type])
        #expect(Set(s.cards.map(\.id)).count == s.cards.count)
        s.advance(); s.advance()
        _ = s.rate(.hard) // comes back, so its phase gets longer
        #expect(s.phases.map(\.round) == [.meet, .see, .say, .scene, .type])
        #expect(s.phases.map(\.done) == [2, 1, 0, 0, 0] && s.phases.map(\.total) == [2, 3, 2, 1, 1])
        while !s.isFinished { s.advance() }
        #expect(s.phases.allSatisfy { $0.done == $0.total })
        s.addSentences(["단어0"]); s.addScene("c")
        #expect(s.cards.count == 9)
    }
}

private func scene(_ words: [String], id: String = "s", week: Day = sunday) -> Scene {
    Scene(title: "t", lines: words.map { .init(speaker: "민지", ko: "이 **\($0)**를 봐.", en: "Look.", words: [$0]) }, allowed: Set(words), week: week, id: id)!
}

@Suite struct LessonTests {
    @Test func scenesKeepOnlyBlanksThatCanBeFilled() throws {
        let lines: [Scene.Line] = [
            .init(speaker: "민지", ko: "**급식** 먹고 **수도** 옆에서 봐.", en: "See you.", words: ["급식", "수도"]),
            .init(speaker: "", ko: "**급식**은 맛있다.", en: "Good.", words: ["급식"]), // twice
            .init(speaker: "", ko: "**남방**을 **입고** 왔다.", en: "Came.", words: ["남방"]), // blanks and words don't match
            .init(speaker: "", ko: "이건 **깨졌다", en: "Broken.", words: ["깨지다"]),
            .init(speaker: "", ko: "수도가 **고장** 났다.", en: "Broke.", words: ["고장"]), // not asked for
        ]
        let s = try #require(Scene(title: "t", lines: lines, allowed: ["급식", "수도", "남방", "깨지다"], week: sunday))
        #expect(s.words == ["급식", "수도"] && s.answers == ["급식", "수도"])
        #expect(s.lines.map(\.ko) == ["**급식** 먹고 **수도** 옆에서 봐.", "급식은 맛있다.", "남방을 입고 왔다.", "이건 깨졌다", "수도가 고장 났다."])
        #expect(Scene(title: "t", lines: lines, allowed: [], week: sunday) == nil)
    }

    @Test func answersInSentences() {
        let s = PracticeSentence(ko: "나는 겨우 **살아남았**다.", en: "I barely **survived**.")
        #expect(s.isUsable && s.answer == "살아남았")
        #expect(s.check("살아남았", word: "살아남다") == .right && s.check("살아남았다", word: "살아남다") == .right)
        #expect(s.check("살아남다", word: "살아남다") == .otherForm && s.check("죽었다", word: "살아남다") == .wrong && s.check("", word: "살아남다") == .wrong)
        for bad in ["빈칸이 없다.", "**수도**", "**수도**와 수도", "**하나** **둘**", "**** 뭐"] { #expect(!PracticeSentence(ko: bad, en: "x").isUsable) }
        #expect(!PracticeSentence(ko: "**수도**가 크다.", en: "").isUsable)
    }

    @Test func aScenesTurnComesOnceItsWordsAreMet() {
        var l = library(6)
        l.addScenes([scene(["단어0", "단어1"], id: "a"), scene(["단어1", "단어2"], id: "b")], on: sunday, calendar: calendar)
        #expect(l.nextScene() == nil && l.nextScene(meeting: ["단어0"]) == nil && l.nextScene(meeting: ["단어0", "단어1"])?.id == "a")
        l.introduce("단어0", on: sunday); l.introduce("단어1", on: sunday)
        l.finishScene("a", on: sunday, storyID: 1)
        l.finishScene("a", on: sunday, storyID: 2)
        #expect(l.nextScene() == nil && l.stories.count == 1 && l.stories[0].korean == "민지: 이 **단어0**를 봐.\n민지: 이 **단어1**를 봐.")
        l.remove("단어2") // a deleted word doesn't block its scene
        #expect(l.nextScene()?.id == "b")
        l.addScenes([], on: "2027-01-04", calendar: calendar) // next week: the finished one goes, the other stays
        #expect(l.scenes.map(\.id) == ["b"])
    }

    @Test func groupsForTheWeek() {
        var l = library(14)
        #expect(l.scenesToWrite(on: sunday, calendar: calendar).isEmpty) // nothing met yet
        #expect(l.scenesToWrite(meeting: ["단어0", "단어1"], on: sunday, calendar: calendar).map(\.count) == [2, 2, 2, 2, 2])
        for w in l.waiting.prefix(10) { l.introduce(w.ko, on: sunday) }
        let groups = l.scenesToWrite(on: sunday, calendar: calendar)
        #expect(groups.map(\.count) == [4, 3, 3])
        l.addScenes(groups.map { scene($0.map(\.ko), id: $0[0].ko) }, on: sunday, calendar: calendar)
        #expect(l.scenesToWrite(on: sunday, calendar: calendar).isEmpty)
    }

    @Test func sentencesTakeTurns() throws {
        var l = library(1)
        let a = PracticeSentence(ko: "**가** 나", en: "a"), b = PracticeSentence(ko: "**다** 라", en: "b")
        #expect(l.words["단어0"]?.needsSentences == true)
        l.setSentences("단어0", [a, .init(ko: "없음", en: "x"), b])
        l.useSentence("단어0", a)
        #expect(l.words["단어0"]?.sentences == [b, a] && l.words["단어0"]?.needsSentences == false)
        l.useSentence("단어0", b)
        #expect(l.words["단어0"]?.needsSentences == true)
        l.addScenes([scene(["단어0"])], on: sunday, calendar: calendar)
        #expect(Library(restoring: try Backup(data: l.encoded())) == l)
        l.edit("단어0", ko: "새말", en: "new")
        #expect(l.words["새말"]?.sentences == nil)
    }

    @Test func aMissedSentenceBringsTheWordBackTomorrow() {
        var l = library(2)
        l.rate("단어0", .good, on: sunday, calendar: calendar)
        l.bringBack("단어0", on: sunday, calendar: calendar)
        l.bringBack("단어1", on: sunday, calendar: calendar)
        #expect(l.words["단어0"]?.nextReview == "2026-12-28" && l.words["단어0"]?.level == 1 && l.words["단어1"]?.isWaiting == true)
    }
}

@Suite struct DSiTests {
    private let noon = 1_798_329_600 + 43_200 // 2026-12-27 by the DSi's clock
    private func at(_ days: Int, _ rest: String) -> String { "\(noon + days * 86_400)\t\(rest)\n" }

    @Test func answersCountOnTheDayTheyWereGiven() {
        var l = library(4)
        l.rate("단어0", .good, on: "2026-12-24", calendar: calendar) // due on the 27th
        var same = l
        let log = at(0, "단어1\tmeet\t-") + at(0, "단어0\tsee\tknew") + at(0, "단어1\tsee\tforgot") + at(0, "단어1\tsee\tknew") + at(0, "단어1\twrite\tmissed") + at(0, "-\tdone\t-")
        #expect(l.readDSi(log: log, on: "2026-12-30", calendar: calendar) == .init(words: 2))
        same.rate("단어0", .good, on: sunday, calendar: calendar)
        same.rate("단어1", .hard, on: sunday, calendar: calendar)
        #expect(l.words == same.words && l.sessions == 1 && l.lastDate == sunday)
    }

    @Test func aLogIsReadOnlyOnce() {
        var l = library(3)
        let first = at(0, "단어0\tsee\tforgot"), both = first + at(1, "단어0\tsee\tforgot")
        _ = l.readDSi(log: first, on: sunday, calendar: calendar)
        let once = l
        #expect(l.readDSi(log: first, on: sunday, calendar: calendar) == .init() && l == once)
        #expect(l.readDSi(log: both + "17983", on: "2026-12-28", calendar: calendar).words == 1)
        #expect(l.words["단어0"]?.hardCount == 2 && l.dsi?.lines == 2)
        let twice = l
        _ = l.readDSi(log: first, on: "2026-12-28", calendar: calendar) // an older copy
        #expect(l == twice)
        _ = l.readDSi(log: at(2, "단어1\tsee\tknew"), on: "2026-12-29", calendar: calendar) // started over
        #expect(l.words["단어1"]?.isWaiting == false && l.dsi?.lines == 1)
    }

    @Test func aWordReviewedOnBothIsNotPushedTwice() {
        var l = library(1)
        l.rate("단어0", .good, on: "2026-12-24", calendar: calendar)
        l.rate("단어0", .good, on: "2026-12-28", calendar: calendar)
        let before = l.words
        _ = l.readDSi(log: at(0, "단어0\tsee\tknew"), on: "2026-12-28", calendar: calendar)
        #expect(l.words == before)
    }

    @Test func oddLogs() {
        var l = library(1)
        #expect(l.readDSi(log: "", on: sunday, calendar: calendar) == .init())
        #expect(l.readDSi(log: "x\n\n" + at(0, "없다\tsee\tknew") + at(9, "단어0\tsee\tknew"), on: sunday, calendar: calendar) == .init(words: 1, unknown: 1))
        #expect(l.words["단어0"]?.introduced == sunday) // its clock was ahead
    }

    @Test func streakIncludesDaysOnTheDSi() {
        var l = library(1)
        l.finishSession(on: "2026-12-28", calendar: calendar)
        _ = l.readDSi(log: at(0, "-\tdone\t-") + at(0, "-\tdone\t-"), on: "2026-12-28", calendar: calendar)
        #expect(l.streak == 2 && l.lastDate == "2026-12-28" && l.sessions == 3)
    }

    @Test func storyAndCooking() throws {
        var l = library(2)
        l.rate("단어0", .good, on: sunday, calendar: calendar)
        let scene = try #require(Scene(title: "A  title", lines: [.init(speaker: "영호", ko: "**단어0**이다", en: "It is", words: ["단어0"])], allowed: ["단어0"], week: sunday, id: "S"))
        l.addScenes([scene], on: sunday, calendar: calendar)
        l.guessed = ["학교"]
        #expect(l.dsiStory() == "#story\t1\nguessed\t학교\nscene\tS\t0\tA title\nline\t영호\t**단어0**이다\tIt is\t단어0\n#end\t3\n")
        let log = at(0, "S\theard\t-") + at(0, "장남\tcook\tmissed") + at(0, "공부\tcook\tright")
        #expect(l.readDSi(log: log, on: sunday, calendar: calendar) == .init()) // neither counts as a review
        #expect(l.scenes[0].done == sunday && l.stories.count == 1 && l.guessed == ["학교", "공부"])
        #expect(l.dsiStory().contains("scene\tS\t1"))
        l.finishScene("S", on: sunday, storyID: 1)
        #expect(l.stories.count == 1)
    }

    @Test func wordsFile() throws {
        var l = library(3, limit: 7)
        l.setHook("단어1", "a hook")
        l.rate("단어2", .good, on: sunday, calendar: calendar)
        l.moveToFront("단어1")
        _ = l.readDSi(log: at(0, "단어2\tpractice\tknew"), on: sunday, calendar: calendar)
        let file = l.dsiWords(made: Date(timeIntervalSince1970: 5), calendar: calendar).split(separator: "\n").map(String.init)
        #expect(file == ["#stall\t1\t7\t0\t0\t0\t-\t0\t5\t1\t\(noon)",
                         "단어1\tword 1\ta hook\t0\t0\t-\t2026-12-27\t-\t1", "단어0\tword 0\t\t0\t0\t-\t2026-12-27\t-\t2",
                         "단어2\tword 2\t\t1\t0\t2026-12-30\t2026-12-27\t2026-12-27\t3", "#end\t3"])
        #expect(Library(restoring: try Backup(data: l.encoded())) == l)
    }
}
