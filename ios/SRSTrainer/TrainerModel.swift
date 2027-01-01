import Foundation
import LookupCore
import Observation
import TrainerCore
import WidgetKit

/// What the screens show: the words, today's plan and the session under way.
@Observable
final class TrainerModel {
    struct Notice { let title: String; let message: String }
    private enum Kind { case regular, everything, scene, grammar }

    private(set) var library = Library()
    private(set) var today = Days.day(of: .now)
    var session: Session?
    var notice: Notice?

    private(set) var hasKey = Keychain.key != nil
    var rounds: Set<Session.Round> {
        didSet { UserDefaults.standard.set(Self.optional.subtracting(rounds).map(\.rawValue), forKey: "skippedRounds") }
    }
    private static let optional: Set<Session.Round> = [.say, .scene, .use, .type]
    /// Whether a session ends with a few guesses.
    var endsWithGuesses: Bool {
        didSet { UserDefaults.standard.set(!endsWithGuesses, forKey: "skipsGuesses") }
    }
    private(set) var hanja: Hanja?
    private var kind = Kind.regular
    private(set) var isWritingStory = false
    private(set) var storyProblem: String?
    /// Words whose sentences are on their way.
    private var awaited: Set<String> = []
    private(set) var guesses: [GuessTask] = []
    private(set) var guessPosition = 0
    /// Whether guesses will follow the session under way.
    private var expectsGuesses = false
    private(set) var lastBackup: Date? {
        didSet { UserDefaults.standard.set(lastBackup, forKey: "lastBackup") }
    }

    private var canSave = false
    @ObservationIgnored private var widgetDeck: WidgetDeck?
    private let file = LibraryFile(url: .applicationSupportDirectory.appending(path: "library.json"))

    init() {
        // Saved as what's off, so a new round starts out on. "rounds" is how it was saved before.
        let off = UserDefaults.standard.stringArray(forKey: "skippedRounds")
            ?? UserDefaults.standard.stringArray(forKey: "rounds").map { $0.contains("say") ? [] : ["say"] } ?? []
        rounds = Self.optional.subtracting(off.compactMap(Session.Round.init))
        endsWithGuesses = !UserDefaults.standard.bool(forKey: "skipsGuesses")
        lastBackup = UserDefaults.standard.object(forKey: "lastBackup") as? Date
        do {
            try FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
            library = try file.load()
            canSave = true
            updateWidget()
            startGrammarWeek()
        } catch {
            notice = Notice(title: "Your words couldn’t be opened", message: "Nothing you do now will be kept, so your saved file stays as it is. Close the app and open it again.")
        }
    }

    func loadHanja() async { if hanja == nil { hanja = await Krdict.hanja.value } }

    func refreshDay() {
        let now = Days.day(of: .now)
        if now != today { today = now }
        receiveWords()
        // Not in the middle of a round
        if !isPracticing { startGrammarWeek() }
    }

    /// Words bookmarked in Korean Lookup join the end of the line; ones already here are left as they are.
    private func receiveWords() {
        guard canSave, let inbox = Inbox.shared else { return }
        let items = inbox.items
        guard !items.isEmpty else { return }
        var new = library
        for item in items { new.add(item.ko, item.en, on: today) }
        do {
            if new != library { try file.save(new); library = new }
            inbox.remove(items)
        } catch {
            notice = Notice(title: "Couldn’t add your bookmarks", message: "The words from Korean Lookup will be tried again next time. Check that your iPhone has free space.")
        }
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
        updateWidget()
        return result
    }

    /// The widget's own copy of the words. Without it the widget is only out of date, so a failure isn't worth a message.
    private func updateWidget() {
        let deck = WidgetDeck(library)
        guard deck != widgetDeck, let store = WidgetStore.shared, (try? store.save(deck)) != nil else { return }
        widgetDeck = deck
        WidgetCenter.shared.reloadAllTimelines()
    }

    // MARK: Session

    func start(_ plan: Library.Plan) {
        guard !plan.isEmpty else { return }
        let words = plan.reviews + plan.new, meeting = Set(plan.new.map(\.ko))
        startGrammarWeek()
        let scene = rounds.contains(.scene) ? library.nextScene(meeting: meeting)?.id : nil
        // A full round goes with a scene. On other days only what was missed comes back
        let drills = scene == nil ? library.missedDrills(on: today).map { (id: $0, kind: Drill.Kind.form) } : library.drillRound()
        begin(Session(plan, rounds: rounds, scene: scene, pattern: newPattern, drills: drills.map(\.id), sentences: withSentences(words)), .regular)
        ask(drills)
        // Written during the first rounds, so nobody waits
        Task { await writeStory(meeting: meeting) }
        Task { await writeDrills() }
        findSentences(for: words)
    }

    /// Every word already started, whenever it's due. Uses the sentences there are and asks for no new ones.
    func practiceAll() {
        let words = library.learning
        guard !words.isEmpty else { return }
        begin(Session(.init(reviews: words, new: []), rounds: rounds.subtracting([.scene]), sentences: withSentences(words)), .everything)
    }

    var troubleWords: [TroubleWord] { library.troubleWords(on: today) }
    var troubleGrammar: [TroubleGroup] { library.troubleGrammar(on: today) }
    /// Sentences that haven't gone well since.
    private var troubleDrills: [Drill] {
        troubleGrammar.flatMap(\.items).filter { !$0.isFixed }.map(\.drill).reduce(into: []) { list, drill in if !list.contains(drill) { list.append(drill) } }
    }

    /// The words and sentences that go wrong most.
    func practiceTrouble() {
        let words = troubleWords.prefix(10).map(\.word), drills = hasGrammar ? troubleDrills.prefix(Library.drillsPerRound).map { (id: $0.id, kind: Drill.Kind.form) } : []
        guard !words.isEmpty || !drills.isEmpty else { return }
        begin(Session(.init(reviews: words, new: []), rounds: rounds.subtracting([.scene]), drills: drills.map(\.id), sentences: withSentences(words)), .everything)
        ask(drills)
    }

    func log(_ word: String, _ kind: Miss.Kind, typed: String?, answer: String) {
        change { $0.log(Miss(day: today, kind: kind, id: word, typed: typed, answer: answer)) }
    }

    private func begin(_ new: Session, _ kind: Kind) {
        (guesses, guessPosition) = ([], 0)
        (drillKinds, drillResults, showsDrillResults, reviewed) = ([:], [], false, nil)
        self.kind = kind
        session = new
        expectsGuesses = kind != .scene && kind != .grammar && endsWithGuesses && !newGuesses(from: new.words, limit: 1).isEmpty
    }

    /// One part of the progress bar.
    struct Segment: Identifiable {
        let id: String
        var done = 0, total = 1
        var isCurrent = false
    }

    /// Every phase of the session, also those on their way, so the bar keeps its shape.
    var segments: [Segment] {
        var all: [Segment] = []
        if let session {
            all = session.phases.map { phase in
                let isOver = phase.round == .use && showsDrillResults
                return Segment(id: phase.round.rawValue, done: isOver ? phase.total : phase.done, total: phase.total, isCurrent: phase.round == session.current?.round)
            }
            if kind == .regular, !session.isFinished {
                if isWritingStory, !all.contains(where: { $0.id == "scene" }) {
                    // Where the session will put it
                    all.insert(Segment(id: "scene"), at: all.firstIndex { $0.id == "type" && $0.done == 0 && !$0.isCurrent } ?? all.count)
                }
                if !awaited.isDisjoint(with: session.words), !all.contains(where: { $0.id == "type" }) { all.append(Segment(id: "type")) }
            }
        }
        if !guesses.isEmpty {
            all.append(Segment(id: "guess", done: guessPosition, total: guesses.count, isCurrent: true))
        } else if let session, !session.isFinished, expectsGuesses {
            all.append(Segment(id: "guess"))
        }
        return all
    }

    // MARK: Story

    var scene: Scene? { library.nextScene() }
    /// This week's words are met, but no scene has them yet.
    var lacksStory: Bool { hasKey && !library.scenesToWrite(on: today).isEmpty }

    /// A scene on its own is a single screen, with no progress to show.
    var isOnlyScene: Bool { kind == .scene }

    /// The next scene on its own.
    func startScene() { if let scene { begin(Session(scene: scene.id), .scene) } }

    func writeStory(meeting: Set<String> = []) async {
        let groups = library.scenesToWrite(meeting: meeting, on: today)
        guard hasKey, rounds.contains(.scene), !groups.isEmpty, !isWritingStory else { return }
        isWritingStory = true
        storyProblem = nil
        defer { isWritingStory = false }
        let earlier = library.currentScenes(on: today)
        do {
            let pattern = rounds.contains(.use) ? library.pattern : nil
            let drafts = try await Claude.scenes(for: groups, after: earlier, using: pattern)
            var allowed = Set(earlier.flatMap(\.words))
            var scenes: [Scene] = []
            for (group, draft) in zip(groups, drafts) {
                allowed.formUnion(group.map(\.ko))
                if let scene = Scene(title: draft.title, lines: draft.lines, allowed: allowed, week: Days.weekStart(of: today), pattern: pattern?.id) { scenes.append(scene) }
            }
            guard !scenes.isEmpty else { throw Claude.Problem("The story didn’t work out. Try again.") }
            change { $0.addScenes(scenes, on: today) }
            if kind == .regular, let session, let next = library.nextScene(meeting: Set(session.words)) {
                self.session?.addScene(next.id, pattern: newPattern)
                addDrillRound()
            }
        } catch is CancellationError {} catch { storyProblem = error.localizedDescription }
    }

    func scene(_ id: String) -> Scene? { library.scenes.first { $0.id == id } }

    /// The answers, with one or two that don't belong, from scenes and words already met.
    func bank(for scene: Scene) -> [String] {
        let answers = scene.answers
        let met = library.scenes.filter { $0.done != nil && $0.id != scene.id }.flatMap(\.answers) + library.learning.map(\.ko)
        let others = Set(met).subtracting(answers).subtracting(scene.words).shuffled()
        return (answers + others.prefix(answers.count < 5 ? 2 : 1)).shuffled()
    }

    func finishScene(_ scene: Scene) {
        change { $0.finishScene(scene.id, on: today, storyID: (Date.now.timeIntervalSince1970 * 1000).rounded()) }
        advance()
    }

    // MARK: Grammar

    /// How each sentence in the session is asked.
    private var drillKinds: [String: Drill.Kind] = [:]
    /// The first answer to each, in order.
    private(set) var drillResults: [(drill: Drill, isRight: Bool)] = []
    private(set) var showsDrillResults = false
    /// The patterns whose sentences are being written, and what went wrong with others.
    private var writingDrills: Set<String> = []
    private var drillProblems: [String: String] = [:]
    /// The earlier pattern a round goes over.
    private var reviewed: String?

    var hasGrammar: Bool { rounds.contains(.use) }
    /// The week's pattern, if it still has to be shown.
    private var newPattern: String? { library.hasMetPattern ? nil : library.pattern.id }
    /// The sentences are running out.
    func lacksDrills(_ pattern: Pattern) -> Bool { library.unusedDrills(of: pattern) < Library.drillsPerRound }
    func isWritingDrills(_ pattern: Pattern) -> Bool { writingDrills.contains(pattern.id) }
    func drillProblem(_ pattern: Pattern) -> String? { drillProblems[pattern.id] }

    private func startGrammarWeek() {
        var next = library
        next.startGrammarWeek(on: today)
        if next != library { change { $0 = next } }
    }

    private func ask(_ drills: [(id: String, kind: Drill.Kind)]) { for drill in drills { drillKinds[drill.id] = drill.kind } }
    func kind(of drill: Drill) -> Drill.Kind { drillKinds[drill.id] ?? .form }

    private func addDrillRound() {
        guard kind == .regular, hasGrammar, let session, session.cards.contains(where: { $0.round == .scene }),
              !session.cards.contains(where: { $0.round == .use && library.drill($0.ko)?.pattern == library.pattern.id && $0.id != session.current?.id }) else { return }
        let round = library.drillRound().filter { item in !session.cards.contains { $0.ko == item.id } }
        ask(round)
        self.session?.addDrills(round.map(\.id))
    }

    /// A round on its own, as often as you like. One for an earlier pattern has only that pattern's sentences.
    func startDrills(_ pattern: Pattern) {
        let isEarlier = pattern != library.pattern
        let round = library.drillRound(reviewing: isEarlier ? pattern : nil)
        guard !round.isEmpty else { return }
        begin(Session(drills: round.map(\.id)), .grammar)
        if isEarlier { reviewed = pattern.id }
        ask(round)
    }

    /// Enough for the week the first time, then more whenever they're asked for.
    func writeDrills(_ chosen: Pattern? = nil) async {
        let pattern = chosen ?? library.pattern
        guard hasKey, hasGrammar, lacksDrills(pattern), !isWritingDrills(pattern) else { return }
        writingDrills.insert(pattern.id)
        drillProblems[pattern.id] = nil
        defer { writingDrills.remove(pattern.id) }
        let old = library.drills(of: pattern).map(\.plain)
        let words = Array(library.learning.sorted { ($0.introduced ?? "") > ($1.introduced ?? "") }.prefix(12))
        await withTaskGroup(of: Result<[Drill], any Error>.self) { group in
            for verbs in Claude.VerbGroup.allCases {
                group.addTask {
                    do { return .success(try await Claude.drills(pattern, verbs, words: verbs == .mixed ? words : [], besides: old)) } catch { return .failure(error) }
                }
            }
            for await result in group {
                switch result {
                case .success(let new): change { $0.addDrills(new) }
                case .failure(let error): if !(error is CancellationError) { drillProblems[pattern.id] = error.localizedDescription }
                }
            }
        }
        // All at once, so a round has different kinds of verbs
        if library.unusedDrills(of: pattern) > 0 {
            if pattern == library.pattern { addDrillRound() }
        } else if drillProblems[pattern.id] == nil { drillProblems[pattern.id] = "The sentences didn’t work out. Try again." }
    }

    func meetPattern() { if !library.hasMetPattern { change { $0.meetPattern(on: today) } } }

    /// `typed` is the wrong answer, if there was one.
    func finishDrill(_ drill: Drill, missed: Bool, typed: String? = nil) {
        let asked = kind(of: drill), place: Miss.Kind = asked == .form ? .form : .build
        change {
            $0.finishDrill(drill.id, missed: missed, on: today)
            if missed { $0.log(Miss(day: today, kind: place, id: drill.id, typed: typed, answer: drill.answer(asked))) }
        }
        if !drillResults.contains(where: { $0.drill.id == drill.id }) { drillResults.append((drill, !missed)) }
        if !missed, session?.isLastOfRound == true, drillResults.count > 2 {
            showsDrillResults = true
            // Without scenes there's no story to finish, so a round will do
            if !rounds.contains(.scene), reviewed == nil, kind == .regular || kind == .grammar { change { $0.finishPattern($0.pattern.id) } }
        } else { advance(repeating: missed) }
    }

    func leaveDrillResults() {
        showsDrillResults = false
        advance()
    }

    // MARK: Sentences

    private func withSentences(_ words: [Word]) -> Set<String> { Set(words.filter { $0.sentences?.isEmpty == false }.map(\.ko)) }

    /// New ones for words that have used up theirs. Until they come, or without a connection, the old ones do.
    private func findSentences(for words: [Word]) {
        let missing = words.filter { $0.needsSentences && !awaited.contains($0.ko) }
        guard hasKey, rounds.contains(.type), !missing.isEmpty else { return }
        awaited.formUnion(missing.map(\.ko))
        // A few words at a time, so the first ones come soon
        for i in stride(from: 0, to: missing.count, by: 6) {
            let some = Array(missing[i..<min(i + 6, missing.count)]), names = some.map(\.ko)
            Task {
                defer { awaited.subtract(names) }
                guard let found = try? await Claude.sentences(for: some) else { return }
                change { library in for item in found where names.contains(item.ko) { library.setSentences(item.ko, item.sentences) } }
                if kind == .regular { session?.addSentences(names.filter { library.words[$0]?.sentences?.isEmpty == false }) }
            }
        }
    }

    func finishSentence(_ word: Word, _ sentence: PracticeSentence, missed: Bool) {
        change {
            $0.useSentence(word.ko, sentence)
            if missed { $0.bringBack(word.ko, on: today) }
        }
        advance(repeating: missed)
    }

    // MARK: Cards

    func meet() {
        guard let ko = session?.current?.ko else { return }
        change { $0.introduce(ko, on: today) }
        advance()
    }

    func rate(_ rating: Rating) {
        guard let ko = session?.current?.ko else { return }
        if session?.rate(rating) == true {
            change { if kind == .everything { $0.practice(ko, rating, on: today) } else { $0.rate(ko, rating, on: today) } }
        }
        finishIfDone()
    }

    func advance(repeating: Bool = false) {
        if repeating { session?.repeatCurrent() }
        session?.advance()
        finishIfDone()
    }

    private func finishIfDone() {
        guard let session, session.isFinished else { return }
        change { $0.finishSession(on: today) }
        if kind == .scene || kind == .grammar { closeSession(); return }
        if endsWithGuesses { findGuesses(from: session.words, limit: 2) }
    }

    func closeSession() {
        session = nil
        (guesses, guessPosition) = ([], 0)
    }

    // MARK: Guess the word

    var isPracticing: Bool { session != nil || guess != nil }
    var guess: GuessTask? { guessPosition < guesses.count ? guesses[guessPosition] : nil }

    func blocks(of word: Word) -> [Hanja.Block] { hanja?.blocks(of: word.ko, meaning: word.en) ?? [] }

    var canGuess: Bool { !newGuesses(from: [], limit: 1).isEmpty }

    /// On its own, without a session.
    func startGuessing() { findGuesses(from: [], limit: 5) }

    /// These words come first, then the rest of those already met.
    private func newGuesses(from first: [String], limit: Int) -> [Hanja.Guess] {
        guard let hanja else { return [] }
        let rest = library.learning.map(\.ko).filter { !first.contains($0) }.shuffled()
        let words = (first + rest).compactMap { library.words[$0] }.map { (ko: $0.ko, en: $0.en) }
        return hanja.guesses(from: words, known: library.guessed.union(library.words.keys), limit: limit)
    }

    private func findGuesses(from first: [String], limit: Int) {
        guesses = newGuesses(from: first, limit: limit).enumerated().map { i, guess in
            GuessTask(guess: guess, kind: .init(after: library.guessed.count + i, hasSentence: guess.sentence != nil), choices: hanja?.choices(for: guess) ?? [])
        }
        guessPosition = 0
    }

    func nextGuess(solved: Bool) {
        if solved, let ko = guess?.guess.ko { change { _ = $0.guessed.insert(ko) } }
        guessPosition += 1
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

    private(set) var isSyncing = false

    /// Reads the DSi's answers, then leaves it this library. `result` is its SD card, or its srs-trainer folder.
    func syncDSi(_ result: Result<URL, any Error>) async {
        guard !isSyncing else { return }
        isSyncing = true
        defer { isSyncing = false }
        do {
            let url = try result.get()
            let isScoped = url.startAccessingSecurityScopedResource()
            defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
            guard let folder = DSiFolder(url) else {
                notice = Notice(title: "That isn’t the DSi’s folder", message: "Choose the DSi’s SD card, or the srs-trainer folder from it.")
                return
            }
            let log = try await Task.detached { try folder.log() }.value
            refreshDay()
            let read = change { $0.readDSi(log: log, on: today) }
            guard canSave else { return }
            var lines = [read.words == 0 ? "No new reviews from the DSi." : "\(read.words) \(read.words == 1 ? "word" : "words") reviewed on the DSi."]
            if read.unknown > 0 { lines.append("Answers for words that aren’t in this app were left out.") }
            do {
                let words = library.dsiWords(), story = library.dsiStory()
                try await Task.detached { try folder.save(words: words, story: story) }.value
                lines.append("Your latest words are ready for the DSi.")
                notice = Notice(title: "Sync finished", message: lines.joined(separator: "\n"))
            } catch {
                lines.append("Your words couldn’t be written for the DSi: \(error.localizedDescription)")
                notice = Notice(title: "Only half synced", message: lines.joined(separator: "\n"))
            }
        } catch {
            notice = Notice(title: "Couldn’t sync", message: error.localizedDescription)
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
