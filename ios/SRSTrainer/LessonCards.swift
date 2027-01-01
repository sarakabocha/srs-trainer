import SwiftUI
import TrainerCore

/// A scene with this week's words left out, and a bank to fill them from.
struct SceneCard: View {
    @Environment(TrainerModel.self) private var model
    @Environment(\.horizontalSizeClass) private var width
    let scene: TrainerCore.Scene
    /// Kept from the first appearance, or it would be shuffled again.
    @State private var bank: [String]
    /// The place in the bank of the word in each blank.
    @State private var filled: [Int?]
    @State private var current: Int? = 0
    @State private var isChecked = false
    @State private var isSolved = false
    @State private var isLogged = false
    @State private var reader = Reader()

    init(scene: TrainerCore.Scene, bank: [String]) {
        self.scene = scene
        _bank = State(initialValue: bank)
        _filled = State(initialValue: Array(repeating: nil, count: scene.answers.count))
    }

    var body: some View {
        Halves(fills: true) {
            text
        } second: {
            VStack(spacing: 10) {
                if isSolved {
                    HStack(spacing: 10) {
                        HearButton(reader: reader, lines: scene.lines.map { ($0.speaker, Blanks.plain($0.ko)) })
                        Button(model.isOnlyScene ? "Done" : "Next") { reader.stop(); model.finishScene(scene) }.buttonStyle(BigButton())
                    }
                } else if isChecked {
                    Text("The red ones don’t fit there.").note()
                    HStack(spacing: 10) {
                        Button("Show answers") { solve() }.buttonStyle(BigButton(isMain: false))
                        Button("Try again", action: clearWrong).buttonStyle(BigButton())
                    }
                } else {
                    LazyVGrid(columns: columns, spacing: 8) {
                        ForEach(bank.indices, id: \.self) { i in
                            Button(bank[i]) { place(i) }.buttonStyle(Chip()).disabled(filled.contains(i))
                        }
                    }
                    Button("Check", action: check).buttonStyle(BigButton()).disabled(filled.contains(nil))
                }
            }
        }
        .onDisappear { reader.stop() }
    }

    /// On the open iPhone Duo a few words share the whole width, instead of leaving the end of the row empty.
    private var columns: [GridItem] {
        width == .regular
            ? Array(repeating: GridItem(.flexible(), spacing: 8), count: min(max(bank.count, 1), 6))
            : [GridItem(.adaptive(minimum: 92), spacing: 8)]
    }

    private var text: some View {
        ScrollViewReader { scroll in
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text(scene.title).font(.headline.bold())
                    ForEach(scene.lines.indices, id: \.self) { i in
                        VStack(alignment: .leading, spacing: 4) {
                            if !scene.lines[i].speaker.isEmpty { Text(scene.lines[i].speaker).note() }
                            Text(korean(i)).font(.title3.weight(.medium)).lineSpacing(7).foregroundStyle(.black)
                                .accessibilityLabel(spoken(i))
                            Text(scene.lines[i].en).font(.callout).foregroundStyle(Style.secondary)
                        }
                        .id(i)
                    }
                }
                .padding(Style.inset).frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollBounceBehavior(.basedOnSize)
            .onChange(of: current) { if let current { withAnimation { scroll.scrollTo(line(of: current), anchor: .center) } } }
            .onChange(of: isSolved) { if let line = scene.lines.indices.first(where: { found($0) != nil }) { withAnimation { scroll.scrollTo(line, anchor: .center) } } }
        }
        .frame(maxHeight: .infinity)
        .card()
        .environment(\.openURL, OpenURLAction { url in
            if let i = Int(url.lastPathComponent), !isChecked, !isSolved { filled[i] = nil; current = i }
            return .handled
        })
    }

    /// The number of the first blank in a line.
    private func first(in line: Int) -> Int { scene.lines[..<line].reduce(0) { $0 + $1.words.count } }
    private func line(of blank: Int) -> Int { scene.lines.indices.last { first(in: $0) <= blank && !scene.lines[$0].words.isEmpty } ?? 0 }

    private func korean(_ line: Int) -> AttributedString {
        var out = AttributedString(), blank = first(in: line)
        for part in scene.lines[line].parts {
            guard part.isBlank else { out += AttributedString(part.text); continue }
            let word = isSolved ? part.text : filled[blank].map { bank[$0] }
            var piece = word.map { AttributedString($0) } ?? .blank(blank == current ? Style.accent : Style.secondary)
            piece.font = .title3.bold()
            if word != nil {
                piece.foregroundColor = isChecked && !isRight(blank) ? Style.wrong : Style.accent
            } else if blank == current {
                piece.backgroundColor = Style.accent.opacity(0.2)
            }
            if !isSolved { piece.link = URL(string: "blank://b/\(blank)") }
            out += piece
            blank += 1
        }
        // The week's grammar, once the scene is whole
        if isSolved, let found = found(line), let range = out.range(of: found) {
            out[range].backgroundColor = Style.accent.opacity(0.2)
            out[range].font = .title3.bold()
        }
        return out
    }

    /// The week's pattern, if this line uses it.
    private func found(_ line: Int) -> String? {
        Pattern.all.first { $0.id == scene.pattern }?.found(in: Blanks.plain(scene.lines[line].ko))
    }

    private func spoken(_ line: Int) -> String {
        var blank = first(in: line)
        return scene.lines[line].parts.map { part in
            guard part.isBlank else { return part.text }
            defer { blank += 1 }
            return isSolved ? part.text : filled[blank].map { bank[$0] } ?? "blank"
        }.joined()
    }

    private func isRight(_ blank: Int) -> Bool { filled[blank].map { bank[$0] == scene.answers[blank] } ?? false }

    private func place(_ i: Int) {
        guard let blank = current ?? filled.firstIndex(of: nil) else { return }
        filled[blank] = i
        // On to the next empty one, then back to any left behind
        current = filled.indices.first { $0 > blank && filled[$0] == nil } ?? filled.firstIndex(of: nil)
    }

    private func check() {
        if filled.indices.allSatisfy(isRight) { solve(); return }
        withAnimation(.snappy) { isChecked = true }
        // Only the first try says what isn't known
        guard !isLogged else { return }
        isLogged = true
        let words = scene.lines.flatMap(\.words)
        for (i, place) in filled.enumerated() where !isRight(i) && i < words.count {
            model.log(words[i], .sentence, typed: place.map { bank[$0] }, answer: scene.answers[i])
        }
    }

    private func solve() { withAnimation(.snappy) { isChecked = false; isSolved = true; current = nil } }

    private func clearWrong() {
        for i in filled.indices where !isRight(i) { filled[i] = nil }
        isChecked = false
        current = filled.firstIndex(of: nil)
    }
}

extension AttributedString {
    /// An empty line to fill in. Letters no one can see, since a line of text drops the spaces at its ends.
    static func blank(_ color: Color, width: Int = 3) -> AttributedString {
        var out = AttributedString(String(repeating: "m", count: width) + "\u{2060}") // the last one keeps the particle on the same line
        out.foregroundColor = .clear
        out.underlineStyle = Text.LineStyle(pattern: .solid, color: color)
        return out
    }
}

/// A word in the bank.
struct Chip: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.headline.bold()).foregroundStyle(.black).lineLimit(1).minimumScaleFactor(0.6)
            .padding(.horizontal, 10).frame(maxWidth: .infinity, minHeight: 46).background(.white, in: .capsule).contentShape(.capsule)
            .opacity(!isEnabled ? 0.3 : configuration.isPressed ? 0.6 : 1)
    }
}

struct HearButton: View {
    let reader: Reader
    let lines: [(speaker: String, text: String)]
    var body: some View {
        Button(reader.isReading ? "Stop" : "Hear it", systemImage: reader.isReading ? "stop.fill" : "speaker.wave.2.fill") {
            if reader.isReading { reader.stop() } else { reader.read(lines) }
        }
        .buttonStyle(BigButton(isMain: false))
    }
}

/// A new sentence with the word left out.
struct SentenceCard: View {
    @Environment(TrainerModel.self) private var model
    let word: Word
    /// Stays the same while the card is up, even if new sentences arrive.
    @State private var sentence: PracticeSentence
    @State private var text = ""
    @State private var result: PracticeSentence.Check?
    @State private var isMissed = false
    /// One miss a card, with the first wrong answer.
    @State private var isLogged = false
    @State private var reader = Reader()

    init(word: Word, sentence: PracticeSentence) {
        self.word = word
        _sentence = State(initialValue: sentence)
    }

    private var isOver: Bool { isMissed || result == .right }

    var body: some View {
        Halves(fills: true) {
            PromptCard {
                Text(marked(sentence.ko, blank: !isOver)).font(.title2.weight(.medium)).foregroundStyle(.black).lineSpacing(5)
                    .accessibilityLabel(Blanks.parts(of: sentence.ko).map { $0.isBlank && !isOver ? "blank" : $0.text }.joined())
                // Which form is wanted, without saying which word
                if !isOver, sentence.isConjugated(word.ko) {
                    HStack(spacing: 8) {
                        if let ending = sentence.ending(of: word.ko) {
                            Text("Ending").font(.subheadline.weight(.medium)).foregroundStyle(Style.secondary)
                            Text(ending).font(.headline.bold()).foregroundStyle(.black)
                        } else { Text("Not in its basic form").font(.subheadline.weight(.medium)).foregroundStyle(Style.secondary) }
                    }
                    .padding(.horizontal, 20).padding(.vertical, 9).background(Style.page, in: .capsule).accessibilityElement(children: .combine)
                }
                if isOver {
                    Text(marked(sentence.en, blank: false)).font(.callout.weight(.medium)).foregroundStyle(Style.secondary).transition(.opacity)
                }
                if result == .right { Label("Correct", systemImage: "checkmark").font(.headline.bold()).foregroundStyle(Style.right) }
            }
        } second: {
            if isOver {
                HStack(spacing: 10) {
                    HearButton(reader: reader, lines: [("", Blanks.plain(sentence.ko))])
                    Button("Next") { reader.stop(); model.finishSentence(word, sentence, missed: isMissed) }.buttonStyle(BigButton())
                }
            } else {
                VStack(spacing: 10) {
                    KoreanField(text: $text, placeholder: "Type the missing word", size: 20, returnKey: .go, onSubmit: check)
                        .padding(.horizontal, 20).frame(minHeight: 56)
                        .overlay(alignment: .trailing) {
                            if let problem { Text(problem).font(.callout.bold()).foregroundStyle(Style.wrong).padding(.trailing, 20).allowsHitTesting(false) }
                        }
                        .background(.white, in: .capsule)
                        .onChange(of: text) { if !text.isEmpty { result = nil } }
                    HStack(spacing: 10) {
                        Button("Show answer") { log(nil); withAnimation(.snappy) { isMissed = true } }.buttonStyle(BigButton(isMain: false))
                        Button("Check", action: check).buttonStyle(BigButton()).disabled(text.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
            }
        }
        .onDisappear { reader.stop() }
    }

    private var problem: String? {
        switch result {
        case .wrong: "Not quite"
        case .otherForm: "Right word, other form"
        default: nil
        }
    }

    private func check() {
        guard !text.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        withAnimation(.snappy) { result = sentence.check(text, word: word.ko) }
        if result == .wrong { log(text) }
    }

    private func log(_ typed: String?) {
        if !isLogged { model.log(word.ko, .sentence, typed: typed, answer: sentence.answer) }
        isLogged = true
    }

    private func marked(_ text: String, blank: Bool) -> AttributedString {
        Blanks.parts(of: text).reduce(into: AttributedString()) { out, part in
            var piece = part.isBlank && blank ? .blank(Style.accent) : AttributedString(part.text)
            if part.isBlank && !blank { piece.foregroundColor = Style.accent }
            out += piece
        }
    }
}
