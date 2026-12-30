import Foundation

/// One sitting: every word goes through one round before the next round starts.
public struct Session: Equatable, Sendable {
    public enum Round: String, Codable, CaseIterable, Sendable { case meet, see, say, pattern, scene, use, type }
    public struct Card: Identifiable, Equatable, Sendable {
        public let id: Int
        /// The word, or the id of the pattern, scene or drill.
        public let ko: String
        public let round: Round
    }

    public struct Phase: Equatable, Sendable {
        public let round: Round
        public internal(set) var done: Int
        public internal(set) var total: Int
    }

    public private(set) var cards: [Card] = []
    public private(set) var position = 0
    /// The first rating of each word, which is the one that sets its next review.
    public private(set) var ratings: [String: Rating] = [:]
    private var nextID = 0

    /// `scene` and the words in `sentences` can also be added later.
    public init(_ plan: Library.Plan, rounds: Set<Round>, scene: String? = nil, pattern: String? = nil, drills: [String] = [], sentences: Set<String> = [], shuffle: ([Word]) -> [Word] = { $0.shuffled() }) {
        // A word studied before is tested, not shown, to find out what's left of it
        for word in plan.new where !word.wasStudied { append(word.ko, .meet) }
        let words = shuffle(plan.reviews + plan.new)
        for word in words { append(word.ko, .see) }
        if rounds.contains(.say) { for word in words { append(word.ko, .say) } }
        if let scene, rounds.contains(.scene) {
            if let pattern, rounds.contains(.use) { append(pattern, .pattern) }
            append(scene, .scene)
        }
        if rounds.contains(.use) { for drill in drills { append(drill, .use) } }
        if rounds.contains(.type) { for word in words where sentences.contains(word.ko) { append(word.ko, .type) } }
    }

    /// Just a scene.
    public init(scene: String) { append(scene, .scene) }
    /// Just a round of the week's grammar.
    public init(drills: [String]) { for drill in drills { append(drill, .use) } }

    public var current: Card? { position < cards.count ? cards[position] : nil }
    public var isFinished: Bool { position >= cards.count }
    public var words: [String] { cards.filter { $0.round == .see }.reduce(into: []) { if !$0.contains($1.ko) { $0.append($1.ko) } } }
    /// How far each round is, in the order they come.
    public var phases: [Phase] {
        cards.enumerated().reduce(into: []) { phases, item in
            let (i, card) = item, done = i < position ? 1 : 0
            if let at = phases.firstIndex(where: { $0.round == card.round }) {
                phases[at].done += done
                phases[at].total += 1
            } else { phases.append(Phase(round: card.round, done: done, total: 1)) }
        }
    }

    public mutating func advance() { if !isFinished { position += 1 } }

    /// Returns whether this rating counts for the schedule.
    public mutating func rate(_ rating: Rating) -> Bool {
        guard let card = current, card.round == .see else { return false }
        let isFirst = ratings[card.ko] == nil
        if isFirst { ratings[card.ko] = rating }
        if rating == .hard { repeatCurrent() }
        advance()
        return isFirst
    }

    /// Shows the current word again at the end of its round.
    public mutating func repeatCurrent() {
        guard let card = current,
              !cards[(position + 1)...].contains(where: { $0.ko == card.ko && $0.round == card.round }) else { return }
        let end = cards.lastIndex { $0.round == card.round }! + 1
        cards.insert(make(card.ko, card.round), at: end)
    }

    /// A scene that arrives late goes before the sentences, unless those have begun.
    public mutating func addScene(_ id: String, pattern: String? = nil) {
        guard !isFinished, !cards.contains(where: { $0.round == .scene }) else { return }
        let first = cards.firstIndex { $0.round == .use || $0.round == .type } ?? cards.count
        let at = position < first ? first : cards.count
        cards.insert(contentsOf: (pattern.map { [make($0, .pattern)] } ?? []) + [make(id, .scene)], at: at)
    }

    /// Grammar goes with a scene, so without one these stay out. After it, and before the sentences unless those have begun.
    public mutating func addDrills(_ ids: [String]) {
        guard !isFinished, let scene = cards.lastIndex(where: { $0.round == .scene }) else { return }
        let new = ids.filter { id in !cards.contains { $0.ko == id } }
        let first = cards[scene...].firstIndex { $0.round == .type } ?? cards.count
        cards.insert(contentsOf: new.map { make($0, .use) }, at: position < first ? first : cards.count)
    }
    /// The last card of its round.
    public var isLastOfRound: Bool { current.map { card in !cards[(position + 1)...].contains { $0.round == card.round } } ?? false }

    public mutating func addSentences(_ found: [String]) {
        guard !isFinished else { return }
        for ko in found where words.contains(ko) && !cards.contains(where: { $0.ko == ko && $0.round == .type }) { append(ko, .type) }
    }

    private mutating func make(_ ko: String, _ round: Round) -> Card {
        nextID += 1
        return Card(id: nextID, ko: ko, round: round)
    }
    private mutating func append(_ ko: String, _ round: Round) { cards.append(make(ko, round)) }
}
