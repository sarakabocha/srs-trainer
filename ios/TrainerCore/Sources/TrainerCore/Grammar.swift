import Foundation

/// One week's grammar, from the syllabus.
public struct Pattern: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let meaning: String
    /// When to use it, in a sentence.
    public let use: String
    /// One or two words that show how it attaches.
    public let models: [String]
    /// The pattern is marked **like this**.
    public let ko: String
    public let en: String
    /// What the week's story is about.
    public let situation: String
    public let lesson: Int
    public let link: URL
    public let endings: [Ending]
    /// What may follow the verb's form, with its space if it has one.
    public let tails: [String]
    public let takesAdjectives: Bool
    /// It follows a noun or number, not a verb.
    public let takesNouns: Bool
    /// Which words to write sentences with, where the usual mix of verbs doesn't suit it.
    public let wish: String?
    /// What to ask for. Some are only worth asking whole, others only in part.
    public let asks: Set<Drill.Kind>
    /// The tails differ in meaning, so another one is wrong.
    let isStrict: Bool
    /// How it shows in a text, with | between different ways, and the final consonant the block before that must have.
    let marker: String
    let final: Int?

    /// The verb with the pattern, as in the list of examples: 먹으려던 참이다.
    public func example(_ verb: String) -> String { (base(verb)?.form(endings[0]) ?? verb) + ending }
    func base(_ word: String) -> Base? { Base(word, noun: takesNouns) }
    /// Every way it can look on its first example.
    public var shapes: [String] { endings.flatMap { ending in tails.compactMap { tail in base(models[0])?.form(ending).map { $0 + tail } } } }
    private let ending: String

    init(_ id: String, _ title: String, _ meaning: String, use: String, models: [String], ko: String, en: String, situation: String, lesson: Int, link: String,
         endings: [Ending], tails: [String], ending: String, marker: String, final: Int? = nil, takesAdjectives: Bool = false,
         nouns: Bool = false, wish: String? = nil, asks: Set<Drill.Kind> = [.form, .whole, .build], strict: Bool = false) {
        self.id = id; self.title = title; self.meaning = meaning; self.use = use; self.models = models; self.ko = ko; self.en = en
        self.situation = situation; self.lesson = lesson; self.link = URL(string: "https://www.howtostudykorean.com/" + link)!
        self.endings = endings; self.tails = tails; self.ending = ending; self.marker = marker; self.final = final; self.takesAdjectives = takesAdjectives
        (takesNouns, self.wish, self.asks, isStrict) = (nouns, wish, asks, strict)
    }

    /// Where the pattern is used in a text, with its verb: 전화하려던 참이었어.
    public func found(in text: String) -> String? {
        for marker in marker.split(separator: "|") { if let found = found(String(marker), in: text) { return found } }
        return nil
    }

    private func found(_ marker: String, in text: String) -> String? {
        var from = text.startIndex
        while let range = text.range(of: marker, range: from..<text.endIndex) {
            from = range.upperBound
            guard range.lowerBound > text.startIndex else { continue }
            let letter = text[text.index(before: range.lowerBound)], before = Syllable(letter)
            guard before != nil || (takesNouns && letter.isNumber), final == nil || before?.final == final else { continue }
            let start = text[..<range.lowerBound].lastIndex(where: \.isWhitespace).map(text.index(after:)) ?? text.startIndex
            let end = text[range.upperBound...].firstIndex { $0.isWhitespace || $0.isPunctuation } ?? text.endIndex
            return String(text[start..<end])
        }
        return nil
    }
}

extension Pattern {
    func accepts(_ base: Base) -> Bool {
        if case .verb(let verb) = base { return takesAdjectives || !verb.isAdjective }
        return true
    }
}

/// A sentence that uses the week's pattern.
public struct Drill: Codable, Identifiable, Equatable, Sendable {
    /// What's left out: the verb's form, the whole pattern, or everything, to be put together from pieces.
    public enum Kind: Equatable, Sendable { case form, whole, build }
    public enum Part: Equatable, Sendable { case text(String), blank }

    public let id: String
    public var pattern: String
    public var verb: String
    /// What's going on, in English.
    public var situation: String
    /// The verb with its pattern is marked **like this**.
    public var ko: String
    public var en: String
    /// The same words in other orders that are just as natural.
    public var orders: [String]
    public var used: Day?
    public var missed: Day?

    /// Nil unless the marked part is the verb conjugated by the rules, with the pattern after it.
    public init?(_ pattern: Pattern, verb: String, situation: String, ko: String, en: String, orders: [String] = [], id: String = UUID().uuidString) {
        let ko = Library.clean(ko), parts = Blanks.parts(of: ko), marked = parts.filter(\.isBlank)
        guard marked.count == 1, !situation.isEmpty, !en.isEmpty, let word = pattern.base(verb), pattern.accepts(word),
              pattern.endings.contains(where: { ending in word.form(ending).map { form in pattern.tails.contains { form + $0 == marked[0].text } } ?? false }) else { return nil }
        // Whatever follows the pattern directly could make it a different one
        if let after = parts.drop(while: { !$0.isBlank }).dropFirst().first?.text.first, !after.isWhitespace, !after.isPunctuation { return nil }
        if let before = parts.prefix(while: { !$0.isBlank }).last?.text.last, !before.isWhitespace, !before.isPunctuation { return nil }
        self.id = id; self.pattern = pattern.id; self.verb = word.ko; self.situation = Library.clean(situation); self.ko = ko; self.en = Blanks.plain(Library.clean(en))
        let words = Self.sorted(Blanks.plain(ko))
        self.orders = orders.map(Library.clean).filter { Self.sorted($0) == words }
    }

    private static func sorted(_ text: String) -> [String] { text.split(separator: " ").map { Answer.key(String($0)) }.filter { !$0.isEmpty }.sorted() }

    public var plain: String { Blanks.plain(ko) }
    private var base: Base? { grammar?.base(verb) }
    /// Those that attach alike have the same one.
    var sort: String? { base?.kind }
    /// How it's asked when any way will do.
    public var usual: Kind { grammar?.asks.contains(.form) == false ? .whole : .form }
    /// The verb with the whole pattern.
    public var whole: String { Blanks.parts(of: ko).first(where: \.isBlank)?.text ?? "" }
    private var grammar: Pattern? { Pattern.all.first { $0.id == pattern } }
    private var ending: Ending? {
        guard let grammar, let base else { return nil }
        return grammar.endings.first { ending in base.form(ending).map { form in grammar.tails.contains { form + $0 == whole } } ?? false }
    }

    /// What is asked for.
    public func answer(_ kind: Kind) -> String {
        switch kind {
        case .build: return plain
        case .whole: return whole
        case .form:
            let first = String(whole.prefix { $0 != " " })
            // 걷다 보니: the first word alone would be the dictionary form
            return first == verb ? whole : first
        }
    }

    public func parts(_ kind: Kind) -> [Part] {
        let all = Blanks.parts(of: ko), rest = String(whole.dropFirst(answer(kind).count))
        return all.flatMap { part -> [Part] in
            guard part.isBlank else { return [.text(part.text)] }
            return rest.isEmpty ? [.blank] : [.blank, .text(rest)]
        }
    }

    /// Any of the pattern's own endings will do, such as 참이었어요 for 참이었어. If they differ in meaning, only 요 may.
    public func isRight(_ typed: String, _ kind: Kind) -> Bool {
        if Answer.matches(typed, answer(kind)) { return true }
        guard kind != .build else { return orders.contains { Answer.matches(typed, $0) } }
        guard let grammar, let ending, let form = base?.form(ending) else { return false }
        func polite(_ text: String) -> String { text.hasSuffix("요") ? String(text.dropLast()) : text }
        return grammar.tails.filter { !grammar.isStrict || polite(form + $0) == polite(whole) }.contains { tail in
            Answer.matches(typed, form + tail) || (kind == .form && answer(.form) != whole && Answer.matches(typed, String((form + tail).prefix { $0 != " " })))
        }
    }

    public var rule: String { ending.flatMap { base?.rule(for: $0) } ?? "" }

    /// The words of the sentence, without punctuation.
    public var pieces: [String] {
        plain.split(separator: " ").map { $0.trimmingCharacters(in: .punctuationCharacters) }.filter { !$0.isEmpty }
    }
    /// A wrong form to leave over.
    public var decoy: String? {
        guard let ending, let base, let right = base.form(ending) else { return nil }
        let first = answer(.form).split(separator: " ").first.map(String.init) ?? ""
        let wrong = base.mistake(ending) + first.dropFirst(right.count)
        return pieces.contains(wrong) ? nil : wrong
    }
    /// Few enough pieces to fit under the card.
    public var canBuild: Bool { (3...5).contains(pieces.count) && decoy != nil }
}

/// How far the weekly grammar is, and its sentences.
public struct GrammarProgress: Codable, Equatable, Sendable {
    var step = 0
    /// The week this pattern began.
    var since: Day?
    var met: Day?
    /// A scene with this pattern is finished, so next week can bring another.
    var isDone = false
    var drills: [Drill] = []
}

extension Library {
    public static let drillsPerRound = 5
    /// Enough for six rounds without a repeat.
    public static let drillsPerPattern = 30

    public var pattern: Pattern { Pattern.all[min(max(grammar.step, 0), Pattern.all.count - 1)] }
    public var hasMetPattern: Bool { grammar.met != nil }
    public func drill(_ id: String) -> Drill? { grammar.drills.first { $0.id == id } }
    /// The sentences of the week's pattern.
    public var drills: [Drill] { drills(of: pattern) }
    public var unusedDrills: Int { unusedDrills(of: pattern) }
    public func drills(of pattern: Pattern) -> [Drill] { grammar.drills.filter { $0.pattern == pattern.id } }
    public func unusedDrills(of pattern: Pattern) -> Int { drills(of: pattern).count { $0.used == nil } }

    /// Where a pattern is in the plan. The current one is done once a scene with it is finished, and stays until the week is over.
    public enum Stage: Equatable, Sendable { case done, current, ahead }
    public func stage(of pattern: Pattern) -> Stage {
        let i = Pattern.all.firstIndex(of: pattern) ?? 0, now = Pattern.all.firstIndex(of: self.pattern) ?? 0
        return i < now || (i == now && grammar.isDone) ? .done : i == now ? .current : .ahead
    }
    public var patternsDone: Int { Pattern.all.count { stage(of: $0) == .done } }
    /// The day the next pattern can come. Nil while this one isn't finished, and after the last.
    public func nextPatternDay(after day: Day, calendar: Calendar = .current) -> Day? {
        guard grammar.isDone, grammar.step + 1 < Pattern.all.count else { return nil }
        return Days.adding(7, to: Days.weekStart(of: day, calendar: calendar), calendar: calendar)
    }
    /// Sentences already practiced, the latest first.
    public func practiced(_ pattern: Pattern) -> [Drill] {
        drills(of: pattern).filter { $0.used != nil }.enumerated().sorted { ($0.element.used ?? "", $0.offset) > ($1.element.used ?? "", $1.offset) }.map(\.element)
    }

    /// A new week brings the next pattern, but only once a scene with this one is finished. The last one stays.
    public mutating func startGrammarWeek(on day: Day, calendar: Calendar = .current) {
        let week = Days.weekStart(of: day, calendar: calendar)
        guard let since = grammar.since else { grammar.since = week; return }
        guard grammar.isDone, since < week, grammar.step + 1 < Pattern.all.count else { return }
        grammar.step += 1
        (grammar.since, grammar.met, grammar.isDone) = (week, nil, false)
    }

    public mutating func meetPattern(on day: Day) { if grammar.met == nil { grammar.met = day } }
    public mutating func finishPattern(_ id: String?) { if id == pattern.id { grammar.isDone = true } }

    public mutating func addDrills(_ new: [Drill]) {
        for drill in new where !grammar.drills.contains(where: { Answer.matches($0.plain, drill.plain) }) { grammar.drills.append(drill) }
    }

    /// Missed ones come back first, then new ones, then those from longest ago.
    private static func inTurn(_ drills: [Drill]) -> [Drill] {
        drills.enumerated().sorted { a, b in
            let x = (a.element.missed == nil ? 1 : 0, a.element.used ?? "", a.offset), y = (b.element.missed == nil ? 1 : 0, b.element.used ?? "", b.offset)
            return x < y
        }.map(\.element)
    }

    /// Three forms of different kinds, one whole pattern and one sentence to build. One of the forms is from an earlier week,
    /// unless the round is to go over `reviewed`, a pattern of its own.
    public func drillRound(reviewing reviewed: Pattern? = nil) -> [(id: String, kind: Drill.Kind)] {
        var pool = Self.inTurn(drills(of: reviewed ?? pattern))
        guard !pool.isEmpty else { return [] }
        // Variety never brings back an old sentence while there are enough new ones
        let due = pool.filter { $0.used == nil || $0.missed != nil }
        if due.count >= Self.drillsPerRound { pool = due }
        let build = pool.firstIndex(where: \.canBuild).map { pool.remove(at: $0) }
        let whole = pool.isEmpty ? nil : pool.removeFirst()
        let earlier = reviewed != nil ? nil : Self.inTurn(grammar.drills.filter { $0.pattern != pattern.id }).first
        var forms: [Drill] = [], kinds: [String] = []
        let wanted = Self.drillsPerRound - (build == nil ? 0 : 1) - (whole == nil ? 0 : 1) - (earlier == nil ? 0 : 1)
        while forms.count < wanted, !pool.isEmpty {
            // A missed one keeps its turn, whatever its kind
            let i = pool.firstIndex { $0.missed != nil } ?? pool.firstIndex { drill in drill.sort.map { !kinds.contains($0) } ?? false } ?? 0
            let drill = pool.remove(at: i)
            forms.append(drill)
            if let kind = drill.sort { kinds.append(kind) }
        }
        return (forms + [earlier].compactMap { $0 }).map { ($0.id, $0.usual) } + [(whole, (reviewed ?? pattern).asks.contains(.whole) ? .whole : .form), (build, .build)].compactMap { drill, kind in drill.map { ($0.id, kind) } }
    }

    /// Missed on an earlier day.
    public func missedDrills(on day: Day, limit: Int = 2) -> [String] {
        Self.inTurn(grammar.drills.filter { ($0.missed ?? day) < day }).prefix(limit).map(\.id)
    }

    /// One that was missed comes back another day, even if it went well at the end of the round.
    public mutating func finishDrill(_ id: String, missed: Bool, on day: Day) {
        guard let i = grammar.drills.firstIndex(where: { $0.id == id }) else { return }
        grammar.drills[i].used = day
        if missed { grammar.drills[i].missed = day } else if grammar.drills[i].missed != day { grammar.drills[i].missed = nil }
    }
}
