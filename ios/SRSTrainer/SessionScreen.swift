import LookupCore
import SwiftUI
import TrainerCore

/// One card at a time, then a summary.
struct SessionScreen: View {
    @Environment(TrainerModel.self) private var model

    var body: some View {
        NavigationStack {
            Group {
                if let session = model.session, let card = session.current {
                    VStack(alignment: .leading, spacing: 14) {
                        if model.isOnlyScene {
                            PageTitle("This week’s story")
                        } else {
                            header(card.round.title)
                        }
                        Group {
                            if model.showsDrillResults {
                                DrillResults()
                            } else if card.round == .pattern {
                                PatternCard(pattern: model.library.pattern)
                            } else if card.round == .use {
                                if let drill = model.library.drill(card.ko) {
                                    if model.kind(of: drill) == .build { BuildCard(drill: drill) } else { DrillCard(drill: drill) }
                                }
                            } else if let word = model.library.words[card.ko] {
                                switch card.round {
                                case .meet: MeetCard(word: word)
                                case .see: SeeCard(word: word)
                                case .say: SayCard(word: word)
                                case .type: if let sentence = word.sentences?.first { SentenceCard(word: word, sentence: sentence) }
                                case .scene, .pattern, .use: EmptyView()
                                }
                            } else if let scene = model.scene(card.ko) {
                                SceneCard(scene: scene, bank: model.bank(for: scene))
                            }
                        }
                        .id(card.id)
                        .transition(.opacity) // a slide would move the card while it measures where the fold is
                    }
                    .animation(.snappy, value: card.id)
                    .padding(.horizontal, Style.margin).padding(.vertical, 8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                } else if let task = model.guess {
                    VStack(alignment: .leading, spacing: 14) {
                        header("Guess the word")
                        GuessCard(task: task).id(task.id).transition(.opacity)
                    }
                    .animation(.snappy, value: task.id)
                    .padding(.horizontal, Style.margin).padding(.vertical, 8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                } else if model.session != nil {
                    DoneView()
                }
            }
            .page()
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("Close", systemImage: "xmark") { model.closeSession() } }
            }
        }
    }

    private func header(_ title: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            PageTitle(title)
            // A single card has no progress to show
            if model.segments.count > 1 || model.segments.contains(where: { $0.total > 1 }) { ProgressSegments(segments: model.segments) }
        }
    }
}

/// A bar in parts, one for each phase, each filling up as its cards are done.
private struct ProgressSegments: View {
    let segments: [TrainerModel.Segment]

    var body: some View {
        HStack(spacing: 5) {
            ForEach(segments) { segment in
                GeometryReader { space in
                    let share = Double(segment.done) / Double(segment.total)
                    Capsule().fill(.white)
                        .overlay(alignment: .leading) {
                            // The current one always shows a little
                            Capsule().fill(Style.accent).frame(width: max(space.size.width * share, segment.isCurrent ? 6 : 0))
                        }
                        .animation(.snappy, value: share)
                }
            }
        }
        .frame(height: 6)
        .accessibilityElement().accessibilityLabel("Progress").accessibilityValue(spoken)
    }

    private var spoken: String {
        guard let i = segments.firstIndex(where: \.isCurrent) else { return "" }
        return "Part \(i + 1) of \(segments.count), card \(min(segments[i].done + 1, segments[i].total)) of \(segments[i].total)"
    }
}

extension Session.Round {
    var title: String {
        switch self {
        case .meet: "New word"
        case .see: "See it"
        case .say: "Say it"
        case .pattern: "This week’s grammar"
        case .scene: "Fill the scene"
        case .use: "Use the pattern"
        case .type: "Type it"
        }
    }
}

/// The white card with the word, filling the space above the buttons. Scrolls only if large text needs it.
struct PromptCard<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        GeometryReader { space in
            ScrollView {
                VStack(spacing: 14) { content }
                    .multilineTextAlignment(.center)
                    .padding(Style.inset)
                    .frame(maxWidth: .infinity, minHeight: space.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .card()
    }
}

struct BigWord: View {
    let text: String
    @ScaledMetric(relativeTo: .largeTitle) private var size = 46
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.system(size: size, weight: .bold)).foregroundStyle(.black).minimumScaleFactor(0.5).lineLimit(3)
    }
}

struct Meaning: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View { Text(text).font(.title.bold()).foregroundStyle(Style.accent) }
}

// MARK: Rounds

private struct MeetCard: View {
    @Environment(TrainerModel.self) private var model
    let word: Word

    var body: some View {
        Halves(fills: true) {
            PromptCard { BigWord(word.ko); Meaning(word.en); BuiltFrom(word: word); HookLine(word: word) }
        } second: {
            Button("Got it") { model.meet() }.buttonStyle(BigButton())
        }
    }
}

private struct SeeCard: View {
    @Environment(TrainerModel.self) private var model
    let word: Word
    @State private var isShown = false
    @State private var isHinted = false

    var body: some View {
        Halves(fills: true) {
            PromptCard {
                BigWord(word.ko)
                if isShown {
                    Group { Meaning(word.en); BuiltFrom(word: word); HookLine(word: word) }.transition(.opacity)
                } else if isHinted, let hook = word.hook { HookText(hook).transition(.opacity) }
            }
            .contentShape(.rect)
            .onTapGesture(perform: show)
        } second: {
            if isShown {
                VStack(spacing: 10) {
                    Text("How well did you remember it?").note()
                    HStack(spacing: 10) {
                        Button("Forgot") { model.rate(.hard) }.buttonStyle(BigButton(isMain: false))
                        Button("Vaguely") { model.rate(.ok) }.buttonStyle(BigButton(isMain: false))
                        Button("Knew it") { model.rate(.good) }.buttonStyle(BigButton())
                    }
                }
            } else {
                HStack(spacing: 10) {
                    if word.hook != nil, !isHinted {
                        Button("Hint") { withAnimation(.snappy) { isHinted = true } }.buttonStyle(BigButton(isMain: false))
                    }
                    Button("Show meaning", action: show).buttonStyle(BigButton())
                }
            }
        }
    }

    private func show() { withAnimation(.snappy) { isShown = true } }
}

private struct SayCard: View {
    enum Outcome { case right, wrong, shown }

    @Environment(TrainerModel.self) private var model
    let word: Word
    @State private var text = ""
    @State private var outcome: Outcome?
    @State private var isHinted = false
    /// One miss a card, with the first wrong answer.
    @State private var isLogged = false
    @State private var listener = Listener()

    var body: some View {
        Halves(fills: true) {
            PromptCard {
                Meaning(word.en)
                // The hook without the answer in it
                if isHinted, outcome == nil || outcome == .wrong, let hook = word.hook { HookText(hook.replacing(word.ko, with: "＿＿")) }
                switch outcome {
                case .right: BigWord(word.ko); Label("Correct", systemImage: "checkmark").font(.headline.bold()).foregroundStyle(Style.right)
                case .shown: BigWord(word.ko)
                case .wrong: Text(text).font(.title2.bold()).foregroundStyle(Style.wrong); Text("Not quite").note()
                case nil:
                    if let problem = listener.problem { Text(problem).note() }
                    else if listener.isListening { Text("Listening…").note() }
                }
            }
        } second: {
            switch outcome {
            case .right: Button("Next") { model.advance() }.buttonStyle(BigButton())
            case .shown: Button("Next") { model.advance(repeating: true) }.buttonStyle(BigButton())
            case .wrong:
                HStack(spacing: 10) {
                    help
                    Button("Try again") { text = ""; outcome = nil }.buttonStyle(BigButton())
                }
            case nil: answer
            }
        }
        .onDisappear { listener.stop() }
    }

    private var answer: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                KoreanField(text: $text, placeholder: "Type it in Korean", size: 20, returnKey: .go, onSubmit: check)
                    .padding(.horizontal, 20).frame(minHeight: 56).background(.white, in: .capsule)
                Button(listener.isListening ? "Stop listening" : "Say it", systemImage: listener.isListening ? "stop.fill" : "mic.fill", action: listen)
                    .labelStyle(.iconOnly).font(.title3.bold()).foregroundStyle(.black)
                    .frame(width: 56, height: 56).background(Style.accent, in: .circle)
            }
            HStack(spacing: 10) {
                help
                Button("Check", action: check).buttonStyle(BigButton()).disabled(text.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
    }

    /// The hook first, if there is one, then the answer.
    @ViewBuilder private var help: some View {
        if word.hook != nil, !isHinted {
            Button("Hint") { withAnimation(.snappy) { isHinted = true } }.buttonStyle(BigButton(isMain: false))
        } else {
            Button("Show answer") { listener.stop(); log(nil); outcome = .shown }.buttonStyle(BigButton(isMain: false))
        }
    }

    private func check() { check(isSpoken: false) }
    private func check(isSpoken: Bool) {
        guard !text.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        listener.stop()
        outcome = Answer.matches(text, word.ko) ? .right : .wrong
        // What was heard may not be what was said
        if outcome == .wrong, !isSpoken { log(text) }
    }

    private func log(_ typed: String?) {
        if !isLogged { model.log(word.ko, .say, typed: typed, answer: word.ko) }
        isLogged = true
    }

    private func listen() {
        if listener.isListening { listener.stop(); return }
        text = ""
        Task {
            await listener.start { Answer.matches($0, word.ko) } onAnswer: { heard in
                text = heard.first { Answer.matches($0, word.ko) } ?? heard[0]
                check(isSpoken: true)
            }
        }
    }
}

// MARK: Summary

private struct DoneView: View {
    @Environment(TrainerModel.self) private var model
    @State private var backup: BackupDocument?

    private var ratings: [String: Rating] { model.session?.ratings ?? [:] }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                PageTitle("Done")
                summary
                if model.needsBackup { backupCard }
                Button("Finish") { model.closeSession() }.buttonStyle(BigButton())
            }
            .padding(.horizontal, Style.margin).padding(.vertical, 8)
        }
        .scrollBounceBehavior(.basedOnSize)
        .backupExporter($backup)
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                count(.good, "Knew it"); count(.ok, "Vaguely"); count(.hard, "Forgot")
            }
            .padding(.horizontal, Style.inset).padding(.vertical, 14)
            ForEach(model.session?.words ?? [], id: \.self) { ko in
                if let word = model.library.words[ko] {
                    RowDivider()
                    WordLine(word: word, trailing: word.nextReview.map { Friendly.day($0, from: model.today) })
                        .padding(.horizontal, Style.inset).padding(.vertical, 11)
                }
            }
        }
        .padding(.vertical, 8).card()
    }

    private func count(_ rating: Rating, _ title: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("\(ratings.values.count { $0 == rating })").font(.title.bold()).foregroundStyle(rating == .good ? Style.accent : .black)
            Text(title).note()
        }
        .frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine)
    }

    private var backupCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(model.lastBackup == nil ? "Your progress isn’t backed up yet." : "It’s been over a week since your last backup.").font(.headline.bold())
            Button("Back up now") { backup = model.document() }.buttonStyle(BigButton(isMain: false, isOnCard: true))
        }
        .padding(Style.inset).frame(maxWidth: .infinity, alignment: .leading).card()
    }
}
