import LookupCore

/// The dictionary built into the app, the same one Korean Lookup uses. Opened once, away from the main thread.
enum Krdict {
    static let words = Task.detached(priority: .userInitiated) { try? LookupDictionary.bundled() }
    static let hanja = Task.detached(priority: .userInitiated) { try? Hanja.bundled() }
}
