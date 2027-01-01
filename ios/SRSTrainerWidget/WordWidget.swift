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
    enum Content { case word(WidgetDeck.Card, isShown: Bool), allDue, empty }
    let date: Date
    let content: Content

    static let sample = WordEntry(date: .now, content: .word(.init(ko: "급식", en: "school meal"), isShown: false))

    init(date: Date, content: Content) { self.date = date; self.content = content }
    init(at date: Date, deck: WidgetDeck, store: WidgetStore?) {
        let slot = WidgetDeck.Slot(at: date)
        self.date = date
        if let card = deck.card(in: slot) { content = .word(card, isShown: store?.isShown(card.ko, in: slot) ?? false) }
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

struct WordView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var mode
    let entry: WordEntry

    private var isSmall: Bool { family == .systemSmall }

    var body: some View {
        Group {
            switch entry.content {
            case .word(let card, let isShown): word(card, isShown).widgetURL(WordLink.url(to: card.ko))
            case .allDue: note("Your words are all due today.")
            case .empty: note("Words appear here once you’ve met them.")
            }
        }
        .containerBackground(.white, for: .widget)
        .environment(\.colorScheme, .light) // like the app
    }

    private func word(_ card: WidgetDeck.Card, _ isShown: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(card.ko).font(.system(size: isSmall ? 34 : 40, weight: .bold)).foregroundStyle(.black)
                .lineLimit(1).minimumScaleFactor(0.5)
            if isShown {
                Text(card.en).font(.system(size: isSmall ? 19 : 22, weight: .bold)).foregroundStyle(Style.accent)
                    .lineLimit(isSmall ? 4 : 2).minimumScaleFactor(0.7).widgetAccentable()
                Spacer(minLength: 6)
                if !isSmall, let hook = card.hook {
                    Label(hook, systemImage: "lightbulb.fill").font(.system(size: 16, weight: .medium)).foregroundStyle(.black)
                        .lineLimit(2).minimumScaleFactor(0.8).accessibilityLabel("Memory hook: \(hook)")
                }
            } else {
                Spacer(minLength: 6)
                Button(intent: ShowMeaning(ko: card.ko)) {
                    Text("Show meaning").font(.system(size: isSmall ? 15 : 17, weight: .bold)).foregroundStyle(.black)
                        .lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, 8)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        // On a tinted or clear home screen a solid color would hide the text
                        .background(mode == .fullColor ? Style.page : .black.opacity(0.15), in: .capsule)
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.system(size: 15, weight: .medium)).foregroundStyle(Style.secondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}
