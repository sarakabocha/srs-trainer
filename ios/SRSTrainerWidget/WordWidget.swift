import AppIntents
import SwiftUI
import TrainerCore
import WidgetKit

/// One word you've started, with its meaning a tap away. A new one comes every two hours.
@main
struct WordWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "word", provider: Words()) { WordView(entry: $0) }
            .configurationDisplayName("Word to remember")
            .description("A word you’ve started. Tap to see its meaning.")
            .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct WordEntry: TimelineEntry {
    enum Content { case word(WidgetStore.Current), allDue, empty }
    let date: Date
    let content: Content

    static let sample = WordEntry(date: .now, content: .word(.init(card: .init(ko: "급식", en: "school meal"), hasOthers: true)))

    init(date: Date, content: Content) { self.date = date; self.content = content }
    init(at date: Date, deck: WidgetDeck, store: WidgetStore?) {
        let slot = WidgetDeck.Slot(at: date)
        self.date = date
        if let current = store?.current(in: slot, of: deck) { content = .word(current) }
        else { content = deck.cards.isEmpty ? .empty : .allDue }
    }
}

struct Words: TimelineProvider {
    func placeholder(in context: Context) -> WordEntry { .sample }

    func getSnapshot(in context: Context, completion: @escaping (WordEntry) -> Void) {
        let store = WidgetStore.shared, entry = WordEntry(at: .now, deck: store?.load() ?? .init(), store: store)
        // The gallery shows what it looks like, also before there are words
        if context.isPreview, case .word = entry.content {} else if context.isPreview { return completion(.sample) }
        completion(entry)
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<WordEntry>) -> Void) {
        let store = WidgetStore.shared, deck = store?.load() ?? .init(), now = Date.now
        let dates = [now] + WidgetDeck.starts(after: now, count: 12)
        completion(Timeline(entries: dates.map { WordEntry(at: $0, deck: deck, store: store) }, policy: .atEnd))
    }
}

/// Only shows the meaning. It isn't a review, so no date changes.
struct ShowMeaning: AppIntent {
    static let title: LocalizedStringResource = "Show meaning"
    static let isDiscoverable = false
    @Parameter(title: "Word") var ko: String

    init() {}
    init(ko: String) { self.ko = ko }

    func perform() async throws -> some IntentResult {
        try WidgetStore.shared?.show(ko, in: .init(at: .now))
        return .result()
    }
}

/// The arrows. Widgets can't be swiped.
struct MoveOn: AppIntent {
    static let title: LocalizedStringResource = "Another word"
    static let isDiscoverable = false
    @Parameter(title: "Step") var step: Int

    init() {}
    init(step: Int) { self.step = step }

    func perform() async throws -> some IntentResult {
        try WidgetStore.shared?.move(by: step, in: .init(at: .now))
        return .result()
    }
}

struct WordView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var mode
    let entry: WordEntry

    private var isSmall: Bool { family == .systemSmall }

    var body: some View {
        Group {
            switch entry.content {
            case .word(let current): word(current).widgetURL(WordLink.url(to: current.card.ko))
            case .allDue: note("Your words are all due today.")
            case .empty: note("Words appear here once you’ve met them.")
            }
        }
        .containerBackground(.white, for: .widget)
        .environment(\.colorScheme, .light) // like the app
    }

    /// The arrows stay in one place, whether or not the meaning shows, so they can be tapped again and again.
    private func word(_ now: WidgetStore.Current) -> some View {
        let arrows: CGFloat = now.hasOthers ? isSmall ? 44 : 96 : 0
        return VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Text(now.card.ko).font(.system(size: isSmall ? 34 : 40, weight: .bold)).foregroundStyle(.black)
                    .lineLimit(1).minimumScaleFactor(0.5)
                    .padding(.trailing, isSmall || arrows == 0 ? 0 : arrows + 8)
                if now.isShown {
                    Text(now.card.en).font(.system(size: isSmall ? 19 : 22, weight: .bold)).foregroundStyle(Style.accent)
                        .lineLimit(isSmall ? arrows == 0 ? 4 : 3 : 2).minimumScaleFactor(0.65).widgetAccentable()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .id(now.card.ko)
            .transition(glide(isBack: now.isBack))
            Spacer(minLength: 6)
            HStack(spacing: 8) {
                if now.isShown {
                    if !isSmall, let hook = now.card.hook {
                        Label(hook, systemImage: "lightbulb.fill").font(.system(size: 16, weight: .medium)).foregroundStyle(.black)
                            .lineLimit(2).minimumScaleFactor(0.8).accessibilityLabel("Memory hook: \(hook)")
                    }
                    Spacer(minLength: 0)
                } else { showButton(now.card, isNarrow: isSmall && now.hasOthers) }
                if isSmall, now.hasOthers { arrow(1) }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .overlay(alignment: .topTrailing) {
            if !isSmall, now.hasOthers { HStack(spacing: 8) { arrow(-1); arrow(1) } }
        }
    }

    /// The new word glides in a little way as it appears. The old one only fades, and sooner, so the two never blur together.
    private func glide(isBack: Bool) -> AnyTransition {
        .asymmetric(insertion: .offset(x: isBack ? -36 : 36).combined(with: .opacity).animation(.smooth(duration: 0.5).delay(0.08)),
                    removal: .opacity.animation(.easeOut(duration: 0.2)))
    }

    private func showButton(_ card: WidgetDeck.Card, isNarrow: Bool) -> some View {
        Button(intent: ShowMeaning(ko: card.ko)) {
            Text(isNarrow ? "Meaning" : "Show meaning").font(.system(size: isSmall ? 15 : 17, weight: .bold)).foregroundStyle(.black)
                .lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, 8)
                .frame(maxWidth: .infinity, minHeight: 44).background(fill, in: .capsule)
        }
        .buttonStyle(.plain).accessibilityLabel("Show meaning")
    }

    private func arrow(_ step: Int) -> some View {
        Button(intent: MoveOn(step: step)) {
            Image(systemName: step > 0 ? "chevron.right" : "chevron.left").font(.system(size: 16, weight: .bold)).foregroundStyle(.black)
                .frame(width: 44, height: 44).background(fill, in: .circle)
        }
        .buttonStyle(.plain).accessibilityLabel(step > 0 ? "Next word" : "Previous word")
    }

    /// On a tinted or clear home screen a solid color would hide what's on it.
    private var fill: Color { mode == .fullColor ? Style.page : .black.opacity(0.15) }

    private func note(_ text: String) -> some View {
        Text(text).font(.system(size: 15, weight: .medium)).foregroundStyle(Style.secondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}
