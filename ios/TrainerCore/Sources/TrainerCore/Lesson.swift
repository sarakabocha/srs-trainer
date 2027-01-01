import Foundation

/// Korean text with the words to fill in marked **like this**.
public enum Blanks {
    public struct Part: Equatable, Sendable {
        public let text: String
        public let isBlank: Bool
    }

    public static func parts(of marked: String) -> [Part] {
        let pieces = marked.components(separatedBy: "**")
        // An uneven number of marks can't be trusted
        guard pieces.count % 2 == 1 else { return [Part(text: pieces.joined(), isBlank: false)] }
        return pieces.enumerated().compactMap { i, text in text.isEmpty ? nil : Part(text: text, isBlank: i % 2 == 1) }
    }

    public static func plain(_ marked: String) -> String { marked.replacingOccurrences(of: "**", with: "") }
}

/// A sentence with one word left out.
public struct PracticeSentence: Codable, Equatable, Sendable {
    public var ko: String
    /// The matching English words may be marked too.
    public var en: String
    public init(ko: String, en: String) { self.ko = ko; self.en = en }

    public var answer: String { Blanks.parts(of: ko).first(where: \.isBlank)?.text ?? "" }

    /// One blank, some text around it, and the answer nowhere else.
    public var isUsable: Bool {
        let parts = Blanks.parts(of: ko), answer = answer.trimmingCharacters(in: .whitespaces)
        return parts.count > 1 && parts.count(where: \.isBlank) == 1 && !answer.isEmpty && !en.isEmpty
            && !parts.contains { !$0.isBlank && $0.text.contains(answer) }
    }

    /// What a verb or adjective has to end in. Nil if the word is asked for as it is, or the ending can't be told.
    public func ending(of word: String) -> String? { Verb(word)?.ending(of: answer) }
    /// It's asked for in a form of its own, not as it's written in the list.
    public func isConjugated(_ word: String) -> Bool { word.hasSuffix("다") && !Answer.matches(answer, word) }

    public enum Check: Equatable, Sendable { case right, otherForm, wrong }

    /// Typing the particle after the blank as well is fine. The right word in another form gets a second chance.
    public func check(_ typed: String, word: String) -> Check {
        let parts = Blanks.parts(of: ko)
        guard let i = parts.firstIndex(where: \.isBlank) else { return .wrong }
        let ending = i + 1 < parts.count ? parts[i + 1].text.prefix { !$0.isWhitespace } : ""
        if Answer.matches(typed, answer) || Answer.matches(typed, answer + ending) { return .right }
        return Answer.matches(typed, word) ? .otherForm : .wrong
    }
}

/// One part of the week's story, with this week's words left out.
public struct Scene: Codable, Identifiable, Equatable, Sendable {
    public struct Line: Codable, Equatable, Sendable {
        /// Empty for narration.
        public var speaker: String
        public var ko: String
        public var en: String
        /// The word behind each blank, as it's written in the word list.
        public var words: [String]
        public init(speaker: String, ko: String, en: String, words: [String]) {
            self.speaker = speaker; self.ko = ko; self.en = en; self.words = words
        }
        public var parts: [Blanks.Part] { Blanks.parts(of: ko) }
    }

    public var id: String
    public var title: String
    /// The first day of its week.
    public var week: Day
    public var lines: [Line]
    public var done: Day?
    /// The grammar it was written to use.
    public var pattern: String?

    public var words: [String] { lines.flatMap(\.words) }
    /// What belongs in each blank, in order.
    public var answers: [String] { lines.flatMap { $0.parts.filter(\.isBlank).map(\.text) } }

    /// Keeps blanks only for `allowed` words, each once. Nil if none is left.
    public init?(title: String, lines: [Line], allowed: Set<String>, week: Day, pattern: String? = nil, id: String = UUID().uuidString) {
        var seen = Set<String>()
        self.id = id; self.title = title; self.week = week; self.pattern = pattern
        self.lines = lines.filter { !Blanks.plain($0.ko).isEmpty }.map { line in
            let parts = line.parts, isMatched = parts.count(where: \.isBlank) == line.words.count
            var kept: [String] = [], text = "", i = 0
            for part in parts {
                guard part.isBlank else { text += part.text; continue }
                let word = isMatched ? line.words[i] : ""
                i += 1
                if allowed.contains(word), seen.insert(word).inserted { kept.append(word); text += "**\(part.text)**" } else { text += part.text }
            }
            return Line(speaker: line.speaker, ko: text, en: Blanks.plain(line.en), words: kept)
        }
        if seen.isEmpty { return nil }
    }
}

extension Library {
    // MARK: The week's story

    /// This week's scenes, and earlier ones still to do.
    public func currentScenes(on day: Day, calendar: Calendar = .current) -> [Scene] {
        let week = Days.weekStart(of: day, calendar: calendar)
        return scenes.filter { $0.done == nil || $0.week == week }
    }

    /// The first scene whose words have all been met. `meeting` holds the words being met right now.
    public func nextScene(meeting: Set<String> = []) -> Scene? {
        scenes.first { scene in
            let known = scene.words.filter { words[$0] != nil }
            return scene.done == nil && !known.isEmpty && known.allSatisfy { words[$0]?.isWaiting == false || meeting.contains($0) }
        }
    }

    /// This week's words that no scene has yet, grouped into scenes. Empty while none of them has been met: those can still change.
    public func scenesToWrite(meeting: Set<String> = [], on day: Day, calendar: Calendar = .current) -> [[Word]] {
        let covered = Set(currentScenes(on: day, calendar: calendar).flatMap(\.words))
        let start = Days.weekStart(of: day, calendar: calendar)
        let met = learning.filter { ($0.introduced ?? "") >= start && !covered.contains($0.ko) }
            .sorted { ($0.introduced ?? "", $0.order ?? 0, $0.ko) < ($1.introduced ?? "", $1.order ?? 0, $1.ko) }
        let coming = waiting.prefix(leftThisWeek(on: day, calendar: calendar)).filter { !covered.contains($0.ko) }
        guard !met.isEmpty || coming.contains(where: { meeting.contains($0.ko) }) else { return [] }
        return Self.groups(met, of: 4) + stride(from: 0, to: coming.count, by: newPerDay).map { Array(coming[$0..<min($0 + newPerDay, coming.count)]) }
    }

    /// Even groups, so 10 words make 4, 3 and 3 and not 4, 4 and 2.
    static func groups(_ words: [Word], of size: Int) -> [[Word]] {
        let count = (words.count + size - 1) / size
        var rest = words[...]
        return (0..<count).map { i in
            let n = (rest.count + count - i - 1) / (count - i)
            defer { rest = rest.dropFirst(n) }
            return Array(rest.prefix(n))
        }
    }

    public mutating func addScenes(_ new: [Scene], on day: Day, calendar: Calendar = .current) {
        scenes = currentScenes(on: day, calendar: calendar) + new
    }

    /// The finished scene joins the stories.
    public mutating func finishScene(_ id: String, on day: Day, storyID: Double) {
        guard let i = scenes.firstIndex(where: { $0.id == id }), scenes[i].done == nil else { return }
        scenes[i].done = day
        finishPattern(scenes[i].pattern)
        let lines = scenes[i].lines
        func text(_ part: KeyPath<Scene.Line, String>) -> String {
            lines.map { ($0.speaker.isEmpty ? "" : "\($0.speaker): ") + $0[keyPath: part] }.joined(separator: "\n")
        }
        stories.insert(Story(id: storyID, date: day, title: scenes[i].title, korean: text(\.ko), english: text(\.en), words: []), at: 0)
    }

    // MARK: Sentences

    public mutating func setSentences(_ ko: String, _ new: [PracticeSentence]) {
        let usable = new.filter(\.isUsable)
        guard !usable.isEmpty else { return }
        words[ko]?.sentences = usable
        words[ko]?.sentencesUsed = nil
    }

    /// Puts a practiced sentence behind the others, so the next one is different.
    public mutating func useSentence(_ ko: String, _ sentence: PracticeSentence) {
        guard var word = words[ko], let i = word.sentences?.firstIndex(of: sentence) else { return }
        word.sentences?.remove(at: i)
        word.sentences?.append(sentence)
        word.sentencesUsed = (word.sentencesUsed ?? 0) + 1
        words[ko] = word
    }

    /// Missed in its sentence, a word comes back tomorrow, whatever its flashcard said.
    public mutating func bringBack(_ ko: String, on day: Day, calendar: Calendar = .current) {
        let tomorrow = Days.adding(1, to: day, calendar: calendar)
        guard let word = words[ko], !word.isWaiting, (word.nextReview ?? "") > tomorrow else { return }
        words[ko]?.nextReview = tomorrow
    }
}
