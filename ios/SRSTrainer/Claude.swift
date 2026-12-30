import Foundation
import LookupCore
import Security
import TrainerCore

/// The optional AI features, called with the user's own key.
enum Claude {
    struct Problem: LocalizedError {
        let errorDescription: String?
        init(_ text: String) { errorDescription = text }
    }

    private static let writer = "claude-sonnet-5-6"
    private static let quick = "claude-haiku-5-5"

    static func meaning(of ko: String) async throws -> String {
        struct Reply: Decodable { let meaning: String }
        let reply: Reply = try await ask(quick, """
            Give the English meaning of the Korean word or phrase "\(ko)" for the back of a flashcard: one to three short equivalents, separated by commas, \
            like "suddenly, all of a sudden". No parentheses, examples, labels or explanations. If it's conjugated, translate it as it stands.
            """, schema: object(["meaning": string]))
        return LookupDictionary.withoutNotes(reply.meaning)
    }

    struct Hook: Decodable, Hashable {
        enum Kind: String, Decodable { case sound, meaning, image }
        let kind: Kind
        let text: String
    }
    static func hooks(for ko: String, en: String, blocks: [Hanja.Block], besides old: [String]) async throws -> [Hook] {
        struct Reply: Decodable { let hooks: [Hook] }
        let hanja = blocks.map { "\($0.sound) \($0.character)" + ($0.meaning.map { " (\($0))" } ?? "") }.joined(separator: " + ")
        let reply: Reply = try await ask(writer, """
            Write 3 memory hooks in English to help a learner remember that the Korean word "\(ko)" means "\(en)".
            \(hanja.isEmpty ? "" : "Its Hanja: \(hanja)")

            One of each kind, in this order:
            - "sound": it sounds like another Korean or English word. Example for 과제 (assignment): "Finish your 과제, get a 과자 (snack)."
            - "meaning": it plays on a second meaning of the word, or on its parts. Example for 남방 (button-up shirt, also "south"): "A button-up shirt heading south for the winter."
            - "image": a weird, vivid scene.

            Each is one sentence of at most 15 words, leads to the meaning, and stands on its own. Use only real words and true meanings: \
            if there's no second meaning, use the parts.\(old.isEmpty ? "" : "\nDon't repeat these ideas:\n" + old.map { "- \($0)" }.joined(separator: "\n"))
            """, schema: object(["hooks": array(object(["kind": ["type": "string", "enum": ["sound", "meaning", "image"]], "text": string]))]))
        return reply.hooks
    }

    struct SceneDraft: Decodable { let title: String; let lines: [Scene.Line] }
    /// One scene for each group of words. `earlier` is the week's story so far, and `pattern` the week's grammar.
    static func scenes(for groups: [[Word]], after earlier: [Scene], using pattern: Pattern?) async throws -> [SceneDraft] {
        struct Reply: Decodable { let scenes: [SceneDraft] }
        func list(_ words: [(ko: String, en: String)]) -> String { words.map { "\($0.ko) (\($0.en))" }.joined(separator: ", ") }
        let wanted = groups.enumerated().map { "Scene \($0 + 1): \(list($1.map { ($0.ko, $0.en) }))" }.joined(separator: "\n")
        let before = earlier.map { "\($0.title)\n" + $0.lines.map { "\($0.speaker): \(Blanks.plain($0.ko))" }.joined(separator: "\n") }.joined(separator: "\n\n")
        let grammar = pattern.map { """

            This week's grammar is \($0.title) (\($0.meaning)), as in: \(Blanks.plain($0.ko))
            - Use it exactly once in every scene, spoken by one of the people, where it fits what's happening. If it's only used in writing, put it in the narration, or in a message or sign they read.
            - It isn't left out of the text: don't mark it, and don't use one of the week's words in the same phrase.
            - Idea for the story: \($0.situation). If the words don't suit that, choose another situation. The words matter more.

            """ } ?? ""
        let line = object(["speaker": string, "ko": string, "en": string, "words": array(string)])
        let reply: Reply = try await ask(writer, """
            Write a short story in Korean for an upper-intermediate learner, told in \(groups.count) \(groups.count == 1 ? "scene" : "scenes"). \
            The learner fills in this week's words, which are left out of the text.

            \(wanted)
            \(before.isEmpty ? "" : "\nThe story so far, to continue with the same people:\n\n\(before)\n")\(grammar)
            Story:
            - An everyday situation that could really happen, with a small problem or joke that carries on from scene to scene.
            - If the words don't fit one story naturally, tell two. Never force a word in.
            - Use each word in the meaning given in parentheses, even if it has others.

            Each scene:
            - 4 to 7 lines, mostly natural spoken dialogue between two or three people. "speaker" is a Korean first name, or an empty string for narration.
            - Use every word listed for that scene, once. If the scene has fewer than 3 words, also use 1 or 2 words from the scenes before it.
            - In "ko", mark each of these words **like this**. Mark the word itself and leave particles outside: **수도**가. \
            For a verb or adjective, mark the whole conjugated form.
            - "words" lists the marked words of that line, in order, spelled exactly as in the lists above. It's empty for a line without any.
            - A marked word must not appear anywhere else in its scene, and the line must make clear which word is missing.
            - Keep the other words easier than the marked ones.
            - "en" is a natural translation of the line, with no marks.
            - "title" is 2 to 5 English words that don't give away a marked word.
            """, schema: object(["scenes": array(object(["title": string, "lines": array(line)]))]), effort: "medium", seconds: 240)
        return reply.scenes
    }

    struct SentenceDraft: Decodable { let ko: String; let sentences: [PracticeSentence] }
    static func sentences(for words: [Word]) async throws -> [SentenceDraft] {
        struct Reply: Decodable { let words: [SentenceDraft] }
        let reply: Reply = try await ask(writer, """
            For each Korean word below, write 3 short, natural Korean sentences for an upper-intermediate learner, who has to type the missing word.

            \(words.map { "\($0.ko) (\($0.en))" }.joined(separator: "\n"))

            - The outer "ko" is the word exactly as written above. The inner "ko" is the sentence, at most 12 words.
            - Use the word once, in the meaning given in parentheses, and mark it **like this**. Mark the word itself and leave particles outside: **수도**가. \
            For a verb or adjective, mark the whole conjugated form.
            - The three sentences differ in situation and grammar. Each makes clear which word is missing.
            - Keep the other words easier than the marked one.
            - "en" is a natural translation, with the matching English words marked **like this** too.
            """, schema: object(["words": array(object(["ko": string, "sentences": array(object(["ko": string, "en": string]))]))]), seconds: 180)
        return reply.words
    }

    nonisolated enum VerbGroup: CaseIterable {
        case open, closed, mixed
        var wish: String {
            switch self {
            case .open: "Use verbs whose stem ends in a vowel, such as 가다, 쓰다 or 전화하다, and at least 3 whose stem ends in ㄹ, such as 만들다."
            case .closed: "Use verbs whose stem ends in a consonant, such as 먹다 or 받다, and at least 4 irregular ones, such as 듣다, 걷다, 돕다, 눕다 or 짓다."
            case .mixed: "Mix regular and irregular verbs."
            }
        }
    }
    /// Which words to use, for a pattern that follows nouns or suits only some words.
    private static func wish(_ pattern: Pattern, _ group: VerbGroup) -> String {
        let special = pattern.wish.map { " " + $0 } ?? " Use a different one in each sentence."
        guard pattern.takesNouns else { return special + (pattern.wish == nil ? " " + group.wish : "") + " Don't use 묻다, 이르다 or 누르다." }
        guard pattern.wish == nil else { return special }
        switch group {
        case .open: return special + " Use nouns that end in a vowel."
        case .closed: return special + " Use nouns that end in a consonant."
        case .mixed: return special + " Mix nouns that end in a vowel and in a consonant."
        }
    }
    private struct DrillDraft: Decodable { let verb: String; let situation: String; let ko: String; let en: String; let orders: [String] }
    /// Ten sentences that use the week's grammar. Any with a wrong form are left out.
    static func drills(_ pattern: Pattern, _ group: VerbGroup, words: [Word], besides old: [String]) async throws -> [Drill] {
        struct Reply: Decodable { let sentences: [DrillDraft] }
        let reply: Reply = try await ask(writer, """
            Write 11 short, natural Korean sentences for an upper-intermediate learner practicing the grammar pattern \(pattern.title), "\(pattern.meaning)". \(pattern.use)
            Example: \(pattern.ko) (\(pattern.en))

            - "verb" is \(pattern.takesNouns ? "the one-word noun the pattern follows, on its own" : "a common verb in its dictionary form" + (pattern.takesAdjectives ? ", or now and then an adjective" : ", never an adjective")).\(wish(pattern, group))
            - "ko" is the sentence, with the \(pattern.takesNouns ? "noun" : "verb") and the pattern marked together **like this**, as in the example. \(pattern.takesNouns ? "" : "Conjugate the verb correctly. ")\
            With \(pattern.models[0]), the marked part would be one of these, and nothing else: \(pattern.shapes.joined(separator: ", ")). Nothing is attached after it.
            - 3 to 5 words in all, counting the marked ones, in at least 8 of the sentences. The others have at most 9.
            - Each sentence must make sense only with this pattern, and differ from the others in situation.
            - Apart from the \(pattern.takesNouns ? "noun" : "verb"), use easy words.\(words.isEmpty ? "" : " Where it's natural, use some of the words the learner is studying: " + words.map { "\($0.ko) (\($0.en))" }.joined(separator: ", ") + ".")
            - "situation" sets the scene in English, in at most 8 words, without translating the sentence. Example: "A friend calls you for lunch."
            - "en" is a natural translation, with no marks.
            - "orders" lists the same sentence in every other word order a native speaker would accept, with the same words and no marks, such as 밥을 막 … beside 막 밥을 …. \
            The learner puts the words in order, and an order you leave out is marked wrong. It's empty only if no other order works.\(old.isEmpty ? "" : "\nDon't repeat these:\n" + old.map { "- \($0)" }.joined(separator: "\n"))
            """, schema: object(["sentences": array(object(["verb": string, "situation": string, "ko": string, "en": string, "orders": array(string)]))]), effort: "medium", seconds: 180)
        return reply.sentences.compactMap { Drill(pattern, verb: $0.verb, situation: $0.situation, ko: $0.ko, en: $0.en, orders: $0.orders) }
    }

    // MARK: Request

    private typealias JSON = [String: Any]
    private static var string: JSON { ["type": "string"] }
    private static func array(_ items: JSON) -> JSON { ["type": "array", "items": items] }
    private static func object(_ properties: [String: JSON]) -> JSON {
        ["type": "object", "properties": properties, "required": properties.keys.sorted(), "additionalProperties": false]
    }

    private struct Response: Decodable {
        struct Block: Decodable { let type: String; let text: String? }
        let content: [Block]
        let stop_reason: String?
    }

    private struct Failure: Decodable {
        struct Detail: Decodable { let message: String }
        let error: Detail
    }

    private static func ask<Reply: Decodable>(_ model: String, _ prompt: String, schema: JSON, effort: String = "low", seconds: Double = 90) async throws -> Reply {
        guard let key = Keychain.key else { throw Problem("Add a Claude API key in Settings first.") }
        var request = URLRequest(url: URL(string: "https://api.anthropic.com/v1/messages")!, timeoutInterval: seconds)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.setValue("2026-10-21", forHTTPHeaderField: "anthropic-version")
        request.setValue(key, forHTTPHeaderField: "x-api-key")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "model": model,
            "max_tokens": 16_000,
            "output_config": ["effort": effort, "format": ["type": "json_schema", "schema": schema]],
            "messages": [["role": "user", "content": prompt]],
        ] as JSON)

        let data: Data, response: URLResponse
        do { (data, response) = try await URLSession.shared.data(for: request) }
        catch let error as URLError where error.code == .cancelled { throw CancellationError() }
        catch { throw Problem("No connection. Try again when you’re online.") }

        switch (response as? HTTPURLResponse)?.statusCode ?? 0 {
        case 200: break
        case 401, 403: throw Problem("Claude didn’t accept your key. Check it in Settings.")
        case 429, 529: throw Problem("Claude is busy right now. Try again in a minute.")
        default:
            throw Problem((try? JSONDecoder().decode(Failure.self, from: data))?.error.message ?? "Claude couldn’t answer. Try again.")
        }
        // Only a complete answer is sure to match the schema
        guard let reply = try? JSONDecoder().decode(Response.self, from: data), reply.stop_reason == "end_turn",
              let text = reply.content.last(where: { $0.type == "text" })?.text,
              let result = try? JSONDecoder().decode(Reply.self, from: Data(text.utf8)) else { throw Problem("Claude couldn’t answer. Try again.") }
        return result
    }
}

/// The API key, kept in the iPhone's Keychain and never in a backup file.
enum Keychain {
    private static let item: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: "claude-api-key"]

    static var key: String? {
        get {
            var query = item
            query[kSecReturnData] = true
            var found: CFTypeRef?
            guard SecItemCopyMatching(query as CFDictionary, &found) == errSecSuccess, let data = found as? Data else { return nil }
            return String(data: data, encoding: .utf8)
        }
        set {
            SecItemDelete(item as CFDictionary)
            guard let value = newValue?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else { return }
            var new = item
            new[kSecValueData] = Data(value.utf8)
            new[kSecAttrAccessible] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            SecItemAdd(new as CFDictionary, nil)
        }
    }
}
