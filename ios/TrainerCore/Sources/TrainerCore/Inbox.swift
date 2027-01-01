import Foundation

/// Words bookmarked in Korean Lookup, one small file each, in a folder both apps can reach.
/// Korean Lookup writes them (`Outbox` in its LookupCore). A file is deleted only once its word is safely saved here.
public struct Inbox: Sendable {
    public static let appGroup = "group.local.koreanlookup"
    public static let folderName = "words-for-srs-trainer"

    public struct Item: Equatable, Sendable {
        public let ko: String, en: String, date: Date
        let file: URL
    }
    private struct Content: Decodable { let ko: String; let en: String; let date: Date }

    public let folder: URL
    public init(folder: URL) { self.folder = folder }

    /// Nil when the app isn't signed for the shared folder.
    public static var shared: Inbox? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup)
            .map { Inbox(folder: $0.appending(path: folderName, directoryHint: .isDirectory)) }
    }

    /// The first bookmarked comes first. A file that can't be read is left where it is.
    public var items: [Item] {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "json" }.compactMap { file in
            guard let data = try? Data(contentsOf: file), let c = try? JSONDecoder().decode(Content.self, from: data) else { return nil }
            return Item(ko: c.ko, en: c.en, date: c.date, file: file)
        }
        .sorted { ($0.date, $0.ko) < ($1.date, $1.ko) }
    }

    public func remove(_ items: [Item]) {
        for item in items { try? FileManager.default.removeItem(at: item.file) }
    }
}
