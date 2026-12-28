import SwiftUI
import TrainerCore

/// One card at a time, then a summary.
struct SessionScreen: View {
    @Environment(TrainerModel.self) private var model

    var body: some View {
        NavigationStack {
            Group {
                if let session = model.session, let card = session.current, let word = model.library.words[card.ko] {
                    VStack(alignment: .leading, spacing: 14) {
                        header(session, card)
                        Group {
                            switch card.round {
                            case .meet: MeetCard(word: word)
                            case .see: SeeCard(word: word)
                            case .say: SayCard(word: word)
                            case .pair: PairCard(word: word)
                            case .use: UseCard(word: word)
                            }
                        }
                        .id(card.id)
                        .transition(.opacity) // a slide would move the card while it measures where the fold is
                    }
                    .animation(.snappy, value: card.id)
                    .padding(.horizontal, Style.margin).padding(.vertical, 8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                } else {
                    DoneView()
                }
            }
            .page()
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("Close", systemImage: "xmark") { model.closeSession() } }
            }
        }
    }

    private func header(_ session: Session, _ card: Session.Card) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                PageTitle(card.round.title)
                Spacer()
                Text("\(session.leftInRound) left").note().monospacedDigit()
            }
            GeometryReader { space in
                Capsule().fill(.white)
                    .overlay(alignment: .leading) { Capsule().fill(Style.accent).frame(width: max(space.size.width * session.progress, 6)) }
            }
            .frame(height: 6)
            .animation(.snappy, value: session.progress)
            .accessibilityElement().accessibilityLabel("Progress").accessibilityValue(session.progress.formatted(.percent.precision(.fractionLength(0))))
        }
    }
}

extension Session.Round {
    var title: String {
        switch self {
        case .meet: "New word"
        case .see: "See it"
        case .say: "Say it"
        case .pair: "Pair it"
        case .use: "Use it"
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
            PromptCard { BigWord(word.ko); Meaning(word.en) }
        } second: {
            Button("Got it") { model.meet() }.buttonStyle(BigButton())
        }
    }
}

private struct SeeCard: View {
    @Environment(TrainerModel.self) private var model
    let word: Word
    @State private var isShown = false

    var body: some View {
        Halves(fills: true) {
            PromptCard {
                BigWord(word.ko)
                if isShown { Meaning(word.en).transition(.opacity) }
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
                Button("Show meaning", action: show).buttonStyle(BigButton())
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
    @State private var listener = Listener()

    var body: some View {
        Halves(fills: true) {
            PromptCard {
                Meaning(word.en)
                switch outcome {
                case .right: BigWord(word.ko); Label("Correct", systemImage: "checkmark").font(.headline.bold())
                case .shown: BigWord(word.ko); Text("You’ll see this one again at the end of the round.").note()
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
                    Button("Show answer") { outcome = .shown }.buttonStyle(BigButton(isMain: false))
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
                Button("Show answer") { listener.stop(); outcome = .shown }.buttonStyle(BigButton(isMain: false))
                Button("Check", action: check).buttonStyle(BigButton()).disabled(text.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
    }

    private func check() {
        guard !text.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        listener.stop()
        outcome = Answer.matches(text, word.ko) ? .right : .wrong
    }

    private func listen() {
        if listener.isListening { listener.stop(); return }
        text = ""
        Task {
            await listener.start { Answer.matches($0, word.ko) } onAnswer: { heard in
                text = heard.first { Answer.matches($0, word.ko) } ?? heard[0]
                check()
            }
        }
    }
}

private struct PairCard: View {
    @Environment(TrainerModel.self) private var model
    let word: Word
    @State private var options: [Collocations.Option] = []
    @State private var chosen: Collocations.Option?

    private var answer: Collocations.Option? { word.collocations?.wrong }
    private var isRight: Bool { chosen?.ko == answer?.ko }

    var body: some View {
        Halves(fills: true) {
            PromptCard {
                Text("Which one doesn’t go with").font(.callout.weight(.medium)).foregroundStyle(Style.secondary)
                BigWord(word.ko)
                if chosen != nil, let answer {
                    Text(isRight ? "Correct" : "It was \(answer.ko)").font(.headline.bold()).foregroundStyle(isRight ? .black : Style.wrong)
                }
            }
        } second: {
            VStack(spacing: 10) {
                Grid(horizontalSpacing: 10, verticalSpacing: 10) {
                    ForEach(Array(stride(from: 0, to: options.count, by: 2)), id: \.self) { i in
                        GridRow { ForEach(options[i..<min(i + 2, options.count)], id: \.ko, content: button) }
                    }
                }
                if chosen != nil { Button("Next") { model.advance(repeating: !isRight) }.buttonStyle(BigButton()) }
            }
        }
        .onAppear { if options.isEmpty { options = word.collocations?.options.shuffled() ?? [] } }
    }

    private func button(_ option: Collocations.Option) -> some View {
        Button { chosen = option } label: {
            VStack(spacing: 2) {
                Text(option.ko)
                if chosen != nil { Text(option.en).font(.footnote.weight(.medium)) }
            }
        }
        .buttonStyle(BigButton(isMain: chosen != nil && option.ko == answer?.ko))
        .allowsHitTesting(chosen == nil)
    }
}

private struct UseCard: View {
    @Environment(TrainerModel.self) private var model
    let word: Word
    @State private var message = Openers.all.randomElement()!
    @State private var text = ""
    @State private var sent: String?
    @State private var feedback: Feedback?
    @State private var problem: String?
    @State private var isWaiting = false
    @FocusState private var isFocused: Bool

    var body: some View {
        Halves(fills: true) {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 4) {
                        bubble(message, isMine: false)
                        Button("Another message", systemImage: "arrow.clockwise") { Task { await newMessage() } }
                            .labelStyle(.iconOnly).foregroundStyle(Style.secondary).frame(width: 44, height: 44).contentShape(.rect)
                            .disabled(isWaiting || sent != nil).opacity(sent == nil ? 1 : 0)
                    }
                    if let sent { bubble(sent, isMine: true).frame(maxWidth: .infinity, alignment: .trailing) }
                    if isWaiting { ProgressView().padding(.vertical, 8) }
                    if let feedback { FeedbackView(feedback: feedback) }
                    if let problem { Text(problem).font(.callout.weight(.medium)).foregroundStyle(Style.wrong) }
                }
                .padding(Style.inset).frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(maxHeight: .infinity)
            .card()
        } second: {
            VStack(spacing: 10) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(word.ko).font(.title3.bold())
                    Text(word.en).font(.callout.weight(.medium)).foregroundStyle(Style.secondary).lineLimit(1)
                }
                TextField("Reply with this word", text: $text, axis: .vertical).lineLimit(1...4).focused($isFocused)
                    .font(.title3.weight(.medium)).tint(Style.accent).autocorrectionDisabled()
                    .padding(.horizontal, 20).padding(.vertical, 14).background(.white, in: .rect(cornerRadius: 28, style: .continuous))
                HStack(spacing: 10) {
                    Button(feedback == nil ? "Skip" : "Next") { model.advance(repeating: feedback?.score == .needsWork) }
                        .buttonStyle(BigButton(isMain: feedback != nil && isTextEmpty)).disabled(isWaiting)
                    Button(sent == nil ? "Reply" : "Try again") { Task { await reply() } }
                        .buttonStyle(BigButton(isMain: feedback == nil || !isTextEmpty)).disabled(isTextEmpty || isWaiting)
                }
            }
        }
    }

    private var isTextEmpty: Bool { text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    private func bubble(_ text: String, isMine: Bool) -> some View {
        Text(text).font(.title3.weight(.medium)).foregroundStyle(.black)
            .padding(.horizontal, 16).padding(.vertical, 11)
            .background(isMine ? Style.accent : Style.page, in: .rect(cornerRadius: 22, style: .continuous))
    }

    private func newMessage() async {
        isWaiting = true
        defer { isWaiting = false }
        do { message = try await Claude.message(for: word.ko, en: word.en); problem = nil }
        catch is CancellationError {} catch { problem = error.localizedDescription }
    }

    private func reply() async {
        let answer = text.trimmingCharacters(in: .whitespacesAndNewlines)
        isFocused = false
        isWaiting = true
        problem = nil
        let before = (sent, feedback)
        sent = answer; feedback = nil
        defer { isWaiting = false }
        do {
            let result = try await Claude.feedback(on: answer, to: message, ko: word.ko, en: word.en)
            feedback = result
            text = ""
            model.record(.init(ko: word.ko, en: word.en, text: answer, score: result.score))
        } catch {
            // The words stay in the box to send again
            (sent, feedback) = before
            if !(error is CancellationError) { problem = error.localizedDescription }
        }
    }
}

private struct FeedbackView: View {
    let feedback: Feedback

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.headline.bold())
            ForEach(feedback.points, id: \.self) { Text($0).font(.callout.weight(.medium)) }
            if !feedback.suggestion.isEmpty {
                VStack(alignment: .leading, spacing: 3) {
                    Text("More natural").note()
                    Text(feedback.suggestion).font(.title3.bold())
                    Text(feedback.suggestionEnglish).font(.subheadline.weight(.medium)).foregroundStyle(Style.secondary)
                }
                .padding(.top, 4)
            }
        }
        .foregroundStyle(.black)
    }

    private var title: String {
        switch feedback.score {
        case .great: "Great"
        case .good: "Good"
        case .needsWork: "Needs work"
        }
    }
}

// MARK: Summary

private struct DoneView: View {
    @Environment(TrainerModel.self) private var model
    @State private var story: Story?
    @State private var storyProblem: String?
    @State private var isWriting = false
    @State private var backup: BackupDocument?

    private var ratings: [String: Rating] { model.session?.ratings ?? [:] }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                PageTitle("Done")
                Halves {
                    VStack(spacing: 14) { summary; if model.needsBackup { backupCard } }
                } second: {
                    VStack(spacing: 14) {
                        if isWriting || story != nil || storyProblem != nil { storyCard }
                        Button("Finish") { model.closeSession() }.buttonStyle(BigButton())
                    }
                }
            }
            .padding(.horizontal, Style.margin).padding(.vertical, 8)
        }
        .scrollBounceBehavior(.basedOnSize)
        .backupExporter($backup)
        .task { await writeStory() }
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

    private var storyCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Your story").font(.headline.bold())
            if let story { StoryText(story: story) }
            else if let storyProblem {
                Text(storyProblem).font(.callout.weight(.medium)).foregroundStyle(Style.secondary)
                Button("Try again") { Task { await writeStory() } }.buttonStyle(BigButton(isMain: false, isOnCard: true))
            } else { ProgressView().frame(maxWidth: .infinity).padding(.vertical, 14) }
        }
        .padding(Style.inset).frame(maxWidth: .infinity, alignment: .leading).card()
    }

    private func writeStory() async {
        guard story == nil, !isWriting, model.hasKey, model.sentences.contains(where: { $0.score != .needsWork }) else { return }
        isWriting = true
        storyProblem = nil
        defer { isWriting = false }
        do { story = try await model.writeStory() }
        catch is CancellationError {} catch { storyProblem = error.localizedDescription }
    }
}

/// Messages to reply to, from the web app.
enum Openers {
    static let all = [
        "요즘 뭐 하고 있어?",
        "주말에 뭐 했어요?",
        "나 고민이 있어...",
        "그거 어땠어?",
        "한국어 왜 배워?",
        "요즘 무슨 드라마 봐?",
        "그 사람 어때?",
        "너무 힘들어...",
        "이거 해 본 적 있어?",
        "왜 그렇게 생각해?",
        "이번 주에 뭐 있었어?",
        "내일 뭐 할 거야?",
        "습관 같은 거 있어?",
        "요즘 놀란 적 있어?",
        "좋아하는 장소 있어?",
        "뭐 먹을 거야?",
        "그거 사 봤어? 어때?",
        "왜 이렇게 늦었어?",
        "뭐 추천해 줄 수 있어?",
        "나한테 할 말 없어?",
        "솔직히 말해 봐...",
        "그때 무슨 일이 있었어?",
        "처음부터 알았어?",
        "그런 적 있어?",
    ]
}
