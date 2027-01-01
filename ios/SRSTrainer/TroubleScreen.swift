import SwiftUI
import TrainerCore

/// What goes wrong most, to read through without a session.
struct TroubleScreen: View {
    @Environment(TrainerModel.self) private var model
    @State private var reader = Reader()
    @State private var showsAll = false
    private static let first = 10

    var body: some View {
        let words = model.troubleWords, groups = model.hasGrammar ? model.troubleGrammar : []
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                PageTitle("Trouble spots")
                if words.isEmpty, groups.isEmpty {
                    Text("Nothing here right now. Words and sentences you miss show up here.").note()
                } else {
                    Button("Practice these") { reader.stop(); model.practiceTrouble() }.buttonStyle(BigButton())
                        .accessibilityHint("Up to 10 words and 5 sentences")
                }
                ForEach(groups) { card($0) }
                if !words.isEmpty { card(words) }
            }
            .padding(.horizontal, Style.margin).padding(.vertical, 8)
            .frame(maxWidth: 720).frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .page()
        .onDisappear { reader.stop() }
    }

    // MARK: Grammar

    private func card(_ group: TroubleGroup) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            header(group.title, misses(group.count))
            ForEach(group.items) { item in
                RowDivider()
                line(item.drill.plain) {
                    Text("\(item.drill.verb) · \(Pattern.all.first { $0.id == item.drill.pattern }?.title ?? "")").note()
                    Text(marked(item.drill.ko)).font(.body.weight(.medium)).foregroundStyle(.black)
                    Text(item.drill.en).font(.subheadline.weight(.medium)).foregroundStyle(Style.secondary)
                    wrong(item.wrong)
                    if item.isFixed { Label("Right since then", systemImage: "checkmark").font(.footnote.bold()).foregroundStyle(Style.right) }
                }
            }
        }
        .padding(.vertical, 8).card()
    }

    // MARK: Words

    private func card(_ words: [TroubleWord]) -> some View {
        LazyVStack(alignment: .leading, spacing: 0) {
            header("Words", "\(words.count)")
            ForEach(showsAll ? words : Array(words.prefix(Self.first))) { item in
                RowDivider()
                let example = item.word.sentences?.first
                line(example.map { Blanks.plain($0.ko) } ?? item.word.ko) {
                    Text(item.word.ko).font(.headline.bold()).foregroundStyle(.black)
                    Text(item.word.en).font(.subheadline.weight(.medium)).foregroundStyle(Style.secondary)
                    Text(misses(item.count) + (item.last.map { " · \(Friendly.past($0, from: model.today))" } ?? "")).note()
                    wrong(item.wrong)
                    if let hook = item.word.hook { HookText(hook).padding(.top, 2) }
                    if let example {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(marked(example.ko)).font(.body.weight(.medium)).foregroundStyle(.black)
                            Text(Blanks.plain(example.en)).font(.subheadline.weight(.medium)).foregroundStyle(Style.secondary)
                        }
                        .padding(.top, 2)
                    }
                }
            }
            if words.count > Self.first, !showsAll {
                RowDivider()
                Button { withAnimation(.snappy) { showsAll = true } } label: {
                    Text("Show all \(words.count)").font(.headline.bold()).foregroundStyle(.black).frame(maxWidth: .infinity, minHeight: 48).contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 8).card()
    }

    // MARK: Parts

    private func misses(_ count: Int) -> String { count == 1 ? "Missed once" : "Missed \(count) times" }

    private func header(_ title: String, _ note: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(title).font(.headline.bold()).foregroundStyle(.black).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            Text(note).note().layoutPriority(1)
        }
        .padding(.horizontal, Style.inset).padding(.vertical, 14)
    }

    /// Tapping reads it aloud.
    private func line(_ spoken: String, @ViewBuilder content: () -> some View) -> some View {
        Button { reader.read([("", spoken)]) } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) { content() }.multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "speaker.wave.2").font(.footnote.bold()).foregroundStyle(Style.secondary).accessibilityHidden(true)
            }
            .padding(.horizontal, Style.inset).padding(.vertical, 12).contentShape(.rect)
        }
        .buttonStyle(.plain).accessibilityHint("Reads it aloud")
    }

    /// The latest wrong answers next to the right ones.
    @ViewBuilder private func wrong(_ misses: [Miss]) -> some View {
        ForEach(Array(misses.prefix(3).enumerated()), id: \.offset) { _, miss in
            if let typed = miss.typed {
                Text("\(Text(typed).foregroundStyle(Style.wrong))\(miss.answer.map { "  →  " + $0 } ?? "")").foregroundStyle(.black)
                    .font(.subheadline.bold()).accessibilityLabel("You wrote \(typed)\(miss.answer.map { ". It’s \($0)" } ?? "")")
            }
        }
    }
}
