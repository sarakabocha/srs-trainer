import Foundation

/// The words the home screen widget chooses from: a small copy the app writes, so the widget never touches the library.
public struct WidgetDeck: Codable, Equatable, Sendable {
    public struct Card: Codable, Equatable, Sendable {
        public var ko: String
        public var en: String
        public var hook: String?
        public var misses: Int
        public var next: Day?
        public init(ko: String, en: String, hook: String? = nil, misses: Int = 0, next: Day? = nil) {
            self.ko = ko; self.en = en; self.hook = hook; self.misses = misses; self.next = next
        }
    }
    public var cards: [Card]

    public init(cards: [Card] = []) { self.cards = cards }
    public init(_ library: Library) {
        cards = library.learning.map { Card(ko: $0.ko, en: $0.en, hook: $0.hook, misses: $0.hardCount, next: $0.nextReview) }
    }

    /// Two hours, in which the same word stays up.
    public struct Slot: Equatable, Sendable {
        static let hours = 2
        /// A word isn't shown again until this many others have been.
        static let gap = 3
        public let day: Day
        public let index: Int
        public var id: String { "\(day)-\(index)" }

        public init(at date: Date, calendar: Calendar = .current) {
            day = Days.day(of: date, calendar: calendar)
            index = calendar.component(.hour, from: date) / Self.hours
        }
    }

    /// When the slots after `date` begin.
    public static func starts(after date: Date, count: Int, calendar: Calendar = .current) -> [Date] {
        var all: [Date] = [], last = date
        while all.count < count, let hour = calendar.nextDate(after: last, matching: DateComponents(minute: 0, second: 0), matchingPolicy: .nextTime) {
            if Slot(at: hour, calendar: calendar) != Slot(at: last, calendar: calendar) { all.append(hour) }
            last = hour
        }
        return all
    }

    /// The word for a slot, always the same one for the same cards. Words that are often missed come up more. One that's
    /// due that day stays away, so its review is a real test.
    public func card(in slot: Slot) -> Card? {
        let cards = available(in: slot)
        guard !cards.isEmpty else { return nil }
        let gap = min(Slot.gap, cards.count - 1)
        var shown: [Card] = []
        for index in 0...slot.index {
            let recent = shown.suffix(gap).map(\.ko)
            // The highest score wins, so a word that joins or leaves rarely changes what's up
            let scored = cards.filter { !recent.contains($0.ko) }.map { ($0, Self.score($0, "\(slot.day)-\(index)")) }
            shown.append(scored.max { $0.1 < $1.1 }!.0)
        }
        return shown.last
    }

    private func available(in slot: Slot) -> [Card] { cards.filter { ($0.next ?? "") > slot.day } }

    /// Every word the arrows go through in a slot, from the one that came up by itself. The order holds for the whole slot.
    public func round(in slot: Slot) -> [Card] {
        guard let first = card(in: slot) else { return [] }
        let rest = available(in: slot).filter { $0.ko != first.ko }.map { ($0, Self.score($0, slot.id)) }
        return [first] + rest.sorted { $0.1 > $1.1 }.map(\.0)
    }

    private static func score(_ card: Card, _ slot: String) -> Double {
        // FNV-1a and a final mix, as Swift's own hashes differ at every launch
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in "\(slot) \(card.ko)".utf8 { hash = (hash ^ UInt64(byte)) &* 0x100000001b3 }
        hash = (hash ^ (hash >> 33)) &* 0xff51afd7ed558ccd
        hash = (hash ^ (hash >> 33)) &* 0xc4ceb9fe1a85ec53
        hash ^= hash >> 33
        let chance = (Double(hash >> 11) + 1) / Double(1 << 53)
        return log(chance) / Double(1 + 2 * min(card.misses, 3))
    }
}

/// What the app and its widget share.
public struct WidgetStore: Sendable {
    public static let group = "group.local.srstrainer.app"
    /// Nil if the phone doesn't let the two share anything.
    public static var shared: WidgetStore? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)
            .map { WidgetStore(folder: $0.appending(path: "Library", directoryHint: .isDirectory)) }
    }

    private let folder: URL
    public init(folder: URL) { self.folder = folder }
    private var deck: URL { folder.appending(path: "widget-words.json") }
    private var state: URL { folder.appending(path: "widget-state.json") }

    public func load() -> WidgetDeck {
        (try? Data(contentsOf: deck)).flatMap { try? JSONDecoder().decode(WidgetDeck.self, from: $0) } ?? WidgetDeck()
    }
    public func save(_ new: WidgetDeck) throws { try JSONEncoder().encode(new).write(to: deck, options: .atomic) }

    /// What was tapped. It holds for as long as the slot lasts.
    private struct Tapped: Codable { var slot: String; var ko: String; var isShown: Bool; var isBack: Bool }
    private func tapped(in slot: WidgetDeck.Slot) -> Tapped? {
        (try? Data(contentsOf: state)).flatMap { try? JSONDecoder().decode(Tapped.self, from: $0) }.flatMap { $0.slot == slot.id ? $0 : nil }
    }

    public struct Current: Equatable, Sendable {
        public var card: WidgetDeck.Card
        /// Whether its meaning is showing.
        public var isShown = false
        /// Reached with the arrow back.
        public var isBack = false
        /// Whether there are others to go to.
        public var hasOthers = false

        public init(card: WidgetDeck.Card, isShown: Bool = false, isBack: Bool = false, hasOthers: Bool = false) {
            self.card = card; self.isShown = isShown; self.isBack = isBack; self.hasOthers = hasOthers
        }
    }

    /// The word that's up. Nil if none can be shown.
    public func current(in slot: WidgetDeck.Slot, of deck: WidgetDeck) -> Current? {
        let round = deck.round(in: slot)
        guard let first = round.first else { return nil }
        if let tapped = tapped(in: slot), let card = round.first(where: { $0.ko == tapped.ko }) {
            return Current(card: card, isShown: tapped.isShown, isBack: tapped.isBack, hasOthers: round.count > 1)
        }
        return Current(card: first, hasOthers: round.count > 1)
    }

    public func show(_ ko: String, in slot: WidgetDeck.Slot) throws {
        try write(Tapped(slot: slot.id, ko: ko, isShown: true, isBack: false))
    }

    /// On to the next word or back to the last, round and round, with the meaning hidden again.
    public func move(by step: Int, in slot: WidgetDeck.Slot) throws {
        let deck = load(), round = deck.round(in: slot)
        guard let now = current(in: slot, of: deck), let at = round.firstIndex(of: now.card) else { return }
        let to = ((at + step) % round.count + round.count) % round.count
        try write(Tapped(slot: slot.id, ko: round[to].ko, isShown: false, isBack: step < 0))
    }

    private func write(_ new: Tapped) throws { try JSONEncoder().encode(new).write(to: state, options: .atomic) }
}

/// The link from the widget to its word in the app.
public enum WordLink {
    public static func url(to ko: String) -> URL? {
        var parts = URLComponents()
        (parts.scheme, parts.host, parts.queryItems) = ("srstrainer", "word", [URLQueryItem(name: "ko", value: ko)])
        return parts.url
    }
    public static func word(in url: URL) -> String? {
        guard url.scheme == "srstrainer", url.host() == "word" else { return nil }
        return URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "ko" }?.value
    }
}
