import Foundation

/// The srs-trainer folder on the DSi's SD card, or a copy of it in iCloud Drive.
nonisolated struct DSiFolder: Sendable {
    private let url: URL

    /// Takes the folder itself or the card it's on. Nil if it's neither.
    init?(_ chosen: URL) {
        let inside = chosen.appending(path: "srs-trainer", directoryHint: .isDirectory)
        let names = ["words.tsv", "progress.tsv", "log.tsv"]
        if chosen.lastPathComponent == "srs-trainer" || names.contains(where: { Self.exists(chosen.appending(path: $0)) }) { url = chosen }
        else if Self.exists(inside) { url = inside }
        else { return nil }
    }

    private static func exists(_ url: URL) -> Bool { (try? url.checkResourceIsReachable()) == true }

    /// Empty if nothing has been answered on the DSi yet.
    func log() throws -> String {
        let file = url.appending(path: "log.tsv")
        guard Self.exists(file) else { return "" }
        var problem: NSError?, result: Result<String, any Error> = .success("")
        // Downloads it first if it's only in iCloud
        NSFileCoordinator().coordinate(readingItemAt: file, error: &problem) { url in
            result = Result { String(decoding: try Data(contentsOf: url), as: UTF8.self) }
        }
        if let problem { throw problem }
        return try result.get()
    }

    /// The words come last: the DSi takes over what's new when it sees them.
    func save(words: String, story: String) throws {
        try save(story, as: "story.tsv")
        try save(words, as: "words.tsv")
    }

    private func save(_ text: String, as name: String) throws {
        var problem: NSError?, result: Result<Void, any Error> = .success(())
        // Not atomic: that needs a second file, which a card may not allow. The DSi ignores a file that isn't whole.
        NSFileCoordinator().coordinate(writingItemAt: url.appending(path: name), options: .forReplacing, error: &problem) { url in
            result = Result { try Data(text.utf8).write(to: url) }
        }
        if let problem { throw problem }
        try result.get()
    }
}
