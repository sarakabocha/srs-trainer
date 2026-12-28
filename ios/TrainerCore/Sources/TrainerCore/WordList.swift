import Foundation

/// A pasted list, one word per line: "갑자기 suddenly", "눈치 보다 - to read the room", "막상: actually".
public enum WordList {
    public struct Entry: Equatable, Sendable { public let ko: String; public let en: String }

    public static func parse(_ text: String) -> (entries: [Entry], unreadable: [String]) {
        var entries: [Entry] = [], unreadable: [String] = []
        for raw in text.split(whereSeparator: \.isNewline) {
            let line = Library.clean(String(raw))
            if line.isEmpty { continue }
            let ko = line.prefix { isKorean($0) || $0.isWhitespace || $0 == "~" }
            let en = line.dropFirst(ko.count).drop { $0.isWhitespace || "-–—:,=".contains($0) }
            if ko.contains(where: isKorean), !en.isEmpty { entries.append(Entry(ko: Library.clean(String(ko)), en: String(en))) }
            else { unreadable.append(line) }
        }
        return (entries, unreadable)
    }

    static func isKorean(_ c: Character) -> Bool {
        c.unicodeScalars.contains { (0xAC00...0xD7A3).contains($0.value) || (0x1100...0x11FF).contains($0.value) || (0x3131...0x318E).contains($0.value) }
    }
}
