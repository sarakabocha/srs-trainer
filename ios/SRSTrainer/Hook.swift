import LookupCore
import SwiftUI
import TrainerCore

/// What a word reminds you of.
struct HookText: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Label(text, systemImage: "lightbulb.fill").font(.callout.weight(.medium)).foregroundStyle(.black)
            .accessibilityLabel("Memory hook: \(text)")
    }
}

/// The hook on a card, or a way to add one.
struct HookLine: View {
    let word: Word
    @State private var isEditing = false

    var body: some View {
        Button { isEditing = true } label: {
            Group {
                if let hook = word.hook { HookText(hook) } else {
                    VStack(spacing: 4) {
                        if word.needsHook { Text("This one keeps slipping away.").note() }
                        Label("What does it remind you of?", systemImage: "lightbulb").font(.callout.weight(.medium)).foregroundStyle(Style.secondary)
                    }
                }
            }
            .padding(.vertical, 10).padding(.horizontal, 12).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityHint("Edits the memory hook")
        .sheet(isPresented: $isEditing) { HookSheet(word: word) }
    }
}

/// "급 給 give + 식 食 eat", if the word has Hanja.
struct BuiltFrom: View {
    @Environment(TrainerModel.self) private var model
    let word: Word

    var body: some View {
        let blocks = model.blocks(of: word)
        if !blocks.isEmpty {
            Text(blocks.map { "\($0.sound) \($0.character)" + ($0.meaning.map { " \($0)" } ?? "") }.joined(separator: "  +  "))
                .font(.callout.weight(.medium)).foregroundStyle(Style.secondary)
        }
    }
}

struct HookSheet: View {
    @Environment(TrainerModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let word: Word
    @State private var text = ""
    @State private var ideas: [Claude.Hook] = []
    @State private var problem: String?
    @State private var isThinking = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("What does it remind you of?", text: $text, axis: .vertical).lineLimit(2...5).tint(Style.accent)
                } header: { Text("\(word.ko), \(word.en)") } footer: {
                    Text("A sound-alike, a second meaning, a silly picture. The odder, the better.")
                }
                Section {
                    ForEach(ideas, id: \.self) { idea in
                        Button { text = idea.text } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(idea.kind.title).note()
                                    Text(idea.text).foregroundStyle(.black)
                                }
                                Spacer()
                                if text == idea.text { Image(systemName: "checkmark").fontWeight(.semibold).foregroundStyle(Style.accent) }
                            }
                        }
                        .accessibilityAddTraits(text == idea.text ? .isSelected : [])
                    }
                    Button(isThinking ? "Thinking…" : ideas.isEmpty ? "Suggest some" : "Suggest others") { Task { await suggest() } }
                        .foregroundStyle(isThinking || !model.hasKey ? Style.secondary : .black).disabled(isThinking || !model.hasKey)
                } footer: {
                    if let problem { Text(problem).foregroundStyle(Style.wrong) }
                    else if !model.hasKey { Text("Suggestions need a Claude API key, in Settings.") }
                    else if !ideas.isEmpty { Text("Tap one to use it, then change it as you like.") }
                }
            }
            .scrollContentBackground(.hidden).page()
            .navigationTitle("Memory hook").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", systemImage: "xmark") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", systemImage: "checkmark") { model.change { $0.setHook(word.ko, text) }; dismiss() }.tint(Style.accent)
                }
            }
        }
        .multilineTextAlignment(.leading) // the card it opens from is centered
        .onAppear { text = word.hook ?? "" }
    }

    private func suggest() async {
        isThinking = true
        problem = nil
        defer { isThinking = false }
        do { ideas = try await Claude.hooks(for: word.ko, en: word.en, blocks: model.blocks(of: word), besides: ideas.map(\.text)) }
        catch is CancellationError {} catch { problem = error.localizedDescription }
    }
}

extension Claude.Hook.Kind {
    var title: String {
        switch self {
        case .sound: "Sounds like"
        case .meaning: "Double meaning"
        case .image: "Odd picture"
        }
    }
}
