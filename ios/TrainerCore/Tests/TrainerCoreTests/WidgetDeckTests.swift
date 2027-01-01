import Foundation
import Testing
@testable import TrainerCore

private let calendar: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "America/Los_Angeles")!
    return c
}()
private let noon = Days.date(of: "2027-01-01", calendar: calendar)!.addingTimeInterval(12.5 * 3600)
private func deck(_ count: Int) -> WidgetDeck { WidgetDeck(cards: (0..<count).map { .init(ko: "단어\($0)", en: "word", next: "2099-01-01") }) }
private func slots(_ count: Int, from date: Date = noon) -> [WidgetDeck.Slot] {
    WidgetDeck.starts(after: date, count: count, calendar: calendar).map { .init(at: $0, calendar: calendar) }
}

@Suite struct WidgetDeckTests {
    @Test func wordsDueThatDayStayAway() {
        var d = deck(2)
        d.cards[0].next = "2027-01-02"
        d.cards[1].next = "2027-01-01"
        #expect(d.card(in: .init(at: noon, calendar: calendar))?.ko == "단어0")
        #expect(d.card(in: .init(at: noon.addingTimeInterval(86400), calendar: calendar)) == nil)
        #expect(WidgetDeck().card(in: .init(at: noon, calendar: calendar)) == nil)
    }

    @Test func aWordStaysForItsSlotAndDoesNotRepeatSoon() {
        let d = deck(12), start = Days.date(of: "2027-01-05", calendar: calendar)!
        let day = (0..<12).map { d.card(in: .init(at: start.addingTimeInterval(Double($0) * 7200), calendar: calendar))!.ko }
        for i in day.indices { #expect(!day[max(0, i - 3)..<i].contains(day[i])) }
        #expect(d.card(in: .init(at: start.addingTimeInterval(7199), calendar: calendar))?.ko == day[0])
    }

    @Test func aDeckOfOneOrTwoStillWorks() {
        #expect(slots(12).allSatisfy { deck(1).card(in: $0)?.ko == "단어0" })
        #expect(Set(slots(12).compactMap { deck(2).card(in: $0)?.ko }).count == 2)
    }

    @Test func missedWordsComeUpMoreAndNoneIsForgotten() {
        var d = deck(30)
        d.cards[7].misses = 3
        var counts: [String: Int] = [:]
        for s in slots(12 * 60) { counts[d.card(in: s)!.ko, default: 0] += 1 }
        let others = counts.filter { $0.key != "단어7" }.values
        #expect(others.count == 29)
        #expect(counts["단어7"]! > others.max()! * 2)
    }

    @Test func slotsBeginOnEvenHoursAlsoWhenTheClocksChange() {
        let starts = WidgetDeck.starts(after: noon, count: 3, calendar: calendar)
        #expect(starts.map { calendar.component(.hour, from: $0) } == [14, 16, 18])
        for night in ["2027-03-14", "2027-11-07"] {
            let all = slots(13, from: Days.date(of: night, calendar: calendar)!.addingTimeInterval(-60)).map(\.id)
            #expect(Set(all).count == 13)
        }
    }

    @Test func onlyStartedWordsAreCopied() {
        var l = Library()
        l.add("급식", "school meal", on: "2027-01-01"); l.add("수도", "capital", on: "2027-01-01")
        l.setHook("급식", "gulp"); l.rate("급식", .hard, on: "2027-01-01", calendar: calendar)
        #expect(WidgetDeck(l).cards == [.init(ko: "급식", en: "school meal", hook: "gulp", misses: 1, next: "2027-01-02")])
    }

    @Test func theStoreKeepsWordsAndWhatIsShown() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = WidgetStore(folder: folder), now = WidgetDeck.Slot(at: noon, calendar: calendar)
        let later = WidgetDeck.Slot(at: noon.addingTimeInterval(7200), calendar: calendar)
        #expect(store.load() == WidgetDeck() && store.current(in: now, of: store.load()) == nil)
        try store.move(by: 1, in: now) // nothing to move to
        let d = deck(5), round = d.round(in: now).map(\.ko)
        try store.save(d)
        #expect(Set(round).count == 5 && round[0] == d.card(in: now)?.ko)
        func up(_ slot: WidgetDeck.Slot) -> WidgetStore.Current? { store.current(in: slot, of: store.load()) }
        #expect(up(now)?.card.ko == round[0] && up(now)?.isShown == false && up(now)?.hasOthers == true)

        try store.show(round[0], in: now)
        #expect(up(now)?.card.ko == round[0] && up(now)?.isShown == true)
        #expect(up(later)?.isShown == false)
        // Forward through all of them and around, each one hidden
        for i in 1...5 {
            try store.move(by: 1, in: now)
            #expect(up(now)?.card.ko == round[i % 5] && up(now)?.isShown == false)
        }
        try store.move(by: -1, in: now)
        #expect(up(now)?.card.ko == round[4] && up(now)?.isBack == true)
        // The next slot starts with its own word, and a word that's gone isn't shown
        #expect(up(later)?.card.ko == d.card(in: later)?.ko)
        try store.save(WidgetDeck(cards: d.cards.filter { $0.ko != round[4] }))
        #expect(up(now) != nil && up(now)?.card.ko != round[4])
        try store.save(deck(1))
        #expect(up(now)?.hasOthers == false)
    }

    @Test func linksCarryAnyWord() {
        for ko in ["급식", "눈치 보다", "a&b=c?"] { #expect(WordLink.url(to: ko).flatMap(WordLink.word) == ko) }
        #expect(WordLink.word(in: URL(string: "https://word?ko=x")!) == nil)
    }
}
