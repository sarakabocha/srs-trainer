import SwiftUI
import TrainerCore

struct StoriesScreen: View {
    @Environment(TrainerModel.self) private var model
    @State private var deleting: Story?

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                PageTitle("Stories")
                ForEach(model.library.stories) { story in
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text(Days.date(of: story.date)?.formatted(date: .long, time: .omitted) ?? story.date).note()
                            Spacer()
                            Button("Delete story", systemImage: "trash") { deleting = story }.labelStyle(.iconOnly)
                                .foregroundStyle(Style.secondary).frame(width: 44, height: 44).contentShape(.rect).padding(-12)
                        }
                        if let title = story.title { Text(title).font(.headline.bold()) }
                        StoryText(story: story)
                    }
                    .padding(Style.inset).card()
                }
            }
            .padding(.horizontal, Style.margin).padding(.vertical, 8)
            .frame(maxWidth: 720).frame(maxWidth: .infinity)
        }
        .page()
        .alert("Delete this story?", isPresented: Binding { deleting != nil } set: { if !$0 { deleting = nil } }) {
            Button("Delete", role: .destructive) { if let id = deleting?.id { model.change { $0.stories.removeAll { $0.id == id } } } }
            Button("Cancel", role: .cancel) {}
        }
    }
}

/// A story in both languages. Tapping a Korean word offers to add it.
struct StoryText: View {
    let story: Story
    @State private var tapped: Tapped?
    private struct Tapped: Identifiable { let id: String }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(korean).font(.title3.weight(.medium)).lineSpacing(7)
                .environment(\.openURL, OpenURLAction { url in
                    let word = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first?.value
                    if let word { tapped = Tapped(id: word) }
                    return .handled
                })
            Text(story.english.replacing("**", with: "")).font(.callout).foregroundStyle(Style.secondary).lineSpacing(3)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .sheet(item: $tapped) { AddSheet(ko: $0.id) }
    }

    private var korean: AttributedString {
        var out = AttributedString()
        for (i, part) in story.korean.components(separatedBy: "**").enumerated() {
            let isPracticed = i % 2 == 1
            // Keeps the spaces and line breaks between the words
            for piece in part.matches(of: /\s+|\S+/).map(\.output) {
                var text = AttributedString(piece)
                text.foregroundColor = isPracticed ? Style.accent : .black
                if isPracticed { text.font = .title3.bold() }
                let word = piece.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters).union(.symbols))
                if !word.isEmpty {
                    var link = URLComponents()
                    link.scheme = "word"
                    link.host = "add"
                    link.queryItems = [URLQueryItem(name: "ko", value: word)]
                    text.link = link.url
                }
                out += text
            }
        }
        return out
    }
}
