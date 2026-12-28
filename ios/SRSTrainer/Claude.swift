import Foundation
import LookupCore
import Security
import TrainerCore

struct Feedback: Decodable, Equatable {
    enum Score: String, Decodable { case great, good, needsWork = "needs work" }
    let score: Score
    let points: [String]
    let suggestion: String
    let suggestionEnglish: String
}

/// The optional AI features, called with the user's own key.
enum Claude {
    struct Problem: LocalizedError {
        let errorDescription: String?
        init(_ text: String) { errorDescription = text }
    }

    private static let writer = "claude-sonnet-5-6"
    private static let quick = "claude-haiku-5-5"

    static func collocations(for words: [Word]) async throws -> [Collocations] {
        struct Reply: Decodable { let words: [Collocations] }
        let option = object(["ko": string, "en": string])
        let list = words.map { "\($0.ko) (\($0.en))" }.joined(separator: "\n")
        let reply: Reply = try await ask(writer, """
            For each Korean word below, give 3 natural collocations and 1 plausible but wrong one. The learner has to spot the odd one out. \
            Use verb+noun, adjective+noun or adverb+verb patterns, whichever is most useful.

            \(list)

            - "ko" is the word exactly as written above.
            - "options" holds all 4, in mixed order: the partner word only, not the whole phrase.
            - "wrong" repeats the one that doesn't fit. It must be a real Korean word that is clearly unnatural with the target word.
            - Keep the English to a few words.
            """, schema: object(["words": array(object(["ko": string, "wrong": option, "options": array(option)]))]))
        return reply.words
    }

    static func feedback(on answer: String, to message: String, ko: String, en: String) async throws -> Feedback {
        try await ask(writer, """
            You tutor an upper-intermediate learner of Korean. They're practicing "\(ko)" (\(en)).
            A friend texted them: "\(message)"
            They replied: "\(answer)"

            - "score": great, good or needs work.
            - "points": 1 to 3 short, specific comments in English on grammar, naturalness or word choice, one sentence each.
            - "suggestion": a more natural Korean version that uses "\(ko)", or an empty string if the score is great.
            - "suggestionEnglish": its translation, or an empty string.
            """, schema: object(["score": ["type": "string", "enum": ["great", "good", "needs work"]], "points": array(string),
                                 "suggestion": string, "suggestionEnglish": string]))
    }

    static func message(for ko: String, en: String) async throws -> String {
        struct Reply: Decodable { let message: String }
        let reply: Reply = try await ask(quick, """
            Write one casual Korean text message (under 15 words) that a friend might send, where replying naturally calls for "\(ko)" (\(en)). \
            Make it a real conversation starter, not a test question, and don't use the word itself.
            """, schema: object(["message": string]))
        return reply.message
    }

    static func meaning(of ko: String) async throws -> String {
        struct Reply: Decodable { let meaning: String }
        let reply: Reply = try await ask(quick, """
            Give the English meaning of the Korean word or phrase "\(ko)" for the back of a flashcard: one to three short equivalents, separated by commas, \
            like "suddenly, all of a sudden". No parentheses, examples, labels or explanations. If it's conjugated, translate it as it stands.
            """, schema: object(["meaning": string]))
        return LookupDictionary.withoutNotes(reply.meaning)
    }

    struct StoryText: Decodable { let korean: String; let english: String }
    static func story(from sentences: [Story.Sentence]) async throws -> StoryText {
        let list = sentences.map { "- \"\($0.sentence)\" (practicing \($0.ko), \($0.en))" }.joined(separator: "\n")
        return try await ask(writer, """
            A learner of Korean wrote these sentences while practicing vocabulary:

            \(list)

            Weave them into a short, absurd, deadpan-funny story in Korean, 4 to 8 sentences.
            - Include each sentence. You may adjust the grammar lightly but keep the learner's words.
            - Mark each practiced word **like this** in the Korean.
            - "english" is a natural translation, with no marks.
            """, schema: object(["korean": string, "english": string]))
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

    private static func ask<Reply: Decodable>(_ model: String, _ prompt: String, schema: JSON) async throws -> Reply {
        guard let key = Keychain.key else { throw Problem("Add a Claude API key in Settings first.") }
        var request = URLRequest(url: URL(string: "https://api.anthropic.com/v1/messages")!, timeoutInterval: 90)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.setValue("2026-10-21", forHTTPHeaderField: "anthropic-version")
        request.setValue(key, forHTTPHeaderField: "x-api-key")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "model": model,
            "max_tokens": 16_000,
            "output_config": ["effort": "low", "format": ["type": "json_schema", "schema": schema]],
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
