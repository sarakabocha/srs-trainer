import Foundation

/// The file on the phone and in backups: the web app's "progress & stories" format with a few extra fields, so the web app can still read it.
public struct Backup: Sendable {
    public var words: [Word] = []
    public var stories: [Story] = []
    public var sessions = 0
    public var streak = 0
    public var lastDate: Day?
    public var weeklyLimit: Int?
    public var guessed: [String] = []
    public var scenes: [Scene] = []
    public var grammar: GrammarProgress?
    public var dsi: LogPosition?
    public var misses: [Miss] = []
    /// Entries that made no sense and were left out.
    public var unreadable = 0
    public var isNative: Bool { weeklyLimit != nil }

    public enum Problem: Error { case notABackup }

    private struct Lossy<T: Decodable>: Decodable {
        let value: T?
        init(from decoder: any Decoder) throws { value = try? T(from: decoder) }
    }
    private struct Progress: Decodable {
        var words: [String: Lossy<Word>]
        var sessions: Int?
        var streak: Int?
        var lastDate: Day?
    }
    private struct Bundle: Decodable {
        var progress: Progress
        var stories: [Lossy<Story>]?
        var weeklyLimit: Int?
        var guessed: [String]?
        var scenes: [Lossy<Scene>]?
        var grammar: Lossy<GrammarProgress>?
        var misses: [Lossy<Miss>]?
        var dsi: LogPosition?
    }

    /// Reads any of the web app's exports (progress, progress & stories, or stories alone) and this app's own.
    public init(data: Data) throws {
        let decoder = JSONDecoder()
        decoder.allowsJSON5 = true // forgives a trailing comma in a hand-edited file
        if let stories = try? decoder.decode([Lossy<Story>].self, from: data) {
            self.stories = stories.compactMap(\.value)
            unreadable = stories.count - self.stories.count
            guard !self.stories.isEmpty else { throw Problem.notABackup }
            return
        }
        let progress: Progress
        if let bundle = try? decoder.decode(Bundle.self, from: data) {
            progress = bundle.progress
            stories = bundle.stories?.compactMap(\.value) ?? []
            weeklyLimit = bundle.weeklyLimit
            guessed = bundle.guessed ?? []
            dsi = bundle.dsi
            scenes = bundle.scenes?.compactMap(\.value) ?? []
            grammar = bundle.grammar?.value
            misses = bundle.misses?.compactMap(\.value) ?? []
            unreadable = (bundle.stories?.count ?? 0) - stories.count
        } else if let plain = try? decoder.decode(Progress.self, from: data) {
            progress = plain
        } else {
            throw Problem.notABackup
        }
        words = progress.words.values.compactMap(\.value)
        unreadable += progress.words.count - words.count
        sessions = progress.sessions ?? 0
        streak = progress.streak ?? 0
        lastDate = progress.lastDate
    }
}

extension Library {
    private struct File: Encodable {
        struct Progress: Encodable { var words: [String: Word]; var sessions: Int; var streak: Int; var lastDate: Day? }
        var progress: Progress
        var stories: [Story]
        var weeklyLimit: Int
        var guessed: [String]
        var scenes: [Scene]
        var grammar: GrammarProgress
        var dsi: LogPosition?
        var misses: [Miss]
    }

    public func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        // The web app treats a word without a review date as due, so waiting words need none
        return try encoder.encode(File(progress: .init(words: words, sessions: sessions, streak: streak, lastDate: lastDate),
                                       stories: stories, weeklyLimit: weeklyLimit, guessed: guessed.sorted(), scenes: scenes, grammar: grammar, dsi: dsi, misses: misses))
    }

    /// Restores exactly what was saved, with no pacing or renumbering.
    public init(restoring file: Backup) {
        self.init()
        words = Dictionary(file.words.map { ($0.ko, $0) }) { first, _ in first }
        stories = file.stories
        sessions = file.sessions
        streak = file.streak
        lastDate = file.lastDate
        guessed = Set(file.guessed)
        scenes = file.scenes
        grammar = file.grammar ?? GrammarProgress()
        dsi = file.dsi
        misses = file.misses
        weeklyLimit = min(max(file.weeklyLimit ?? 10, Self.weeklyRange.lowerBound), Self.weeklyRange.upperBound)
    }
}

/// The library as one file on the phone.
public struct LibraryFile: Sendable {
    public let url: URL
    public init(url: URL) { self.url = url }

    /// A file that can't be read is set aside, never overwritten.
    public func load() throws -> Library {
        guard FileManager.default.fileExists(atPath: url.path) else { return Library() }
        let data = try Data(contentsOf: url)
        if let file = try? Backup(data: data), file.unreadable == 0 { return Library(restoring: file) }
        let aside = url.deletingPathExtension().appendingPathExtension("unreadable-\(UUID().uuidString.prefix(8)).json")
        try FileManager.default.copyItem(at: url, to: aside)
        guard let file = try? Backup(data: data) else { throw Backup.Problem.notABackup }
        return Library(restoring: file)
    }

    /// Written whole or not at all, so a crash can't leave half a file.
    public func save(_ library: Library) throws {
        try library.encoded().write(to: url, options: .atomic)
    }
}
