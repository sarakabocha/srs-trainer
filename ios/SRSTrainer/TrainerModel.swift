import Foundation
import Observation
import TrainerCore

/// What the screens show: the words, today's plan and the session under way.
@Observable
final class TrainerModel {
    struct Notice { let title: String; let message: String }
    struct Sentence: Equatable { let ko: String; let en: String; var text: String; var score: Feedback.Score? }

    private(set) var library = Library()
    private(set) var today = Days.day(of: .now)
    var session: Session?
    /// Sentences written in this session, for the story.
    private(set) var sentences: [Sentence] = []
    var notice: Notice?

    private(set) var hasKey = Keychain.key != nil
    var rounds: Set<Session.Round> {
        didSet { UserDefaults.standard.set(rounds.map(\.rawValue), forKey: "rounds") }
    }
    private(set) var lastBackup: Date? {
        didSet { UserDefaults.standard.set(lastBackup, forKey: "lastBackup") }
    }

    private var canSave = false
    private let file = LibraryFile(url: .applicationSupportDirectory.appending(path: "library.json"))

    init() {
        let saved = UserDefaults.standard.stringArray(forKey: "rounds")
        rounds = saved.map { Set($0.compactMap(Session.Round.init)) } ?? [.say, .pair, .use]
        lastBackup = UserDefaults.standard.object(forKey: "lastBackup") as? Date
        do {
            try FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
            library = try file.load()
            canSave = true
        } catch {
            notice = Notice(title: "Your words couldn’t be opened", message: "Nothing you do now will be kept, so your saved file stays as it is. Close the app and open it again.")
        }
    }

    func refreshDay() {
        let now = Days.day(of: .now)
        if now != today { today = now }
    }

    var plan: Library.Plan { library.plan(on: today) }
    var extra: Library.Plan { library.extra(on: today) }
    var introducedThisWeek: Int { library.introducedThisWeek(on: today) }

    /// Every change to the words goes through here, so none is left unsaved.
    @discardableResult
    func change<T>(_ edit: (inout Library) -> T) -> T {
        let result = edit(&library)
        guard canSave else { return result }
        do { try file.save(library) } catch {
            notice = Notice(title: "Couldn’t save", message: "Your latest change isn’t saved. Check that your iPhone has free space.")
        }
        return result
    }

    // MARK: Session

    func start(_ plan: Library.Plan) {
        guard !plan.isEmpty else { return }
        sentences = []
        session = Session(plan, rounds: rounds.subtracting(hasKey ? [] : [.use]))
        findPairs(for: plan.reviews + plan.new)
    }

    /// Fetched during the first rounds, so nobody waits for them.
    private func findPairs(for words: [Word]) {
        guard hasKey, rounds.contains(.pair) else { return }
        let missing = words.filter { $0.collocations?.isUsable != true }
        guard !missing.isEmpty else { return }
        Task {
            guard let found = try? await Claude.collocations(for: missing) else { return }
            change { library in for item in found { library.setCollocations(item) } }
            session?.addPairs(found.filter(\.isUsable).map(\.ko))
        }
    }

    func meet() {
        guard let ko = session?.current?.ko else { return }
        change { $0.introduce(ko, on: today) }
        advance()
    }

    func rate(_ rating: Rating) {
        guard let ko = session?.current?.ko else { return }
        if session?.rate(rating) == true { change { $0.rate(ko, rating, on: today) } }
        finishIfDone()
    }

    func advance(repeating: Bool = false) {
        if repeating { session?.repeatCurrent() }
        session?.advance()
        finishIfDone()
    }

    private func finishIfDone() {
        if session?.isFinished == true { change { $0.finishSession(on: today) } }
    }

    func record(_ sentence: Sentence) {
        sentences.removeAll { $0.ko == sentence.ko }
        sentences.append(sentence)
    }

    func closeSession() { session = nil }

    func writeStory() async throws -> Story? {
        let usable = sentences.filter { $0.score != .needsWork }.map { Story.Sentence(ko: $0.ko, en: $0.en, sentence: $0.text) }
        guard hasKey, !usable.isEmpty else { return nil }
        let text = try await Claude.story(from: usable)
        let story = Story(id: (Date.now.timeIntervalSince1970 * 1000).rounded(), date: today, korean: text.korean, english: text.english, words: usable)
        change { $0.stories.insert(story, at: 0) }
        return story
    }

    // MARK: Key

    func setKey(_ key: String?) {
        Keychain.key = key
        hasKey = Keychain.key != nil
    }

    // MARK: Files

    func importFile(_ result: Result<URL, any Error>) {
        do {
            let url = try result.get()
            let isScoped = url.startAccessingSecurityScopedResource()
            defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
            let backup = try Backup(data: Data(contentsOf: url))
            let r = change { $0.merge(backup, on: today) }
            var lines = ["\(r.added) \(r.added == 1 ? "word" : "words") added."]
            if r.stories > 0 { lines.append("\(r.stories) \(r.stories == 1 ? "story" : "stories") added.") }
            if r.skipped > 0 { lines.append("\(r.skipped) already here, left as they are.") }
            if r.paced > 0 { lines.append("\(r.paced) long-overdue words will come back a few at a time, within your weekly limit.") }
            if r.unreadable > 0 { lines.append("\(r.unreadable) couldn’t be read.") }
            notice = Notice(title: "Import finished", message: lines.joined(separator: "\n"))
        } catch is Backup.Problem {
            notice = Notice(title: "That isn’t an SRS Trainer file", message: "Choose the .json file you exported from the web app or this one.")
        } catch {
            notice = Notice(title: "Couldn’t open the file", message: error.localizedDescription)
        }
    }

    func backedUp(_ result: Result<URL, any Error>) {
        switch result {
        case .success: lastBackup = .now
        case .failure(let error): notice = Notice(title: "Backup failed", message: error.localizedDescription)
        }
    }

    /// A week without a backup, once there's something to lose.
    var needsBackup: Bool {
        !library.learning.isEmpty && (lastBackup.map { Date.now.timeIntervalSince($0) > 7 * 86_400 } ?? true)
    }

    func deleteEverything() { change { $0 = Library() } }
}
