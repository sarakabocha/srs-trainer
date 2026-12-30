import Foundation
import Testing
@testable import TrainerCore

/// The DSi game's verbs were conjugated by ds/tools/bake_verbs.py. This compares them with the app's own rules.
@Suite struct VerbGrillTests {
    @Test func sameFormsAsTheApp() throws {
        let file = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../../../ds/nitrofs/verbs.tsv").standardized
        let lines = try String(contentsOf: file, encoding: .utf8).split(separator: "\n").map { $0.split(separator: "\t", omittingEmptySubsequences: false).map(String.init) }
        // The app leaves these alone, as their spelling alone doesn't say how they conjugate
        let unclear: Set = ["묻다", "붇다", "빨갛다", "그렇다", "까맣다", "노랗다"]
        var verb: Verb?, isAdjective = false, ending = 0, compared = 0
        for line in lines {
            if line[0] == "verb" {
                (verb, isAdjective, ending) = (Verb(line[1]), line[4] == "a", 0)
                #expect((verb == nil) == unclear.contains(line[1]), "\(line[1])")
            } else if line[0] == "form" {
                defer { ending += 1 }
                guard let verb else { continue }
                let endings: [Ending] = [.eo("요"), .ss("어요"), .eu("면"), .l(" 거예요"), .plain("고"), isAdjective ? .n("데") : .neun("는데")]
                #expect(line[1] == verb.form(endings[ending]), "\(verb.ko)")
                for wrong in line[5...] { #expect(!endings.contains { verb.form($0) == wrong }, "\(verb.ko): \(wrong)") }
                compared += 1
            }
        }
        #expect(compared == 114 * 6)
    }
}
