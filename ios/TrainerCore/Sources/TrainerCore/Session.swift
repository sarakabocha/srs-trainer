import Foundation

/// One sitting: every word goes through one round before the next round starts.
public struct Session: Equatable, Sendable {
    public enum Round: String, Codable, CaseIterable, Sendable { case meet, see, say, pair, use }
    public struct Card: Identifiable, Equatable, Sendable {
        public let id: Int
        public let ko: String
        public let round: Round
    }

    public private(set) var cards: [Card] = []
    public private(set) var position = 0
    /// The first rating of each word, which is the one that sets its next review.
    public private(set) var ratings: [String: Rating] = [:]
    private var nextID = 0

    public init(_ plan: Library.Plan, rounds: Set<Round>, shuffle: ([Word]) -> [Word] = { $0.shuffled() }) {
        // A word studied before is tested, not shown, to find out what's left of it
        for word in plan.new where !word.wasStudied { append(word.ko, .meet) }
        let words = shuffle(plan.reviews + plan.new)
        for word in words { append(word.ko, .see) }
        for round in [Round.say, .pair, .use] where rounds.contains(round) {
            for word in words where round != .pair || word.collocations?.isUsable == true { append(word.ko, round) }
        }
    }

    public var current: Card? { position < cards.count ? cards[position] : nil }
    public var isFinished: Bool { position >= cards.count }
    public var progress: Double { cards.isEmpty ? 1 : Double(position) / Double(cards.count) }
    public var words: [String] { cards.filter { $0.round == .see }.reduce(into: []) { if !$0.contains($1.ko) { $0.append($1.ko) } } }
    /// Cards still to come in this round, with the current one.
    public var leftInRound: Int { current.map { now in cards[position...].count { $0.round == now.round } } ?? 0 }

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

    /// Word pairs can arrive after the session has begun. Too late for the round, they wait for next time.
    public mutating func addPairs(_ words: [String]) {
        let new = words.filter { ko in !cards.contains { $0.ko == ko && $0.round == .pair } && cards.contains { $0.ko == ko } }
        let at = cards.firstIndex { $0.round == .use } ?? cards.count
        guard !new.isEmpty, !isFinished, position < at else { return }
        cards.insert(contentsOf: new.map { make($0, .pair) }, at: at)
    }

    private mutating func make(_ ko: String, _ round: Round) -> Card {
        nextID += 1
        return Card(id: nextID, ko: ko, round: round)
    }
    private mutating func append(_ ko: String, _ round: Round) { cards.append(make(ko, round)) }
}
