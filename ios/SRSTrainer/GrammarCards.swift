import SwiftUI
import TrainerCore

/// What the pattern means, how it attaches, and an example.
private struct PatternInfo: View {
    let pattern: Pattern

    var body: some View {
        VStack(spacing: 14) {
            VStack(spacing: 6) {
                Text(pattern.title).font(.title.bold()).foregroundStyle(.black)
                Text(pattern.meaning).font(.title3.bold()).foregroundStyle(Style.accent)
            }
            Text(pattern.use).font(.callout.weight(.medium)).foregroundStyle(Style.secondary)
            Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 12) {
                ForEach(pattern.models, id: \.self) { verb in
                    GridRow {
                        Text(verb).foregroundStyle(Style.secondary)
                        Image(systemName: "arrow.right").font(.footnote.bold()).foregroundStyle(Style.secondary).accessibilityLabel("becomes")
                        Text(pattern.example(verb)).bold().foregroundStyle(.black)
                    }
                }
            }
            .font(.body.weight(.medium))
            .padding(.horizontal, 18).padding(.vertical, 14).frame(maxWidth: .infinity, alignment: .leading).background(Style.page, in: .rect(cornerRadius: 20, style: .continuous))
            VStack(spacing: 6) {
                Text(example).font(.title3.weight(.medium)).foregroundStyle(.black).lineSpacing(5)
                Text(pattern.en).font(.callout.weight(.medium)).foregroundStyle(Style.secondary)
            }
        }
        .multilineTextAlignment(.center)
    }

    private var example: AttributedString {
        Blanks.parts(of: pattern.ko).reduce(into: AttributedString()) { out, part in
            var piece = AttributedString(part.text)
            if part.isBlank { piece.foregroundColor = Style.accent; piece.font = .title3.bold() }
            out += piece
        }
    }
}

/// The week's pattern, before its first scene.
struct PatternCard: View {
    @Environment(TrainerModel.self) private var model
    let pattern: Pattern

    var body: some View {
        Halves(fills: true) {
            PromptCard { PatternInfo(pattern: pattern) }
        } second: {
            HStack(spacing: 10) {
                Link("Read Lesson \(pattern.lesson)", destination: pattern.link).buttonStyle(BigButton(isMain: false)).accessibilityHint("Opens howtostudykorean.com")
                Button("Got it") { model.meetPattern(); model.advance() }.buttonStyle(BigButton())
            }
        }
    }
}

/// A pattern of the plan: what it means, its lesson, more practice and the sentences so far. The ones ahead can only be read.
struct PatternScreen: View {
    @Environment(TrainerModel.self) private var model
    /// Nil for this week's.
    var chosen: Pattern?
    @State private var reader = Reader()

    private var pattern: Pattern { chosen ?? model.library.pattern }
    private var isCurrent: Bool { pattern == model.library.pattern }
    private var title: String { isCurrent ? "This week’s grammar" : "Week \((Pattern.all.firstIndex(of: pattern) ?? 0) + 1)" }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                PageTitle(title)
                PatternInfo(pattern: pattern).padding(Style.inset).card()
                lesson
                if isCurrent || model.library.stage(of: pattern) == .done {
                    practice
                    sentences
                } else {
                    Text("You can practice this one when its week comes.").note().frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, Style.margin).padding(.vertical, 8)
            .frame(maxWidth: 720).frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .page()
        .onAppear { if isCurrent { model.meetPattern() } }
        .onDisappear { reader.stop() }
    }

    private var lesson: some View {
        Link(destination: pattern.link) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Read more: Lesson \(pattern.lesson)").font(.headline.bold()).foregroundStyle(.black)
                    Text("howtostudykorean.com").note()
                }
                Spacer()
                Image(systemName: "arrow.up.right").font(.footnote.bold()).foregroundStyle(Style.secondary)
            }
            .padding(.horizontal, Style.inset).padding(.vertical, 18).contentShape(.rect)
        }
        .buttonStyle(.plain).card()
    }

    @ViewBuilder private var practice: some View {
        let count = model.library.drills(of: pattern).count, isWriting = model.isWritingDrills(pattern)
        if count > 0 { Button("Practice") { reader.stop(); model.startDrills(pattern) }.buttonStyle(BigButton()) }
        if isWriting {
            HStack(spacing: 10) { ProgressView(); Text("Writing sentences takes about a minute").note() }.frame(maxWidth: .infinity, minHeight: 44)
        } else if !model.hasKey {
            if count == 0 { Text("Practice sentences need a Claude API key. You can add one in Settings.").note().frame(maxWidth: .infinity) }
        } else if model.lacksDrills(pattern) {
            Button(count == 0 ? "Write sentences" : "Write more sentences") { Task { await model.writeDrills(pattern) } }.buttonStyle(BigButton(isMain: count == 0))
        }
        if let problem = model.drillProblem(pattern), !isWriting { Text(problem).note().frame(maxWidth: .infinity) }
    }

    @ViewBuilder private var sentences: some View {
        let done = model.library.practiced(pattern)
        if !done.isEmpty {
            LazyVStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("Sentences you’ve practiced").font(.headline.bold())
                    Spacer()
                    Text("\(done.count)").note()
                }
                .padding(.horizontal, Style.inset).padding(.vertical, 14)
                ForEach(done) { drill in
                    RowDivider()
                    Button { reader.read([("", drill.plain)]) } label: {
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(marked(drill.ko)).font(.body.weight(.medium)).foregroundStyle(.black)
                                Text(drill.en).font(.subheadline.weight(.medium)).foregroundStyle(Style.secondary)
                                if drill.missed != nil { Text("Missed last time").font(.footnote.bold()).foregroundStyle(Style.wrong) }
                            }
                            .multilineTextAlignment(.leading)
                            Spacer(minLength: 0)
                            Image(systemName: "speaker.wave.2").font(.footnote.bold()).foregroundStyle(Style.secondary).accessibilityHidden(true)
                        }
                        .padding(.horizontal, Style.inset).padding(.vertical, 12).contentShape(.rect)
                    }
                    .buttonStyle(.plain).accessibilityHint("Reads it aloud")
                }
            }
            .padding(.vertical, 8).card()
        }
    }
}

/// The marked part in the accent color.
private func marked(_ ko: String) -> AttributedString {
    Blanks.parts(of: ko).reduce(into: AttributedString()) { out, part in
        var piece = AttributedString(part.text)
        if part.isBlank { piece.foregroundColor = Style.accent; piece.font = .body.bold() }
        out += piece
    }
}

/// How much of the plan is done, with the week under way in a lighter color.
struct PlanBar: View {
    @Environment(TrainerModel.self) private var model
    var body: some View {
        let done = model.library.patternsDone, all = Double(Pattern.all.count)
        GeometryReader { space in
            ZStack(alignment: .leading) {
                Capsule().fill(Style.page)
                Capsule().fill(Style.accent.opacity(0.35)).frame(width: space.size.width * min(Double(done + 1) / all, 1))
                if done > 0 { Capsule().fill(Style.accent).frame(width: space.size.width * Double(done) / all) }
            }
        }
        .frame(height: 10).accessibilityHidden(true)
    }
}

/// Every week of grammar, and how far along they are.
struct PlanScreen: View {
    @Environment(TrainerModel.self) private var model
    @State private var hasScrolled = false

    var body: some View {
        ScrollViewReader { scroll in
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    PageTitle("\(Pattern.all.count)-week plan")
                    progress
                    ForEach(Array(stride(from: 0, to: Pattern.all.count, by: 12)), id: \.self) { start in
                        weeks(start..<min(start + 12, Pattern.all.count))
                    }
                }
                .padding(.horizontal, Style.margin).padding(.vertical, 8)
                .frame(maxWidth: 720).frame(maxWidth: .infinity)
            }
            // Further on, this week would be out of sight
            .onAppear {
                guard !hasScrolled, (Pattern.all.firstIndex(of: model.library.pattern) ?? 0) > 6 else { return }
                hasScrolled = true
                scroll.scrollTo(model.library.pattern.id, anchor: .center)
            }
        }
        .page()
    }

    private func weeks(_ range: Range<Int>) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Weeks \(range.lowerBound + 1)–\(range.upperBound)").font(.headline.bold()).padding(.horizontal, Style.inset).padding(.vertical, 14).accessibilityAddTraits(.isHeader)
            ForEach(range, id: \.self) { i in
                RowDivider()
                NavigationLink(value: TodayScreen.Place.pattern(Pattern.all[i].id)) { row(Pattern.all[i], week: i + 1) }.buttonStyle(.plain).id(Pattern.all[i].id)
            }
        }
        .padding(.vertical, 8).card()
    }

    private var progress: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text("\(model.library.patternsDone) of \(Pattern.all.count)").font(.largeTitle.bold()).foregroundStyle(Style.accent)
                Text("patterns done").font(.callout.weight(.medium)).foregroundStyle(Style.secondary)
            }
            PlanBar()
            if let next { Text(next).note() }
        }
        .padding(Style.inset).frame(maxWidth: .infinity, alignment: .leading).card()
    }

    private var next: String? {
        if model.library.patternsDone == Pattern.all.count { return "You’ve finished the plan. Every pattern stays here to practice." }
        if let day = model.library.nextPatternDay(after: model.today) { return "The next pattern comes \(Friendly.day(day, from: model.today))." }
        return nil
    }

    private func row(_ pattern: Pattern, week: Int) -> some View {
        let stage = model.library.stage(of: pattern), isCurrent = pattern == model.library.pattern
        return HStack(spacing: 14) {
            ZStack {
                Circle().fill(stage == .done ? Style.accent : Style.page)
                if stage == .current { Circle().strokeBorder(Style.accent, lineWidth: 2.5) }
                if stage == .done { Image(systemName: "checkmark").font(.footnote.bold()) } else { Text("\(week)").font(.subheadline.bold()).monospacedDigit() }
            }
            .foregroundStyle(stage == .ahead ? Style.secondary : .black).frame(width: 36, height: 36).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(pattern.title).font(.headline.bold()).foregroundStyle(stage == .ahead ? Style.secondary : .black)
                Text(pattern.meaning).font(.subheadline.weight(.medium)).foregroundStyle(Style.secondary)
                if let note = note(pattern, isCurrent: isCurrent) { Text(note).font(.footnote.bold()).foregroundStyle(.black) }
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.footnote.bold()).foregroundStyle(Style.secondary)
        }
        .padding(.horizontal, Style.inset).padding(.vertical, 12).contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Week \(week), \(pattern.title), \(pattern.meaning), \(stage == .done ? "done" : stage == .current ? "in progress" : "not started")\(note(pattern, isCurrent: isCurrent).map { ", " + $0 } ?? "")")
    }

    private func note(_ pattern: Pattern, isCurrent: Bool) -> String? {
        let practiced = model.library.practiced(pattern), missed = practiced.count { $0.missed != nil }
        let parts = [isCurrent ? "This week" : nil, practiced.isEmpty ? nil : "\(practiced.count) \(practiced.count == 1 ? "sentence" : "sentences")", missed == 0 ? nil : "\(missed) to review"]
        let text = parts.compactMap { $0 }.joined(separator: " · ")
        return text.isEmpty ? nil : text
    }
}

/// A sentence with the verb's form, or the whole pattern, left out.
struct DrillCard: View {
    @Environment(TrainerModel.self) private var model
    let drill: Drill
    let kind: Drill.Kind
    @State private var text = ""
    @State private var isAnswered = false
    @State private var isShown = false
    @State private var reader = Reader()

    /// Nil until answered. Goes by the text on screen, since the last key can arrive after a tap on Check.
    private var isRight: Bool? { isAnswered ? !isShown && drill.isRight(text, kind) : nil }

    var body: some View {
        Halves(fills: true) {
            PromptCard {
                PatternName(drill: drill)
                if isRight == nil { Text(drill.situation).font(.callout.weight(.medium)).foregroundStyle(Style.secondary) }
                Text(sentence).font(.title2.weight(.medium)).foregroundStyle(.black).lineSpacing(5).accessibilityLabel(spoken)
                Text(drill.en).font(.callout.weight(.medium)).foregroundStyle(Style.secondary)
                if let isRight {
                    DrillAnswer(drill: drill, answer: drill.answer(kind), typed: isRight || isShown ? nil : text, isRight: isRight)
                } else {
                    Text(drill.verb).font(.headline.bold()).foregroundStyle(.black)
                        .padding(.horizontal, 24).padding(.vertical, 9).background(Style.page, in: .capsule)
                }
            }
        } second: {
            if let isRight {
                AfterDrill(drill: drill, isRight: isRight, reader: reader)
            } else {
                VStack(spacing: 10) {
                    KoreanField(text: $text, placeholder: kind == .form ? "Type the missing word" : "Type it with the pattern", size: 20, returnKey: .go, onSubmit: check)
                        .padding(.horizontal, 20).frame(minHeight: 56).background(.white, in: .capsule)
                    HStack(spacing: 10) {
                        Button("Show answer") { withAnimation(.snappy) { (isShown, isAnswered) = (true, true) } }.buttonStyle(BigButton(isMain: false))
                        Button("Check", action: check).buttonStyle(BigButton()).disabled(text.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
            }
        }
        .onDisappear { reader.stop() }
    }

    private var sentence: AttributedString {
        drill.parts(kind).reduce(into: AttributedString()) { out, part in
            switch part {
            case .text(let text): out += AttributedString(text)
            case .blank:
                guard isRight != nil else { out += .blank(Style.accent, width: kind == .form ? 4 : 7); return }
                var piece = AttributedString(drill.answer(kind))
                piece.foregroundColor = Style.accent
                piece.font = .title2.bold()
                out += piece
            }
        }
    }
    private var spoken: String {
        isRight != nil ? drill.plain : drill.parts(kind).map { if case .text(let text) = $0 { text } else { "blank" } }.joined()
    }

    private func check() {
        guard isRight == nil, !text.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        withAnimation(.snappy) { isAnswered = true }
    }
}

/// The whole sentence, put together from its words. One piece is a wrong form.
struct BuildCard: View {
    @Environment(TrainerModel.self) private var model
    let drill: Drill
    @State private var bank: [String]
    /// Places in the bank, in the order they stand on the card.
    @State private var chosen: [Int] = []
    /// Where each piece stands among the others, to tell which ones a dragged piece has passed.
    @State private var frames: [Int: CGRect] = [:]
    /// Goes back to nil by itself, even if the drag is interrupted.
    @GestureState(resetTransaction: Transaction(animation: .snappy)) private var dragged: Dragged?
    @State private var isRight: Bool?
    @State private var reader = Reader()

    init(drill: Drill) {
        self.drill = drill
        _bank = State(initialValue: (drill.pieces + [drill.decoy].compactMap { $0 }).shuffled())
    }

    private struct Dragged {
        let piece: Int
        /// Where in the piece the finger is.
        let grip: CGSize
        var corner: CGPoint
    }

    private var built: String { chosen.map { bank[$0] }.joined(separator: " ") }

    var body: some View {
        Halves(fills: true) {
            PromptCard {
                PatternName(drill: drill)
                if isRight == nil { Text(drill.situation).font(.callout.weight(.medium)).foregroundStyle(Style.secondary) }
                if let isRight {
                    Text(isRight ? built : drill.plain).font(.title2.weight(.medium)).foregroundStyle(.black).lineSpacing(5)
                    Text(drill.en).font(.callout.weight(.medium)).foregroundStyle(Style.secondary)
                    DrillAnswer(drill: drill, answer: drill.plain, typed: isRight ? nil : built, isRight: isRight)
                } else {
                    Text(drill.en).font(.headline.bold()).foregroundStyle(.black)
                    Flow {
                        ForEach(chosen, id: \.self) { i in
                            placed(i)
                        }
                        if chosen.isEmpty {
                            Capsule().fill(Style.accent.opacity(0.15)).overlay { Capsule().strokeBorder(Style.accent, style: .init(lineWidth: 1.5, dash: [4, 4])) }
                                .frame(width: 72, height: 44).accessibilityHidden(true)
                        }
                    }
                    .coordinateSpace(.named("built"))
                    Text("Tap the pieces in order. One doesn’t belong.").note()
                }
            }
        } second: {
            if let isRight {
                AfterDrill(drill: drill, isRight: isRight, reader: reader)
            } else {
                VStack(spacing: 10) {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 8)], spacing: 8) {
                        ForEach(bank.indices, id: \.self) { i in
                            Button(bank[i]) { withAnimation(.snappy) { chosen.append(i) } }.buttonStyle(Chip())
                                .disabled(chosen.contains(i))
                        }
                    }
                    HStack(spacing: 10) {
                        Button("Show answer") { chosen = []; finish(false) }.buttonStyle(BigButton(isMain: false))
                        Button("Check") { finish(drill.isRight(built, .build)) }.buttonStyle(BigButton()).disabled(chosen.isEmpty)
                    }
                }
            }
        }
        .onDisappear { reader.stop() }
    }

    /// Tapping takes it out, dragging moves it.
    private func placed(_ i: Int) -> some View {
        let isDragged = dragged?.piece == i
        return Button(bank[i]) { withAnimation(.snappy) { chosen.removeAll { $0 == i } } }
            .buttonStyle(Piece())
            .shadow(color: .black.opacity(isDragged ? 0.2 : 0), radius: 6, y: 2)
            .highPriorityGesture(drag(i))
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("built")) } action: { frames[i] = $0 }
            .layoutValue(key: Flow.Corner.self, value: isDragged ? dragged?.corner : nil)
            .zIndex(isDragged ? 1 : 0)
            .accessibilityHint("Takes it out")
            .accessibilityAction(named: "Move earlier") { shift(i, by: -1) }
            .accessibilityAction(named: "Move later") { shift(i, by: 1) }
    }

    private func drag(_ i: Int) -> some Gesture {
        DragGesture(minimumDistance: 6, coordinateSpace: .named("built"))
            .updating($dragged) { value, state, _ in
                let start = frames[i]?.origin ?? value.startLocation
                let grip = state?.grip ?? CGSize(width: value.startLocation.x - start.x, height: value.startLocation.y - start.y)
                state = Dragged(piece: i, grip: grip, corner: CGPoint(x: value.location.x - grip.width, y: value.location.y - grip.height))
            }
            .onChanged { value in
                guard chosen.contains(i) else { return }
                let finger = value.location
                var order = chosen.filter { $0 != i }
                // In front of it are the rows above, and in its own row the pieces whose middle it has passed
                let place = order.count { other in
                    guard let frame = frames[other] else { return false }
                    return frame.maxY < finger.y || (frame.minY <= finger.y && frame.midX < finger.x)
                }
                order.insert(i, at: place)
                if order != chosen { withAnimation(.snappy) { chosen = order } }
            }
    }

    private func shift(_ i: Int, by step: Int) {
        guard let from = chosen.firstIndex(of: i), chosen.indices.contains(from + step) else { return }
        withAnimation(.snappy) { chosen.swapAt(from, from + step) }
    }

    private func finish(_ right: Bool) { withAnimation(.snappy) { isRight = right } }
}

private struct PatternName: View {
    let drill: Drill
    var body: some View {
        if let pattern = Pattern.all.first(where: { $0.id == drill.pattern }) { Text(pattern.title).font(.subheadline.bold()).foregroundStyle(Style.secondary) }
    }
}

/// Whether it was right, and the rule behind the form.
private struct DrillAnswer: View {
    let drill: Drill
    let answer: String
    /// What was typed, if it was wrong. Empty when the answer was asked for.
    let typed: String?
    let isRight: Bool

    var body: some View {
        if isRight { Label("Correct", systemImage: "checkmark").font(.headline.bold()).foregroundStyle(Style.right) }
        VStack(alignment: .leading, spacing: 8) {
            if let typed, !typed.isEmpty {
                line("You wrote", typed, Style.wrong)
                line("It’s", answer, .black)
            }
            Text(drill.rule).font(.subheadline.weight(.medium)).foregroundStyle(Style.secondary)
        }
        .multilineTextAlignment(.leading)
        .padding(18).frame(maxWidth: .infinity, alignment: .leading).background(Style.page, in: .rect(cornerRadius: 20, style: .continuous))
        .padding(.top, 14)
        if !isRight { Text("It comes back at the end of this round, and again tomorrow.").note() }
    }

    private func line(_ title: String, _ text: String, _ color: Color) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.subheadline.weight(.medium)).foregroundStyle(Style.secondary)
            Spacer()
            Text(text).font(.headline.bold()).foregroundStyle(color).multilineTextAlignment(.trailing)
        }
    }
}

private struct AfterDrill: View {
    @Environment(TrainerModel.self) private var model
    let drill: Drill
    let isRight: Bool
    let reader: Reader
    var body: some View {
        HStack(spacing: 10) {
            HearButton(reader: reader, lines: [("", drill.plain)])
            Button("Next") { reader.stop(); model.finishDrill(drill, missed: !isRight) }.buttonStyle(BigButton())
        }
    }
}

/// The forms of the round side by side.
struct DrillResults: View {
    @Environment(TrainerModel.self) private var model

    var body: some View {
        let results = model.drillResults
        Halves(fills: true) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text("\(results.count { $0.isRight }) of \(results.count)").font(.largeTitle.bold()).foregroundStyle(Style.accent)
                        Text("right the first time").font(.callout.weight(.medium)).foregroundStyle(Style.secondary)
                    }
                    .padding(.horizontal, Style.inset).padding(.bottom, 14)
                    ForEach(results, id: \.drill.id) { result in
                        RowDivider()
                        HStack(spacing: 12) {
                            Text(result.drill.verb).font(.body.weight(.medium)).foregroundStyle(Style.secondary).frame(maxWidth: .infinity, alignment: .leading)
                            Text(result.drill.answer(result.drill.usual)).font(.headline.bold()).foregroundStyle(.black).frame(maxWidth: .infinity, alignment: .leading)
                            // As wide in every row, so the forms line up
                            Text("tomorrow").note().opacity(result.isRight ? 0 : 1).accessibilityLabel(result.isRight ? "Right" : "Comes back tomorrow")
                                .overlay(alignment: .trailing) {
                                    if result.isRight { Image(systemName: "checkmark").font(.headline.bold()).foregroundStyle(Style.right).accessibilityHidden(true) }
                                }
                        }
                        .padding(.horizontal, Style.inset).padding(.vertical, 10).accessibilityElement(children: .combine)
                    }
                }
                .padding(.vertical, Style.inset)
            }
            .scrollBounceBehavior(.basedOnSize).card()
        } second: {
            Button("Next") { model.leaveDrillResults() }.buttonStyle(BigButton())
        }
    }
}

/// A piece already placed, on the white card.
private struct Piece: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.headline.bold()).foregroundStyle(.black).padding(.horizontal, 16).frame(minHeight: 44)
            .background(Style.page, in: .capsule).contentShape(.capsule).opacity(configuration.isPressed ? 0.6 : 1)
    }
}

/// Centered rows that wrap, like words in a line of text.
private struct Flow: Layout {
    /// Where a dragged piece is held. Its place in the row stays open for it.
    struct Corner: LayoutValueKey { static let defaultValue: CGPoint? = nil }

    var spacing: CGFloat = 8

    private func rows(_ width: CGFloat, _ views: Subviews) -> [[(view: Subviews.Element, size: CGSize)]] {
        var rows: [[(view: Subviews.Element, size: CGSize)]] = [[]], used: CGFloat = 0
        for view in views {
            let size = view.sizeThatFits(.unspecified)
            if used > 0, used + spacing + size.width > width { rows.append([]); used = 0 }
            rows[rows.count - 1].append((view, size))
            used += (used > 0 ? spacing : 0) + size.width
        }
        return rows
    }
    private func height(_ row: [(view: Subviews.Element, size: CGSize)]) -> CGFloat { row.map(\.size.height).max() ?? 0 }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity, rows = rows(width, subviews)
        let widest = rows.map { $0.reduce(0) { $0 + $1.size.width } + spacing * CGFloat(max($0.count - 1, 0)) }.max() ?? 0
        return CGSize(width: width.isFinite ? width : widest, height: rows.reduce(0) { $0 + height($1) } + spacing * CGFloat(max(rows.count - 1, 0)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in rows(bounds.width, subviews) {
            var x = bounds.midX - (row.reduce(0) { $0 + $1.size.width } + spacing * CGFloat(max(row.count - 1, 0))) / 2
            for item in row {
                let place = item.view[Corner.self].map { CGPoint(x: bounds.minX + $0.x, y: bounds.minY + $0.y) }
                item.view.place(at: place ?? CGPoint(x: x, y: y + (height(row) - item.size.height) / 2), proposal: .unspecified)
                x += item.size.width + spacing
            }
            y += height(row) + spacing
        }
    }
}
