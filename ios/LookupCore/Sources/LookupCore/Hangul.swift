import Foundation

/// Text as the keys that type it, so a half-typed syllable still matches: 눈치 is ㄴㅜㄴㅊㅣ.
/// Each key is one byte. Letters and digits keep their own value and Korean keys start at 128.
public enum Hangul {
    private static let initials = Array("ㄱㄲㄴㄷㄸㄹㅁㅂㅃㅅㅆㅇㅈㅉㅊㅋㅌㅍㅎ".unicodeScalars)
    private static let vowels = Array("ㅏㅐㅑㅒㅓㅔㅕㅖㅗㅘㅙㅚㅛㅜㅝㅞㅟㅠㅡㅢㅣ".unicodeScalars)
    private static let finals = Array("ㄱㄲㄳㄴㄵㄶㄷㄹㄺㄻㄼㄽㄾㄿㅀㅁㅂㅄㅅㅆㅇㅈㅊㅋㅌㅍㅎ".unicodeScalars)
    private static let twoKeys: [Unicode.Scalar: String] = [
        "ㅘ": "ㅗㅏ", "ㅙ": "ㅗㅐ", "ㅚ": "ㅗㅣ", "ㅝ": "ㅜㅓ", "ㅞ": "ㅜㅔ", "ㅟ": "ㅜㅣ", "ㅢ": "ㅡㅣ",
        "ㄳ": "ㄱㅅ", "ㄵ": "ㄴㅈ", "ㄶ": "ㄴㅎ", "ㄺ": "ㄹㄱ", "ㄻ": "ㄹㅁ", "ㄼ": "ㄹㅂ", "ㄽ": "ㄹㅅ",
        "ㄾ": "ㄹㅌ", "ㄿ": "ㄹㅍ", "ㅀ": "ㄹㅎ", "ㅄ": "ㅂㅅ",
    ]
    private static func code(_ jamo: Unicode.Scalar) -> UInt8 { UInt8(128 + jamo.value - 0x3131) }
    private static func codes(_ jamo: Unicode.Scalar) -> [UInt8] {
        twoKeys[jamo].map { $0.unicodeScalars.map(code) } ?? [code(jamo)]
    }
    private static let initialCodes = initials.map(codes)
    private static let vowelCodes = vowels.map(codes)
    private static let finalCodes = [[]] + finals.map(codes)

    static let a = code("ㅏ"), ae = code("ㅐ"), eo = code("ㅓ"), e = code("ㅔ")
    static let isVowel: Set<UInt8> = Set(vowels.map(code))

    public static func isKorean(_ text: String) -> Bool {
        text.precomposedStringWithCanonicalMapping.unicodeScalars.contains {
            (0xAC00...0xD7A3).contains($0.value) || (0x3131...0x3163).contains($0.value)
        }
    }

    /// Spaces and punctuation are left out, so 눈치보다 finds 눈치 보다.
    public static func keys(_ text: String) -> [UInt8] {
        var out: [UInt8] = []
        out.reserveCapacity(text.utf8.count)
        for s in text.precomposedStringWithCanonicalMapping.unicodeScalars {
            switch s.value {
            case 0xAC00...0xD7A3:
                let n = Int(s.value) - 0xAC00
                out += initialCodes[n / 588]
                out += vowelCodes[n % 588 / 28]
                out += finalCodes[n % 28]
            case 0x3131...0x3163: out += codes(s)
            case 0x41...0x5A: out.append(UInt8(s.value + 32))
            case 0x30...0x39, 0x61...0x7A: out.append(UInt8(s.value))
            default: break
            }
        }
        return out
    }
}
