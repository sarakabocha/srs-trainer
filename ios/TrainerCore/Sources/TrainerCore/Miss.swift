import Foundation

/// One wrong or missing answer.
public struct Miss: Codable, Equatable, Sendable {
    /// Where it happened: remembering the meaning, saying the word, using it in a sentence or scene, or a grammar sentence.
    public enum Kind: String, Codable, Sendable { case meaning, say, sentence, form, build }

    public var day: Day
    public var kind: Kind
    /// The word, or the id of the grammar sentence.
    public var id: String
    /// What was typed or chosen. Nil if the answer was asked for, or only spoken.
    public var typed: String?
    /// What it should have been.
    public var answer: String?

    public init(day: Day, kind: Kind, id: String, typed: String? = nil, answer: String? = nil) {
        self.day = day; self.kind = kind; self.id = id; self.answer = answer
        let typed = typed.map { String(Library.clean($0).prefix(200)) } ?? ""
        self.typed = typed.isEmpty ? nil : typed
    }

    var isWord: Bool { [.meaning, .say, .sentence].contains(kind) }
}

/// A word that keeps going wrong.
public struct TroubleWord: Identifiable, Equatable, Sendable {
    public let word: Word
    public let count: Int
    public let last: Day?
    /// Wrong answers, the latest first, without repeats.
    public let wrong: [Miss]
    public var id: String { word.ko }
}

/// Grammar sentences that went wrong for the same reason.
public struct TroubleGroup: Identifiable, Equatable, Sendable {
    public struct Item: Identifiable, Equatable, Sendable {
        public let drill: Drill
        public let count: Int
        public let wrong: [Miss]
        /// It went well on a later day.
        public var isFixed: Bool { drill.missed == nil }
        public var id: String { drill.id }
    }
    /// The rule behind the form, or what else went wrong.
    public let title: String
    public let items: [Item]
    public var count: Int { items.reduce(0) { $0 + $1.count } }
    public var id: String { title }
}

extension Library {
    /// How long a miss counts as trouble.
    public static let troubleDays = 30
    /// The oldest go first.
    static let missLimit = 2000

    public mutating func log(_ miss: Miss) {
        misses.append(miss)
        if misses.count > Self.missLimit { misses.removeFirst(misses.count - Self.missLimit) }
    }

    private func recent(on day: Day, calendar: Calendar) -> [Miss] {
        let first = Days.adding(-Self.troubleDays, to: day, calendar: calendar)
        return misses.filter { $0.day >= first }
    }
    private static func wrong(_ misses: [Miss]) -> [Miss] {
        misses.reversed().reduce(into: []) { list, miss in
            if let typed = miss.typed, !list.contains(where: { $0.typed == typed && $0.answer == miss.answer }) { list.append(miss) }
        }
    }

    /// Words missed lately or still shaky, the most missed first. A word that's known again and again drops out.
    public func troubleWords(on day: Day, calendar: Calendar = .current) -> [TroubleWord] {
        let logged = Dictionary(grouping: recent(on: day, calendar: calendar).filter(\.isWord), by: \.id)
        return learning.compactMap { word in
            let misses = logged[word.ko] ?? [], count = max(misses.count, word.hardCount)
            return count == 0 ? nil : TroubleWord(word: word, count: count, last: misses.map(\.day).max(), wrong: Self.wrong(misses))
        }
        .sorted { ($1.count, $1.last ?? "", $0.word.ko) < ($0.count, $0.last ?? "", $1.word.ko) }
    }

    /// Grammar sentences missed lately or not yet put right, by what went wrong.
    public func troubleGrammar(on day: Day, calendar: Calendar = .current) -> [TroubleGroup] {
        let logged = Dictionary(grouping: recent(on: day, calendar: calendar).filter { !$0.isWord }, by: \.id)
        var groups: [String: [TroubleGroup.Item]] = [:]
        for drill in grammar.drills {
            var misses = logged[drill.id] ?? []
            // Missed before misses were kept
            if misses.isEmpty, let missed = drill.missed { misses = [Miss(day: missed, kind: .form, id: drill.id)] }
            for (title, some) in Dictionary(grouping: misses, by: drill.reason) {
                groups[title, default: []].append(.init(drill: drill, count: some.count, wrong: Self.wrong(some)))
            }
        }
        return groups.map { title, items in
            TroubleGroup(title: title, items: items.sorted { ($0.isFixed ? 1 : 0, -$0.count, $0.drill.plain) < ($1.isFixed ? 1 : 0, -$1.count, $1.drill.plain) })
        }
        .sorted { (-$0.count, $0.title) < (-$1.count, $1.title) }
    }
}

extension Drill {
    /// Why it went wrong: usually the rule for the form, unless the form itself was right.
    func reason(_ miss: Miss) -> String {
        // Without the verb's own name, so all that follow the rule come together
        let start = verb + ": ", text = rule.hasPrefix(start) ? String(rule.dropFirst(start.count)) : rule
        let rule = text.hasSuffix(".") ? String(text.dropLast()) : text
        // Built from the right pieces, only their order was wrong
        guard miss.kind == .build, let typed = miss.typed, let decoy else { return rule }
        return typed.split(separator: " ").contains { $0 == decoy } ? rule : "Putting a sentence in order"
    }
}
