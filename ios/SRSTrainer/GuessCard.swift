import LookupCore
import SwiftUI
import TrainerCore

/// One new word to work out from its Hanja.
struct GuessTask: Identifiable, Equatable {
    enum Kind { case pick, type, sentence
        /// Picking a meaning at first. Typing joins in after five solved words, sentences after fifteen.
        init(after solved: Int, hasSentence: Bool) {
            let kinds: [Kind] = solved < 5 ? [.pick] : solved < 15 ? [.pick, .type] : [.pick, .type, .sentence]
            let kind = kinds[solved % kinds.count]
            self = kind == .sentence && !hasSentence ? .pick : kind
        }
    }
    let guess: Hanja.Guess
    let kind: Kind
    let choices: [String]
    var id: String { guess.id }
}

struct GuessCard: View {
    @Environment(TrainerModel.self) private var model
    let task: GuessTask
    @State private var text = ""
    @State private var isWrong = false
    /// Nil until answered.
    @State private var isSolved: Bool?
    @State private var isAdded = false

    private var guess: Hanja.Guess { task.guess }

    var body: some View {
        Halves(fills: true) {
            if let isSolved {
                PromptCard { answer(isSolved) }
            } else {
                PromptCard { question }
            }
        } second: {
            VStack(spacing: 10) {
                if isSolved != nil { after } else if task.kind == .type { typing } else { picking }
            }
        }
    }

    // MARK: Question

    @ViewBuilder private var question: some View {
        switch task.kind {
        case .pick:
            BigWord(guess.ko)
            parts(guess.blocks)
        case .type:
            // Short, since the keyboard leaves little room on a closed iPhone Duo
            Meaning(guess.meaning)
            parts(guess.blocks, new: .hidden)
        case .sentence:
            sentenceText
            parts([guess.known])
        }
        hint
    }

    /// Left out of the answer, which has enough on it.
    private var hint: some View { Text("You know \(guess.known.sound) from \(guess.source).").note() }

    /// The same in the question and the answer.
    private var sentenceText: some View {
        Text(sentence).font(.title2.weight(.medium)).foregroundStyle(.black).lineSpacing(5)
    }

    private var sentence: AttributedString {
        var s = AttributedString(guess.sentence ?? guess.ko)
        if let range = s.range(of: guess.ko) { s[range].font = .title2.bold(); s[range].foregroundColor = Style.accent }
        return s
    }

    private enum NewBlock { case plain, hidden, marked }

    /// The blocks side by side. The new one's sound is part of the answer when the word has to be typed.
    private func parts(_ blocks: [Hanja.Block], new: NewBlock = .plain) -> some View {
        HStack(alignment: .top, spacing: 14) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { i, block in
                if i > 0 { Text("+").font(.title3.bold()).foregroundStyle(Style.secondary) }
                let isNew = block == guess.new, isMarked = isNew && new == .marked
                VStack(spacing: 3) {
                    Text(isNew && new == .hidden ? "?" : block.sound).font(.title3.bold()).foregroundStyle(isMarked ? Style.accent : .black)
                    Text(block.character).font(.body.weight(.medium)).foregroundStyle(isMarked ? Style.accent : Style.secondary)
                    Text(block.meaning ?? "").font(.callout.weight(.medium)).foregroundStyle(isMarked ? Style.accent : new == .marked ? Style.secondary : .black)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.vertical, 6)
    }

    private var picking: some View {
        Group {
            Grid(horizontalSpacing: 10, verticalSpacing: 10) {
                ForEach(Array(stride(from: 0, to: task.choices.count, by: 2)), id: \.self) { i in
                    GridRow {
                        ForEach(task.choices[i..<min(i + 2, task.choices.count)], id: \.self) { choice in
                            Button(choice) { finish(choice == guess.meaning) }.buttonStyle(BigButton(isMain: false))
                        }
                    }
                }
            }
            skip
        }
    }

    private var typing: some View {
        Group {
            KoreanField(text: $text, placeholder: "Type it in Korean", size: 20, returnKey: .go, onSubmit: check)
                .padding(.horizontal, 20).frame(minHeight: 56)
                .overlay(alignment: .trailing) {
                    if isWrong { Text("Not quite").font(.callout.bold()).foregroundStyle(Style.wrong).padding(.trailing, 20).allowsHitTesting(false) }
                }
                .background(.white, in: .capsule)
                .onChange(of: text) { if !text.isEmpty { isWrong = false } }
            HStack(spacing: 10) {
                Button("Show answer") { finish(false) }.buttonStyle(BigButton(isMain: false))
                Button("Check", action: check).buttonStyle(BigButton()).disabled(text.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
    }

    private var skip: some View {
        Button("Skip") { model.nextGuess(solved: false) }.font(.callout.weight(.medium)).foregroundStyle(Style.secondary).frame(minHeight: 44).buttonStyle(.plain)
    }

    private func check() {
        guard !text.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        if Answer.matches(text, guess.ko) { finish(true) } else { isWrong = true }
    }

    private func finish(_ solved: Bool) { withAnimation(.snappy) { isSolved = solved } }

    // MARK: Answer

    @ViewBuilder private func answer(_ solved: Bool) -> some View {
        if task.kind == .sentence {
            // The sentence stays on top, as in the question, and leads down to the word
            sentenceText
            if let translation = guess.translation { Text(translation).font(.callout.weight(.medium)).foregroundStyle(Style.secondary).padding(.top, 7) }
            parts(guess.blocks, new: .marked)
            BigWord(guess.ko)
            Meaning(guess.meaning)
        } else {
            BigWord(guess.ko)
            Meaning(guess.meaning)
            parts(guess.blocks, new: .marked)
        }
        if solved { Label("You worked it out", systemImage: "checkmark").font(.headline.bold()).foregroundStyle(Style.right) }
    }

    private var after: some View {
        HStack(spacing: 10) {
            Button(isAdded ? "Added" : "Add to my words") {
                isAdded = model.change { $0.add(guess.ko, guess.meaning, on: model.today) }
            }
            .buttonStyle(BigButton(isMain: false)).disabled(isAdded)
            Button("Next") { model.nextGuess(solved: isSolved == true) }.buttonStyle(BigButton())
        }
    }
}
