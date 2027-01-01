import Foundation
import Testing
@testable import TrainerCore

struct InboxTests {
    @Test func bookmarkedWordsJoinTheLine() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let inbox = Inbox(folder: folder)
        #expect(inbox.items.isEmpty) // no folder yet

        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // As Korean Lookup writes them; its OutboxTests checks the same fields
        for (name, text) in [("b", #"{"ko":"눈치","en":"tact, sense","date":5}"#), ("a", #"{"ko":"무늬","en":"pattern","date":9}"#),
                             ("c", #"{"ko":"가다","en":"something else","date":7}"#), ("d", "broken")] {
            try Data(text.utf8).write(to: folder.appending(path: name + ".json"))
        }

        var l = Library()
        l.add("가다", "to go", on: "2027-01-01")
        let items = inbox.items
        #expect(items.map(\.ko) == ["눈치", "가다", "무늬"])
        #expect(items.map { l.add($0.ko, $0.en, on: "2027-01-02") } == [true, false, true])
        #expect(l.waiting.map(\.ko) == ["가다", "눈치", "무늬"])
        #expect(l.words["가다"]?.en == "to go" && l.words["눈치"]?.en == "tact, sense")

        inbox.remove(items)
        #expect(inbox.items.isEmpty)
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path) == ["d.json"])
    }
}
