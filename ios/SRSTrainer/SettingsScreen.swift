import SwiftUI
import TrainerCore
import UniformTypeIdentifiers

struct SettingsScreen: View {
    @Environment(TrainerModel.self) private var model
    @State private var key = ""
    @State private var isImporting = false
    /// Two file pickers on one screen can get in each other's way, so one serves both.
    @State private var picksDSi = false
    @State private var backup: BackupDocument?
    @State private var isDeleting = false

    var body: some View {
        Form {
            Section {
                Stepper(value: Binding { model.library.weeklyLimit } set: { new in model.change { $0.weeklyLimit = new } }, in: Library.weeklyRange) {
                    LabeledContent("New words a week") { Text("\(model.library.weeklyLimit)").bold().foregroundStyle(.black) }
                }
            } header: { Text("Pace") } footer: {
                Text("Up to \(model.library.newPerDay) a day, and never more than 12 a week. Reviews stop at \(Library.reviewsPerDay) a day.")
            }

            Section {
                LabeledContent("See it", value: "Always on")
                toggle("Say it", .say)
                toggle("Fill the scene", .scene)
                toggle("Weekly grammar", .use)
                toggle("Type it", .type)
                Toggle("Guess the word", isOn: Binding { model.endsWithGuesses } set: { model.endsWithGuesses = $0 }).tint(Style.accent)
            } header: { Text("Rounds") } footer: {
                Text("Say it: recall the Korean. Fill the scene: put the week’s words into a story. Weekly grammar: one pattern a week, used in the story and in five sentences after each scene. Type it: type the word missing from a sentence. Guess the word: work out two new words from Hanja in yours. It isn’t scored.\(model.hasKey ? "" : " Scenes and sentences need a Claude API key.")")
            }

            Section {
                if model.hasKey {
                    LabeledContent("Claude API key", value: "Saved")
                    Button("Remove key", role: .destructive) { model.setKey(nil) }.foregroundStyle(Style.wrong)
                } else {
                    SecureField("sk-ant-…", text: $key).tint(Style.accent).textContentType(.none)
                    Button("Save key") {
                        model.setKey(key); key = ""
                        if !model.hasKey { model.notice = .init(title: "Couldn’t save the key", message: "Try again.") }
                    }
                    .foregroundStyle(key.isEmpty ? Style.secondary : .black).disabled(key.isEmpty)
                }
            } header: { Text("AI features") } footer: {
                Text("Adds the week’s story, sentences to complete, grammar practice, ideas for memory hooks, and meanings the dictionary doesn’t have. The key stays in this iPhone’s Keychain and is never put in a backup. Your words, their meanings and the week’s story are sent to Anthropic when these are used.")
            }

            Section {
                Button("Back up to a file") { backup = model.document() }.foregroundStyle(.black)
                Button("Import a file") { (picksDSi, isImporting) = (false, true) }.foregroundStyle(.black)
            } header: { Text("Your data") } footer: {
                Text("\(model.lastBackup.map { "Last backup: \($0.formatted(date: .long, time: .omitted))." } ?? "Not backed up yet.") Deleting the app deletes your words. Importing adds words and never replaces progress made here.")
            }

            Section {
                Button(model.isSyncing ? "Syncing…" : "Sync with the DSi") { (picksDSi, isImporting) = (true, true) }
                    .foregroundStyle(canSync ? .black : Style.secondary).disabled(!canSync)
            } header: { Text("Nintendo DSi") } footer: {
                Text("Choose the DSi’s SD card, or a copy of its srs-trainer folder. Reviews made there are added here, and your latest words are saved there.")
            }

            Section { Button("Delete all words and stories", role: .destructive) { isDeleting = true }.foregroundStyle(Style.wrong) } footer: {
                Text("Meanings, Hanja and the sentences in Guess the word come from the Basic Korean Dictionary by the National Institute of Korean Language, shortened, under CC BY-SA 2.0 KR. The English of those sentences was written for this app.")
            }
        }
        .scrollContentBackground(.hidden).page()
        .navigationTitle("Settings").navigationBarTitleDisplayMode(.inline)
        .backupExporter($backup)
        .fileImporter(isPresented: $isImporting, allowedContentTypes: picksDSi ? [.folder] : [.json]) { result in
            if picksDSi { Task { await model.syncDSi(result) } } else { model.importFile(result) }
        }
        .alert("Delete all words, progress and stories? This can’t be undone.", isPresented: $isDeleting) {
            Button("Delete everything", role: .destructive) { model.deleteEverything() }
            Button("Cancel", role: .cancel) {}
        }
    }

    /// An empty list would leave the DSi without words, and a session shouldn’t change under way.
    private var canSync: Bool { !model.isSyncing && !model.isPracticing && !model.library.words.isEmpty }

    private func toggle(_ title: String, _ round: Session.Round) -> some View {
        Toggle(title, isOn: Binding { model.rounds.contains(round) } set: { on in
            if on { model.rounds.insert(round) } else { model.rounds.remove(round) }
        })
        .tint(Style.accent)
    }
}

struct BackupDocument: FileDocument {
    static let readableContentTypes = [UTType.json]
    let data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}

extension TrainerModel {
    func document() -> BackupDocument? { (try? library.encoded()).map(BackupDocument.init(data:)) }
}

extension View {
    /// Asks where to save a backup, and notes the date once it's really saved.
    func backupExporter(_ document: Binding<BackupDocument?>) -> some View { modifier(BackupExporter(document: document)) }
}

private struct BackupExporter: ViewModifier {
    @Environment(TrainerModel.self) private var model
    @Binding var document: BackupDocument?

    func body(content: Content) -> some View {
        content.fileExporter(isPresented: Binding { document != nil } set: { if !$0 { document = nil } }, document: document,
                             contentType: .json, defaultFilename: "\(model.today)-korean-srs", onCompletion: model.backedUp)
    }
}
