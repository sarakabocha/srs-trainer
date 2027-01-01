import Foundation
import Testing
@testable import TrainerCore

struct MissTests {
    private let today = "2026-12-31"

    private func library() -> Library {
        var l = Library()
        for ko in ["가다", "사과", "바다"] { _ = l.add(ko, "x", on: "2026-12-01"); l.introduce(ko, on: "2026-12-01") }
        return l
    }
    private func drill(_ verb: String, _ ko: String) throws -> Drill { try #require(Drill(Pattern.all[1], verb: verb, situation: "s", ko: ko, en: "e")) }

    @Test func forgottenWordsAreKept() {
        var l = library()
        l.rate("가다", .hard, on: "2026-12-30")
        l.rate("사과", .good, on: "2026-12-30")
        l.practice("가다", .hard, on: "2026-12-30") // back tomorrow anyway, but still a miss
        #expect(l.misses.count == 2)
        #expect(l.troubleWords(on: today).map(\.word.ko) == ["가다"])
        #expect(l.troubleWords(on: today)[0].count == 2 && l.troubleWords(on: today)[0].last == "2026-12-30")
    }

    @Test func mostMissedFirstWithoutRepeats() {
        var l = library()
        l.log(Miss(day: "2026-12-29", kind: .say, id: "바다", typed: "바디", answer: "바다"))
        l.log(Miss(day: "2026-12-30", kind: .say, id: "사과", typed: " 사 ", answer: "사과"))
        l.log(Miss(day: "2026-12-31", kind: .say, id: "사과", typed: "사", answer: "사과"))
        l.log(Miss(day: "2026-12-31", kind: .say, id: "사과", typed: "", answer: "사과"))
        let words = l.troubleWords(on: today)
        #expect(words.map(\.id) == ["사과", "바다"] && words[0].count == 3 && words[0].wrong.map(\.typed) == ["사"])
    }

    @Test func oldMissesFade() {
        var l = library()
        l.log(Miss(day: "2026-11-30", kind: .say, id: "사과"))
        #expect(l.troubleWords(on: today).isEmpty)
        l.log(Miss(day: "2026-12-01", kind: .say, id: "사과"))
        #expect(l.troubleWords(on: today).count == 1)
    }

    @Test func wordsTakeTheirMissesAlong() {
        var l = library()
        l.log(Miss(day: today, kind: .say, id: "사과"))
        l.log(Miss(day: today, kind: .say, id: "바다"))
        l.edit("사과", ko: "사과나무", en: "x")
        l.remove("바다")
        #expect(l.misses.map(\.id) == ["사과나무"])
    }

    @Test func savedAndMerged() throws {
        var l = library()
        l.log(Miss(day: today, kind: .say, id: "사과", typed: "사", answer: "사과"))
        let file = try Backup(data: l.encoded())
        #expect(Library(restoring: file) == l && file.unreadable == 0)
        var other = library()
        other.log(Miss(day: "2026-12-01", kind: .say, id: "바다"))
        _ = other.merge(file, on: today)
        _ = other.merge(file, on: today)
        #expect(other.misses.map(\.id) == ["바다", "사과"])
        // A file from before misses were kept
        var json = try #require(JSONSerialization.jsonObject(with: l.encoded()) as? [String: Any])
        json["misses"] = nil
        #expect(try Backup(data: JSONSerialization.data(withJSONObject: json)).misses.isEmpty)
    }

    @Test func onlySoMany() {
        var l = library()
        for i in 0..<(Library.missLimit + 5) { l.log(Miss(day: today, kind: .say, id: "\(i)")) }
        #expect(l.misses.count == Library.missLimit && l.misses.first?.id == "5")
    }

    @Test func grammarByReason() throws {
        let pattern = Pattern.all[1]
        var l = library()
        func make(_ verb: String) throws -> Drill {
            let form = try #require(pattern.base(verb)?.form(pattern.endings[0]))
            return try drill(verb, "어제 **\(form)\(pattern.tails[0])** 늦었어.")
        }
        let eat = try make("먹다"), listen = try make("듣다"), go = try make("가다")
        l.addDrills([eat, listen, go])
        l.finishDrill(eat.id, missed: true, on: "2026-12-30") // as before misses were kept
        l.finishDrill(listen.id, missed: true, on: "2026-12-30")
        l.log(Miss(day: "2026-12-30", kind: .form, id: listen.id, typed: "틀려", answer: listen.answer(.form)))
        l.log(Miss(day: "2026-12-31", kind: .form, id: listen.id))
        l.finishDrill(go.id, missed: false, on: "2026-12-30")
        var groups = l.troubleGrammar(on: today)
        #expect(groups.flatMap(\.items).count == 2 && groups.flatMap(\.items).allSatisfy { !$0.isFixed })
        #expect(groups.flatMap(\.items).first { $0.id == listen.id }?.count == 2)
        l.finishDrill(listen.id, missed: false, on: today)
        groups = l.troubleGrammar(on: today)
        #expect(groups.flatMap(\.items).first { $0.id == listen.id }?.isFixed == true)
        l.finishDrill(eat.id, missed: false, on: today)
        #expect(l.troubleGrammar(on: today).flatMap(\.items).map(\.id) == [listen.id])
    }

    @Test func verbsThatFollowOneRuleComeTogether() throws {
        var l = library()
        let cham = Pattern.all[0]
        let listen = try #require(Drill(cham, verb: "듣다", situation: "s", ko: "노래를 **들으려던 참이었어**.", en: "e"))
        let walk = try #require(Drill(cham, verb: "걷다", situation: "s", ko: "지금 **걸으려던 참이었어**.", en: "e"))
        l.addDrills([listen, walk])
        for id in [listen.id, walk.id] { l.finishDrill(id, missed: true, on: "2026-12-30") }
        let groups = l.troubleGrammar(on: today)
        #expect(groups.map(\.title) == ["ㄷ becomes ㄹ before a vowel"] && groups[0].count == 2)
    }

    @Test func whatWentWrong() throws {
        let pattern = Pattern.all[0]
        let d = try #require(Drill(pattern, verb: "연락하다", situation: "s", ko: pattern.ko, en: "e"))
        func reason(_ kind: Miss.Kind, _ typed: String?) -> String { d.reason(Miss(day: today, kind: kind, id: d.id, typed: typed)) }
        let rule = String(d.rule.dropLast())
        #expect(reason(.form, "x") == rule && reason(.build, nil) == rule)
        #expect(reason(.build, d.pieces.reversed().joined(separator: " ")) == "Putting a sentence in order")
        let decoy = try #require(d.decoy)
        #expect(reason(.build, "막 " + decoy) == rule)
    }
}
