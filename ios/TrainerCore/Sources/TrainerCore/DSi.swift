import Foundation

/// How far the DSi's log has been read: the number of lines and the time of the last one.
public struct LogPosition: Codable, Equatable, Sendable {
    public var lines: Int
    public var time: Int
    public init(lines: Int, time: Int) { self.lines = lines; self.time = time }
}

/// The files shared with the DSi game in ds/. Its log.tsv has a line for every answer given there; words.tsv takes
/// this library back, and story.tsv the week's story. Each side replays the answers the other hasn't seen, so both end up with the same progress.
extension Library {
    public struct SyncResult: Equatable, Sendable {
        /// Different words answered, and answers for words that aren't here.
        public var words = 0, unknown = 0
    }

    /// Adds the answers that are new since the last time. Reading the same log again changes nothing.
    public mutating func readDSi(log: String, on today: Day, calendar: Calendar = .current) -> SyncResult {
        // A line without its end was cut off
        let lines = log.split(separator: "\n", omittingEmptySubsequences: false).dropLast().map {
            $0.split(separator: "\t", omittingEmptySubsequences: false).map { String($0).trimmingCharacters(in: .newlines) }
        }
        let times = lines.map { Int($0[0]) ?? 0 }
        let read = dsi ?? LogPosition(lines: 0, time: 0)
        let isSameLog = read.lines == 0 || (read.lines <= lines.count && times[read.lines - 1] == read.time)
        // Another log, such as one started over or an older copy: only what's later counts
        let new = lines.indices.filter { isSameLog ? $0 >= read.lines : times[$0] > read.time }
        guard let last = new.last else { return SyncResult() }

        var result = SyncResult(), seen: Set<String> = []
        for i in new where lines[i].count == 4 {
            let ko = lines[i][1], day = min(Self.dsiDay(times[i]), today)
            switch lines[i][2] {
            case "done": finishSession(on: day, calendar: calendar); continue
            case "heard": finishScene(ko, on: day, storyID: Double(times[i]) * 1000); continue
            case "cook":
                if lines[i][3] == "right" { guessed.insert(ko) }
                continue
            default: break
            }
            guard let word = words[ko] else { result.unknown += 1; continue }
            seen.insert(ko)
            switch lines[i][2] {
            case "meet": introduce(ko, on: day)
            case "see", "practice":
                guard let rating = ["knew": Rating.good, "vaguely": .ok, "forgot": .hard][lines[i][3]] else { continue }
                // If the word has moved on here since, this answer counts like practice ahead of time
                if word.isWaiting { rate(ko, rating, on: day, calendar: calendar) } else { practice(ko, rating, on: day, calendar: calendar) }
            default: break
            }
        }
        result.words = seen.count
        dsi = LogPosition(lines: last + 1, time: times[last])
        return result
    }

    /// The DSi's clock has no time zone: its seconds count its own local time.
    private static func dsiDay(_ time: Int) -> Day {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = .gmt
        return Days.day(of: Date(timeIntervalSince1970: TimeInterval(time)), calendar: utc)
    }

    /// The whole library as words.tsv. The DSi takes it over if it's newer than the last one it took.
    public func dsiWords(made: Date = .now, calendar: Calendar = .current) -> String {
        func text(_ parts: [Any]) -> String { parts.map { "\($0)" }.joined(separator: "\t") + "\n" }
        let list = waiting + learning
        var file = text(["#stall", 1, weeklyLimit, calendar.firstWeekday - 1, sessions, streak, lastDate ?? "-", 0,
                         Int(made.timeIntervalSince1970), dsi?.lines ?? 0, dsi?.time ?? 0])
        for (i, w) in list.enumerated() {
            file += text([w.ko, Self.clean(w.en), Self.clean(w.hook ?? ""), w.level, w.hardCount, w.nextReview ?? "-", w.added, w.introduced ?? "-", i + 1])
        }
        return file + text(["#end", list.count])
    }

    /// The scenes to overhear on the DSi, and the words already guessed, so they aren't cooked up again there.
    public func dsiStory() -> String {
        var lines = guessed.sorted().map { ["guessed", $0] }
        for scene in scenes {
            lines.append(["scene", scene.id, scene.done == nil ? "0" : "1", Self.clean(scene.title)])
            lines += scene.lines.map { ["line", Self.clean($0.speaker), Self.clean($0.ko), Self.clean($0.en)] + $0.words }
        }
        return (["#story\t1"] + lines.map { $0.joined(separator: "\t") } + ["#end\t\(lines.count)"]).joined(separator: "\n") + "\n"
    }
}
