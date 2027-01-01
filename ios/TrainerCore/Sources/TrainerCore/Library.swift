import Foundation

public struct Story: Codable, Identifiable, Equatable, Sendable {
    public struct Sentence: Codable, Equatable, Sendable {
        public var ko: String
        public var en: String
        public var sentence: String
        public init(ko: String, en: String, sentence: String) { self.ko = ko; self.en = en; self.sentence = sentence }
    }
    public var id: Double
    public var date: Day
    public var title: String?
    /// Practiced words are marked **like this**.
    public var korean: String
    public var english: String
    public var words: [Sentence]?

    public init(id: Double, date: Day, title: String? = nil, korean: String, english: String, words: [Sentence]) {
        self.id = id; self.date = date; self.title = title; self.korean = korean; self.english = english; self.words = words
    }
}

/// Every word and its progress, and the rules on how many are taken on.
public struct Library: Equatable, Sendable {
    public static let weeklyRange = 1...12
    /// After a break, reviews come back in portions, not all at once.
    public static let reviewsPerDay = 20

    public internal(set) var words: [String: Word] = [:]
    public var stories: [Story] = []
    public internal(set) var sessions = 0
    public internal(set) var streak = 0
    public internal(set) var lastDate: Day?
    public var weeklyLimit = 10 { didSet { weeklyLimit = min(max(weeklyLimit, Self.weeklyRange.lowerBound), Self.weeklyRange.upperBound) } }

    public internal(set) var scenes: [Scene] = []
    public internal(set) var grammar = GrammarProgress()
    /// Wrong answers, the oldest first.
    public internal(set) var misses: [Miss] = []
    /// Words worked out from their Hanja, so they aren't asked again.
    public var guessed: Set<String> = []
    /// What has been read of the DSi's log.
    public internal(set) var dsi: LogPosition?

    public init() {}

    // MARK: Lists

    /// Words not started yet, in the order they'll come.
    public var waiting: [Word] {
        words.values.filter(\.isWaiting).sorted { ($0.order ?? 0, $0.added, $0.ko) < ($1.order ?? 0, $1.added, $1.ko) }
    }
    /// Words in review, soonest first.
    public var learning: [Word] {
        words.values.filter { !$0.isWaiting }.sorted { ($0.nextReview ?? "", $0.ko) < ($1.nextReview ?? "", $1.ko) }
    }
    public func due(on day: Day) -> [Word] {
        learning.filter { ($0.nextReview ?? "") <= day }
    }

    // MARK: Pace

    public func introducedThisWeek(on day: Day, calendar: Calendar = .current) -> Int {
        let start = Days.weekStart(of: day, calendar: calendar)
        return words.values.count { ($0.introduced ?? "") >= start }
    }
    public func leftThisWeek(on day: Day, calendar: Calendar = .current) -> Int {
        max(weeklyLimit - introducedThisWeek(on: day, calendar: calendar), 0)
    }
    /// A week's words spread over five days, which leaves two to miss.
    public var newPerDay: Int { (weeklyLimit + 4) / 5 }

    public struct Plan: Equatable, Sendable {
        public var reviews: [Word]
        public var new: [Word]
        public var isEmpty: Bool { reviews.isEmpty && new.isEmpty }
        public var count: Int { reviews.count + new.count }
        public init(reviews: [Word], new: [Word]) { self.reviews = reviews; self.new = new }
    }

    /// Today's words: what's due, and a few new ones if the day and the week have room.
    public func plan(on day: Day, calendar: Calendar = .current) -> Plan {
        let today = words.values.count { $0.introduced == day }
        let room = min(max(newPerDay - today, 0), leftThisWeek(on: day, calendar: calendar))
        return Plan(reviews: Array(due(on: day).prefix(Self.reviewsPerDay)), new: Array(waiting.prefix(room)))
    }

    /// Another day's worth, still inside the week's limit.
    public func extra(on day: Day, calendar: Calendar = .current) -> Plan {
        Plan(reviews: [], new: Array(waiting.prefix(min(newPerDay, leftThisWeek(on: day, calendar: calendar)))))
    }

    // MARK: Changes

    /// Adds to the end of the waiting line. False if the word is already here.
    @discardableResult
    public mutating func add(_ ko: String, _ en: String, on day: Day) -> Bool {
        let ko = Self.clean(ko), en = Self.clean(en)
        guard !ko.isEmpty, !en.isEmpty, words[ko] == nil else { return false }
        words[ko] = Word(ko: ko, en: en, added: day, order: (words.values.compactMap(\.order).max() ?? 0) + 1)
        return true
    }

    public mutating func remove(_ ko: String) {
        words[ko] = nil
        misses.removeAll { $0.isWord && $0.id == ko }
    }

    /// Fixes a typo without losing progress. False if the new spelling is another word's.
    @discardableResult
    public mutating func edit(_ old: String, ko: String, en: String) -> Bool {
        let ko = Self.clean(ko), en = Self.clean(en)
        guard var word = words[old], !ko.isEmpty, !en.isEmpty, ko == old || words[ko] == nil else { return false }
        if ko != old { (word.collocations, word.sentences, word.sentencesUsed) = (nil, nil, nil) }
        word.ko = ko; word.en = en
        words[old] = nil
        words[ko] = word
        for i in misses.indices where misses[i].isWord && misses[i].id == old { misses[i].id = ko }
        return true
    }

    /// An empty hook removes it.
    public mutating func setHook(_ ko: String, _ hook: String) {
        let hook = Self.clean(hook)
        words[ko]?.hook = hook.isEmpty ? nil : hook
    }

    /// Next in line.
    public mutating func moveToFront(_ ko: String) {
        let first = waiting.first?.order ?? 0
        words[ko]?.order = first - 1
    }

    /// The word joins the reviews and counts toward the week.
    public mutating func introduce(_ ko: String, on day: Day) {
        guard words[ko]?.isWaiting == true else { return }
        words[ko]?.introduced = day
        words[ko]?.nextReview = day
    }

    public mutating func rate(_ ko: String, _ rating: Rating, on day: Day, calendar: Calendar = .current) {
        guard var word = words[ko] else { return }
        let isReturning = word.isWaiting && word.wasStudied
        if word.isWaiting { word.introduced = day }
        Schedule.rate(&word, rating, on: day, isReturning: isReturning, calendar: calendar)
        words[ko] = word
        if rating == .hard { log(Miss(day: day, kind: .meaning, id: ko)) }
    }

    /// Practice ahead of time. Knowing a word early says little, so its review stays put; a forgotten one comes back tomorrow.
    /// A word that's due anyway is rated as usual.
    public mutating func practice(_ ko: String, _ rating: Rating, on day: Day, calendar: Calendar = .current) {
        guard let word = words[ko], !word.isWaiting else { return }
        let next = word.nextReview ?? "", tomorrow = Days.adding(1, to: day, calendar: calendar)
        if next <= day || (rating == .hard && next > tomorrow) { rate(ko, rating, on: day, calendar: calendar) }
        else if rating == .hard { log(Miss(day: day, kind: .meaning, id: ko)) }
    }

    public mutating func finishSession(on day: Day, calendar: Calendar = .current) {
        sessions += 1
        guard let last = lastDate, day <= last else {
            streak = lastDate == Days.adding(-1, to: day, calendar: calendar) ? streak + 1 : 1
            lastDate = day
            return
        }
        // Heard of later, from the DSi: the day before the streak makes it longer
        if day == Days.adding(-streak, to: last, calendar: calendar) { streak += 1 }
    }

    public static func clean(_ s: String) -> String {
        s.precomposedStringWithCanonicalMapping.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    // MARK: Merging a file

    public struct ImportResult: Equatable, Sendable {
        public var added = 0, skipped = 0, unreadable = 0, stories = 0, paced = 0
    }

    /// Adds what's missing and never overwrites progress made here. Words from the web app that are long overdue wait
    /// their turn, so a year's pile doesn't land in one day; they keep their level.
    public mutating func merge(_ file: Backup, on day: Day, calendar: Calendar = .current) -> ImportResult {
        var result = ImportResult(unreadable: file.unreadable)
        let wasEmpty = words.isEmpty
        let recent = Days.adding(-14, to: day, calendar: calendar)
        let last = words.values.compactMap(\.order).max() ?? 0
        let incoming = file.words.sorted { ($0.order ?? 0, $0.added, $0.ko) < ($1.order ?? 0, $1.added, $1.ko) }
        for (i, original) in incoming.enumerated() {
            var word = original
            word.ko = Self.clean(word.ko); word.en = Self.clean(word.en)
            guard !word.ko.isEmpty, words[word.ko] == nil else { result.skipped += 1; continue }
            if word.isWaiting, word.wasStudied {
                if !file.isNative, let next = word.nextReview, next >= recent { word.introduced = word.added }
                else if !file.isNative { result.paced += 1 }
            }
            word.order = last + Double(i + 1)
            words[word.ko] = word
            result.added += 1
        }
        let known = Set(stories.map(\.id))
        let new = file.stories.filter { !known.contains($0.id) }
        stories = (stories + new).sorted { $0.id > $1.id }
        result.stories = new.count
        guessed.formUnion(file.guessed)
        let current = Set(scenes.map(\.id))
        scenes += file.scenes.filter { !current.contains($0.id) }
        // Whichever is further along; sentences are only ever added
        if let other = file.grammar {
            let mine = grammar.drills
            if wasEmpty || other.step > grammar.step { grammar = other; grammar.drills = mine }
            addDrills(other.drills)
        }
        let missed = file.misses.filter { !misses.contains($0) }
        if !missed.isEmpty { misses = Array((misses + missed).sorted { $0.day < $1.day }.suffix(Self.missLimit)) }
        sessions = max(sessions, file.sessions)
        if (file.lastDate ?? "") > (lastDate ?? "") { lastDate = file.lastDate; streak = file.streak }
        if wasEmpty, let limit = file.weeklyLimit { weeklyLimit = limit; dsi = file.dsi }
        return result
    }
}
