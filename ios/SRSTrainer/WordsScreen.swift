import LookupCore
import SwiftUI
import TrainerCore

/// Every word, in review or waiting.
struct WordsScreen: View {
    enum Tab: String, CaseIterable { case learning = "Learning", next = "Up next" }

    @Environment(TrainerModel.self) private var model
    @State private var tab: Tab
    @State private var openRow: String?
    @State private var search = ""
    @State private var editing: Word?
    @State private var hooking: Word?
    @State private var deleting: Word?
    @State private var isAdding = false

    private let shown: String?

    /// `showing`: a word to open and scroll to.
    init(tab: Tab = .learning, showing ko: String? = nil) {
        _tab = State(initialValue: tab)
        _openRow = State(initialValue: ko)
        shown = ko
    }

    private var words: [Word] {
        let all = tab == .learning ? model.library.learning : model.library.waiting
        let key = search.trimmingCharacters(in: .whitespaces)
        return key.isEmpty ? all : all.filter { $0.ko.localizedStandardContains(key) || $0.en.localizedStandardContains(key) }
    }

    var body: some View {
        ScrollViewReader { list in
            content.onAppear { if let shown { list.scrollTo(shown, anchor: .center) } }
        }
    }

    private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                TitleTabs(tab: $tab)
                if !model.library.words.isEmpty { searchField }
                LazyVStack(alignment: .leading, spacing: 0) {
                    if words.isEmpty {
                        Text(empty).font(.callout.weight(.medium)).foregroundStyle(Style.secondary)
                            .padding(.vertical, 14).padding(.horizontal, Style.inset)
                    }
                    ForEach(words) { word in
                        row(word)
                        if word.id != words.last?.id { RowDivider() }
                    }
                }
                .id(tab)
                .padding(.vertical, 8).frame(maxWidth: .infinity, alignment: .leading).card()
            }
            .padding(.horizontal, Style.margin).padding(.vertical, 8)
            .frame(maxWidth: 720).frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.immediately)
        .page()
        .onChange(of: tab) { openRow = nil }
        .onAppear { if model.library.learning.isEmpty { tab = .next } }
        .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Add words", systemImage: "plus") { isAdding = true } } }
        .alert("Delete \(deleting?.ko ?? "") and its progress?", isPresented: Binding { deleting != nil } set: { if !$0 { deleting = nil } }) {
            Button("Delete", role: .destructive) { if let ko = deleting?.ko { withAnimation(.snappy) { model.change { $0.remove(ko) } } } }
            Button("Cancel", role: .cancel) {}
        }
        .sheet(item: $editing) { EditSheet(word: $0) }
        .sheet(item: $hooking) { HookSheet(word: $0) }
        .sheet(isPresented: $isAdding) { AddSheet() }
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(Style.secondary)
            TextField("Search", text: $search).autocorrectionDisabled().textInputAutocapitalization(.never).tint(Style.accent)
            if !search.isEmpty {
                Button("Clear", systemImage: "xmark.circle.fill") { search = "" }.labelStyle(.iconOnly).foregroundStyle(Style.secondary)
            }
        }
        .font(.body.weight(.medium)).padding(.horizontal, 18).frame(minHeight: 48).background(.white, in: .capsule)
    }

    private var empty: String {
        if !search.isEmpty { return "No match here." }
        return tab == .learning ? "Words appear here once you’ve met them." : "No words waiting."
    }

    private func row(_ word: Word) -> some View {
        let isOpen = openRow == word.id
        return VStack(alignment: .leading, spacing: 12) {
            Button { withAnimation(.snappy) { openRow = isOpen ? nil : word.id } } label: {
                WordLine(word: word, trailing: tab == .learning ? word.nextReview.map { Friendly.day($0, from: model.today) } : nil, isOpen: isOpen)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint(isOpen ? "Hides the actions" : "Shows the actions")
            if isOpen {
                if word.hook != nil || !model.blocks(of: word).isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        if let hook = word.hook { HookText(hook) }
                        BuiltFrom(word: word)
                    }
                }
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) { actions(word) }
                    VStack(alignment: .leading, spacing: 8) { actions(word) }
                }
            }
        }
        .padding(.vertical, 11).padding(.horizontal, Style.inset)
    }

    @ViewBuilder private func actions(_ word: Word) -> some View {
        if word.isWaiting, model.library.waiting.first?.id != word.id {
            chip("Learn next") { withAnimation(.snappy) { model.change { $0.moveToFront(word.ko) }; openRow = nil } }
        }
        chip("Hook") { hooking = word }
        chip("Edit") { editing = word }
        chip("Delete", color: Style.wrong) { deleting = word }
    }

    private func chip(_ title: String, color: Color = .black, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.subheadline.bold()).foregroundStyle(color).lineLimit(1).fixedSize()
                .padding(.horizontal, 14).padding(.vertical, 8).background(Style.page, in: .capsule)
                .padding(.vertical, 4).contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

/// Fixes a word without losing its progress.
struct EditSheet: View {
    @Environment(TrainerModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let word: Word
    @State private var ko = ""
    @State private var en = ""
    @State private var problem: String?

    var body: some View {
        NavigationStack {
            Form {
                Section { KoreanField(text: $ko, size: 22); TextField("Meaning", text: $en, axis: .vertical).keyboardType(.asciiCapable).textInputAutocapitalization(.never).tint(Style.accent) } footer: {
                    if let problem { Text(problem).foregroundStyle(Style.wrong) }
                }
            }
            .scrollContentBackground(.hidden).page()
            .navigationTitle("Edit word").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", systemImage: "xmark") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", systemImage: "checkmark") {
                        if model.change({ $0.edit(word.ko, ko: ko, en: en) }) { dismiss() } else { problem = "You already have \(ko)." }
                    }
                    .tint(Style.accent)
                    .disabled(ko.trimmingCharacters(in: .whitespaces).isEmpty || en.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .onAppear { ko = word.ko; en = word.en }
    }
}

/// One word, or a pasted list.
struct AddSheet: View {
    enum Mode: String, CaseIterable { case one = "One word", list = "Paste a list" }

    @Environment(TrainerModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var mode = Mode.one
    @State private var ko: String
    @State private var en = ""
    @State private var list = ""
    @State private var message: String?
    @State private var isLooking = false
    @State private var found: Found?
    @FocusState private var isMeaningFocused: Bool
    private let startsFilled: Bool

    /// What the dictionary said about a word. Shown only while that word is still in the field.
    private struct Found { let word: String; var meanings: [String] = []; var bases: [String] = [] }
    private var current: Found? { found?.word == Library.clean(ko) ? found : nil }

    init(ko: String = "") {
        _ko = State(initialValue: ko)
        startsFilled = !ko.isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                if !startsFilled {
                    Picker("Add", selection: $mode) { ForEach(Mode.allCases, id: \.self) { Text($0.rawValue) } }
                        .pickerStyle(.segmented).listRowBackground(Color.clear).listRowInsets(EdgeInsets())
                }
                if mode == .one { oneWord; choices } else { pasted }
            }
            .scrollContentBackground(.hidden).page()
            .navigationTitle("Add words").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close", systemImage: "xmark") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Add", systemImage: "checkmark", action: add).tint(Style.accent).disabled(!canAdd) }
            }
        }
        .onChange(of: mode) { message = nil }
        .task {
            _ = Krdict.words // opens the dictionary before it's needed
            if startsFilled { await lookUp() }
        }
    }

    private var oneWord: some View {
        Section {
            KoreanField(text: $ko, size: 22, focusesAtOnce: !startsFilled, returnKey: .next) { isMeaningFocused = true }
            TextField("Meaning", text: $en).keyboardType(.asciiCapable).textInputAutocapitalization(.never) /* or it stays on the Korean keyboard */.focused($isMeaningFocused).submitLabel(.done).onSubmit { if canAdd { add() } }.tint(Style.accent)
            Button(isLooking ? "Looking up…" : "Look up the meaning") { Task { await lookUp() } }
                .foregroundStyle(ko.isEmpty || isLooking ? Style.secondary : .black).disabled(ko.isEmpty || isLooking)
        } footer: { footer }
    }

    /// Other meanings to pick from, or the dictionary words behind a conjugated form.
    @ViewBuilder private var choices: some View {
        if let current, current.meanings.count > 1 {
            Section("Meanings") {
                ForEach(current.meanings, id: \.self) { meaning in
                    Button { en = meaning } label: {
                        HStack {
                            Text(meaning).foregroundStyle(.black)
                            Spacer()
                            if en == meaning { Image(systemName: "checkmark").fontWeight(.semibold).foregroundStyle(Style.accent) }
                        }
                    }
                    .accessibilityAddTraits(en == meaning ? .isSelected : [])
                }
            }
        } else if let current, !current.bases.isEmpty {
            Section("Dictionary form") {
                ForEach(current.bases, id: \.self) { base in
                    Button(base) { ko = base; Task { await lookUp() } }.foregroundStyle(.black)
                }
                if model.hasKey {
                    Button("Ask Claude about “\(current.word)”") { Task { await askClaude(current.word) } }.foregroundStyle(.black).disabled(isLooking)
                }
            }
        }
    }

    private var pasted: some View {
        Section {
            TextEditor(text: $list).frame(minHeight: 200).autocorrectionDisabled().tint(Style.accent).accessibilityLabel("Word list")
        } footer: {
            VStack(alignment: .leading, spacing: 4) {
                Text("One word per line, such as “갑자기 suddenly” or “눈치 보다 - to read the room”.")
                footer
            }
        }
    }

    private var footer: some View {
        Text(message ?? "New words wait in line. You’ll meet up to \(model.library.weeklyLimit) a week.").foregroundStyle(Style.secondary)
    }

    private var canAdd: Bool {
        mode == .list ? !list.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            : !ko.trimmingCharacters(in: .whitespaces).isEmpty && !en.trimmingCharacters(in: .whitespaces).isEmpty
    }

    private func add() {
        if mode == .one {
            let word = ko.trimmingCharacters(in: .whitespaces)
            guard model.change({ $0.add(word, en, on: model.today) }) else { message = "You already have \(word)."; return }
            if startsFilled { dismiss(); return }
            message = "\(word) added."
            ko = ""; en = ""
        } else {
            let (entries, unreadable) = WordList.parse(list)
            let added = model.change { library in entries.count { library.add($0.ko, $0.en, on: model.today) } }
            var parts = ["\(added) added."]
            if entries.count > added { parts.append("\(entries.count - added) already here.") }
            if !unreadable.isEmpty { parts.append("The lines left above need a Korean word and a meaning.") }
            message = parts.joined(separator: " ")
            list = unreadable.joined(separator: "\n")
        }
    }

    private func lookUp() async {
        let word = Library.clean(ko)
        guard !word.isEmpty else { return }
        // The keyboard would cover the meanings to pick from
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        isLooking = true
        let dictionary = await Krdict.words.value
        isLooking = false
        guard Library.clean(ko) == word else { return }
        let meanings = dictionary?.flashcardMeanings(of: word) ?? []
        let bases = meanings.isEmpty ? dictionary?.baseWords(of: word) ?? [] : []
        found = Found(word: word, meanings: meanings, bases: bases)
        message = nil
        if let first = meanings.first { en = first }
        else if bases.isEmpty, model.hasKey { await askClaude(word) }
        else { message = "\(word) isn’t in the dictionary." }
    }

    /// For slang and new words, which the dictionary doesn't have.
    private func askClaude(_ word: String) async {
        isLooking = true
        defer { isLooking = false }
        do {
            let meaning = try await Claude.meaning(of: word)
            if Library.clean(ko) == word { en = meaning; message = nil }
        } catch is CancellationError {} catch { message = error.localizedDescription }
    }
}
