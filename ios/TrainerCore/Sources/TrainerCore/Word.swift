import Foundation

public enum Rating: String, Codable, Sendable, CaseIterable { case good, ok, hard }

/// Three words that go with a word and one that doesn't. Only the web app uses these; they're kept for its files.
public struct Collocations: Codable, Equatable, Sendable {
    public struct Option: Codable, Hashable, Sendable {
        public var ko: String
        public var en: String
        public init(ko: String, en: String) { self.ko = ko; self.en = en }
    }
    public var ko: String
    public var wrong: Option
    public var options: [Option]

    public init(ko: String, wrong: Option, options: [Option]) { self.ko = ko; self.wrong = wrong; self.options = options }
}

public struct Word: Codable, Identifiable, Equatable, Sendable {
    public var ko: String
    public var en: String
    public var level: Int
    public var hardCount: Int
    public var nextReview: Day?
    public var added: Day
    public var theme: String?
    public var collocations: Collocations?
    /// The day it joined the reviews. Nil while it waits its turn; the web app has no such field.
    public var introduced: Day?
    /// Place in the waiting line, lowest first.
    public var order: Double?

    /// What it reminds you of, in your own words.
    public var hook: String?

    /// The next one to practice comes first.
    public var sentences: [PracticeSentence]?
    public var sentencesUsed: Int?
    /// Every sentence has had its turn, or there are none.
    public var needsSentences: Bool { (sentences?.count ?? 0) <= (sentencesUsed ?? 0) }

    public var id: String { ko }
    public var isWaiting: Bool { introduced == nil }
    /// Reviewed at some point, perhaps long ago in the web app.
    public var wasStudied: Bool { level > 0 || hardCount > 0 || (nextReview ?? "") > added }

    /// Missed often enough that a hook is worth asking for.
    public var needsHook: Bool { hook == nil && hardCount >= 2 }

    public init(ko: String, en: String, added: Day, order: Double? = nil) {
        self.ko = ko; self.en = en; self.added = added; self.order = order
        level = 0; hardCount = 0
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        ko = try c.decode(String.self, forKey: .ko)
        en = try c.decode(String.self, forKey: .en)
        level = min(max(try c.decodeIfPresent(Int.self, forKey: .level) ?? 0, 0), Schedule.topLevel)
        hardCount = max(try c.decodeIfPresent(Int.self, forKey: .hardCount) ?? 0, 0)
        nextReview = try c.decodeIfPresent(Day.self, forKey: .nextReview)
        added = try c.decodeIfPresent(Day.self, forKey: .added) ?? nextReview ?? "2000-01-01"
        theme = try c.decodeIfPresent(String.self, forKey: .theme)
        collocations = try? c.decodeIfPresent(Collocations.self, forKey: .collocations)
        introduced = try c.decodeIfPresent(Day.self, forKey: .introduced)
        order = try c.decodeIfPresent(Double.self, forKey: .order)
        hook = try c.decodeIfPresent(String.self, forKey: .hook)
        sentences = try? c.decodeIfPresent([PracticeSentence].self, forKey: .sentences)
        sentencesUsed = try? c.decodeIfPresent(Int.self, forKey: .sentencesUsed)
    }
}

public enum Schedule {
    /// Days until the next review, by the level a word has after its rating. The web app stopped at 30 days, which
    /// would bring every word back monthly for good; known words now keep moving further away.
    static let good = [1, 3, 7, 14, 30, 60, 120, 240]
    static let ok = [1, 2, 4, 10, 15, 30, 45, 60]
    public static let topLevel = good.count - 1

    /// `isReturning`: a word learned long ago and coming back in. If it's gone, it starts over.
    public static func rate(_ word: inout Word, _ rating: Rating, on day: Day, isReturning: Bool = false, calendar: Calendar = .current) {
        let days: Int
        switch rating {
        case .good:
            word.level = min(word.level + 1, topLevel)
            word.hardCount = max(word.hardCount - 1, 0)
            days = good[word.level]
        case .ok:
            days = ok[word.level]
        case .hard:
            word.level = isReturning ? 0 : max(word.level - 1, 0)
            word.hardCount += 1
            days = 1
        }
        word.nextReview = Days.adding(days, to: day, calendar: calendar)
    }
}

public enum Answer {
    /// Spacing and punctuation don't count.
    public static func matches(_ typed: String, _ expected: String) -> Bool { key(typed) == key(expected) && !key(typed).isEmpty }
    static func key(_ s: String) -> String {
        String(s.lowercased().precomposedStringWithCanonicalMapping.filter { !$0.isWhitespace && !".,!?~…".contains($0) })
    }
}
