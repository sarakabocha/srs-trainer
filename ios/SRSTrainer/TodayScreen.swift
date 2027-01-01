import SwiftUI
import TrainerCore

/// Home: what there is to do today, and how full the week is.
struct TodayScreen: View {
    enum Place: Hashable { case words, upNext, stories, settings, grammar, plan, trouble, pattern(String), word(String) }

    @Environment(TrainerModel.self) private var model
    @Binding var path: [Place]
    @State private var isAdding = false
    @State private var isImporting = false

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    PageTitle("Today")
                    if model.library.words.isEmpty { welcome } else {
                        Halves {
                            VStack(spacing: 14) {
                                todayCard
                                if model.hasGrammar { grammarCard }
                                troubleCard
                                weekCard
                                storyCard
                                if model.canGuess { guessCard }
                            }
                        } second: { nextCard }
                    }
                }
                .padding(.horizontal, Style.margin).padding(.vertical, 8)
            }
            .scrollBounceBehavior(.basedOnSize)
            .page()
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("Add words", systemImage: "plus") { isAdding = true } }
                ToolbarSpacer(.fixed, placement: .topBarTrailing)
                ToolbarItem(placement: .topBarTrailing) { Button("Words", systemImage: "list.bullet") { path = [.words] } }
                if !model.library.stories.isEmpty {
                    ToolbarSpacer(.fixed, placement: .topBarTrailing)
                    ToolbarItem(placement: .topBarTrailing) { Button("Stories", systemImage: "book") { path = [.stories] } }
                }
                ToolbarSpacer(.fixed, placement: .topBarTrailing)
                ToolbarItem(placement: .topBarTrailing) { Button("Settings", systemImage: "gearshape") { path = [.settings] } }
            }
            .navigationDestination(for: Place.self) { place in
                switch place {
                case .words: WordsScreen()
                case .upNext: WordsScreen(tab: .next)
                case .word(let ko): WordsScreen(showing: ko).id(ko)
                case .stories: StoriesScreen()
                case .settings: SettingsScreen()
                case .grammar: PatternScreen()
                case .plan: PlanScreen()
                case .trouble: TroubleScreen()
                case .pattern(let id): PatternScreen(chosen: Pattern.all.first { $0.id == id })
                }
            }
        }
        .sheet(isPresented: $isAdding) { AddSheet() }
        .fileImporter(isPresented: $isImporting, allowedContentTypes: [.json], onCompletion: model.importFile)
    }

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text("A few words at a time").font(.title.bold())
                Text("Add as many as you like. You’ll meet up to \(model.library.weeklyLimit) new ones a week, and the rest wait their turn.")
                    .font(.callout.weight(.medium)).foregroundStyle(Style.secondary)
            }
            Button("Add words") { isAdding = true }.buttonStyle(BigButton())
            Button("Import from the web app") { isImporting = true }.buttonStyle(BigButton(isMain: false, isOnCard: true))
        }
        .padding(Style.inset).frame(maxWidth: 560, alignment: .leading).card()
    }

    private var todayCard: some View {
        let plan = model.plan, extra = model.extra
        return VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 5) {
                if plan.isEmpty {
                    Text("All done").font(.largeTitle.bold()).foregroundStyle(Style.accent)
                    Text(nothingDue).font(.callout.weight(.medium)).foregroundStyle(Style.secondary)
                } else {
                    Text("\(plan.count) \(plan.count == 1 ? "word" : "words")").font(.largeTitle.bold()).foregroundStyle(Style.accent)
                    Text(summary(plan)).font(.callout.weight(.medium)).foregroundStyle(Style.secondary)
                }
            }
            if !plan.isEmpty {
                Button("Start") { model.start(plan) }.buttonStyle(BigButton())
            } else if !extra.isEmpty {
                Button("Learn \(extra.count) more") { model.start(extra) }.buttonStyle(BigButton(isMain: false, isOnCard: true))
            }
        }
        .padding(Style.inset).frame(maxWidth: .infinity, alignment: .leading).card()
    }

    private func summary(_ plan: Library.Plan) -> String {
        [plan.reviews.isEmpty ? nil : "\(plan.reviews.count) to review", plan.new.isEmpty ? nil : "\(plan.new.count) new"]
            .compactMap { $0 }.joined(separator: ", ")
    }

    private var nothingDue: String {
        guard let next = model.library.learning.first?.nextReview else { return "Nothing to review yet." }
        return "Next review \(Friendly.day(next, from: model.today))."
    }

    private var weekCard: some View {
        let done = model.introducedThisWeek, limit = model.library.weeklyLimit
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("New words this week").font(.headline.bold())
                Spacer()
                Text("\(done) of \(limit)").font(.headline.bold()).monospacedDigit()
            }
            HStack(spacing: 5) {
                ForEach(0..<max(limit, done), id: \.self) { i in
                    Capsule().fill(i < done ? Style.accent : Style.page).frame(height: 10)
                }
            }
            .accessibilityHidden(true)
            if !model.library.learning.isEmpty {
                Button("Practice all") { model.practiceAll() }.buttonStyle(BigButton(isMain: false, isOnCard: true)).padding(.top, 6)
                    .accessibilityHint("Goes through every word you’ve started")
            }
        }
        .padding(Style.inset).frame(maxWidth: .infinity, alignment: .leading).card()
    }

    private var grammarCard: some View {
        let pattern = model.library.pattern
        return VStack(spacing: 0) {
            Button { path = [.grammar] } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("This week’s grammar").note()
                        Text(pattern.title).font(.title3.bold()).foregroundStyle(.black)
                        Text(pattern.meaning).font(.callout.weight(.semibold)).foregroundStyle(Style.accent)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").font(.footnote.bold()).foregroundStyle(Style.secondary)
                }
                .padding(.horizontal, Style.inset).padding(.vertical, 18).contentShape(.rect)
            }
            RowDivider()
            Button { path = [.plan] } label: {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("\(Pattern.all.count)-week plan").font(.headline.bold()).foregroundStyle(.black)
                        Spacer()
                        Text("\(model.library.patternsDone) of \(Pattern.all.count) done").note()
                        Image(systemName: "chevron.right").font(.footnote.bold()).foregroundStyle(Style.secondary)
                    }
                    PlanBar()
                }
                .padding(.horizontal, Style.inset).padding(.vertical, 18).contentShape(.rect)
            }
        }
        .buttonStyle(.plain).card()
    }

    @ViewBuilder private var troubleCard: some View {
        let words = model.troubleWords.count, sentences = Set(model.hasGrammar ? model.troubleGrammar.flatMap(\.items).map(\.id) : []).count
        let parts = [words == 0 ? nil : "\(words) \(words == 1 ? "word" : "words")", sentences == 0 ? nil : "\(sentences) grammar \(sentences == 1 ? "sentence" : "sentences")"].compactMap { $0 }
        if !parts.isEmpty { action("Trouble spots", parts.joined(separator: ", ")) { path = [.trouble] } }
    }

    @ViewBuilder private var storyCard: some View {
        if model.rounds.contains(.scene) {
            if model.isWritingStory {
                row("This week’s story", "Writing it takes about a minute") { ProgressView() }.card()
            } else if let scene = model.scene {
                action("This week’s story", "Next scene: \(scene.title)") { model.startScene() }
            } else if model.lacksStory {
                action("This week’s story", model.storyProblem ?? "Write one with the words you’ve met") { Task { await model.writeStory() } }
            }
        }
    }

    private var guessCard: some View {
        action("Guess the word", "New words from Hanja you’ve met") { model.startGuessing() }
    }

    private func action(_ title: String, _ note: String, run: @escaping () -> Void) -> some View {
        Button(action: run) {
            row(title, note) { Image(systemName: "chevron.right").font(.footnote.bold()).foregroundStyle(Style.secondary) }
        }
        .buttonStyle(.plain).card()
    }

    private func row(_ title: String, _ note: String, @ViewBuilder trailing: () -> some View) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline.bold())
                Text(note).note()
            }
            Spacer()
            trailing()
        }
        .padding(.horizontal, Style.inset).padding(.vertical, 18).contentShape(.rect)
    }

    private var nextCard: some View {
        let waiting = model.library.waiting
        return VStack(alignment: .leading, spacing: 0) {
            Button { path = [.upNext] } label: {
                HStack {
                    Text("Up next").font(.headline.bold())
                    Spacer()
                    Text(waiting.count == 1 ? "1 word" : "\(waiting.count) words").note()
                    Image(systemName: "chevron.right").font(.footnote.bold()).foregroundStyle(Style.secondary)
                }
                .padding(.horizontal, Style.inset).padding(.vertical, 14).contentShape(.rect)
            }
            .buttonStyle(.plain)
            if waiting.isEmpty {
                Text("No words waiting. Add some with the plus button.").note().padding(.horizontal, Style.inset).padding(.bottom, 14)
            }
            ForEach(waiting.prefix(5)) { word in
                RowDivider()
                WordLine(word: word).padding(.horizontal, Style.inset).padding(.vertical, 11)
            }
        }
        .padding(.vertical, 8).card()
    }
}

struct WordLine: View {
    let word: Word
    var trailing: String?
    var isOpen = false

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(word.ko).font(.headline.bold()).foregroundStyle(.black)
                Text(word.en).font(.subheadline.weight(.medium)).foregroundStyle(Style.secondary)
            }
            .lineLimit(isOpen ? nil : 1)
            Spacer(minLength: 0)
            if let trailing { Text(trailing).note().layoutPriority(1) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

enum Friendly {
    /// "today", "yesterday", "5 days ago" or "on December 3".
    static func past(_ day: Day, from today: Day) -> String {
        guard let a = Days.date(of: day), let b = Days.date(of: today) else { return day }
        let days = Calendar.current.dateComponents([.day], from: a, to: b).day ?? 0
        switch days {
        case ...0: return "today"
        case 1: return "yesterday"
        case ..<14: return "\(days) days ago"
        default: return "on " + a.formatted(.dateTime.month(.wide).day())
        }
    }

    /// "today", "tomorrow", "in 5 days" or "on January 26".
    static func day(_ day: Day, from today: Day) -> String {
        guard let a = Days.date(of: today), let b = Days.date(of: day) else { return day }
        let days = Calendar.current.dateComponents([.day], from: a, to: b).day ?? 0
        switch days {
        case ...0: return "today"
        case 1: return "tomorrow"
        case ..<14: return "in \(days) days"
        default: return "on " + b.formatted(.dateTime.month(.wide).day())
        }
    }
}
