import Foundation

/// How a grammar pattern attaches to a verb.
public enum Ending: Equatable, Sendable {
    /// (으) and then the text: 먹으려던, 가려던.
    case eu(String)
    /// (으)ㄹ and then the text: 먹을걸, 갈걸.
    case l(String)
    /// (으)ㄴ and then the text: 먹은, 간.
    case n(String)
    /// Text that starts with ㄴ, which a final ㄹ makes way for: 먹는, 만드는.
    case neun(String)
    /// Straight onto the stem: 먹고.
    case plain(String)
    /// 아 or 어 and then the text: 먹어, 가, 해.
    case eo(String)
    /// The past, and 을 and then the text: 먹었을걸, 갔을걸.
    case past(String)
    /// The past stem and then the text: 먹었으나, 갔으나.
    case ss(String)
    /// (으) and then text that starts with ㄴ, which a final ㄹ makes way for: 먹으나, 만드나.
    case na(String)
    /// The plain present and then the text: 먹는단다, 간단다. Never on an adjective.
    case nda(String)
    /// Straight onto an adjective's stem: 좋단다. Never on a verb.
    case adjective(String)
    /// 오 and then the text, on a stem without a final consonant: 하오니.
    case o(String)
    /// Onto a noun, one text after a final consonant and one after a vowel, and a wrong one for each.
    case noun(String, String, wrong: (String, String))
    /// A number between 제 and the text: 제3회.
    case ordinal(String)

    public static func == (a: Ending, b: Ending) -> Bool { "\(a)" == "\(b)" }
}

/// What a pattern attaches to: a verb, or a noun or number.
public enum Base: Equatable, Sendable {
    case verb(Verb), noun(String)

    init?(_ text: String, noun: Bool) {
        guard noun else {
            guard let verb = Verb(text) else { return nil }
            self = .verb(verb)
            return
        }
        let ko = Library.clean(text)
        guard let last = ko.last, !ko.contains(where: \.isWhitespace), Syllable(last) != nil || ko.allSatisfy(\.isNumber) else { return nil }
        self = .noun(ko)
    }

    var ko: String { switch self { case .verb(let verb): verb.ko; case .noun(let ko): ko } }
    /// Those that attach alike have the same one.
    var kind: String { switch self { case .verb(let verb): "\(verb.kind)"; case .noun: isClosed ? "closed" : "open" } }
    private var isClosed: Bool { (ko.last.flatMap(Syllable.init)?.final ?? 0) != 0 }

    /// Nil if this ending doesn't go with it.
    func form(_ ending: Ending) -> String? {
        switch (self, ending) {
        case (.noun(let ko), .ordinal(let rest)): return ko.allSatisfy(\.isNumber) ? "제" + ko + rest : nil
        case (.noun(let ko), .noun(let closed, let open, _)): return ko.last.flatMap(Syllable.init) == nil ? nil : ko + (isClosed ? closed : open)
        case (.verb(let verb), _): return verb.takes(ending) ? verb.form(ending) : nil
        case (.noun, _): return nil
        }
    }
    func mistake(_ ending: Ending) -> String {
        switch (self, ending) {
        case (.noun(let ko), .ordinal(let rest)): ko + "제" + rest
        case (.noun(let ko), .noun(_, _, let wrong)): ko + (isClosed ? wrong.0 : wrong.1)
        case (.verb(let verb), _): verb.mistake(ending)
        case (.noun(let ko), _): ko
        }
    }
    func rule(for ending: Ending) -> String {
        switch (self, ending) {
        case (.verb(let verb), _): verb.rule(for: ending)
        case (_, .ordinal(let rest)): "제 comes before the number, and \(rest) after it."
        case (_, .noun(let closed, let open, _)):
            closed == open ? "It goes straight onto the noun." : isClosed ? "After a final consonant, it’s \(closed)." : "After a vowel, it’s \(open)."
        default: ""
        }
    }
}

/// A verb in its dictionary form, conjugated by the standard rules. Nil for one whose spelling alone doesn't say how it conjugates.
public struct Verb: Equatable, Sendable {
    public enum Kind: Equatable, Sendable { case vowel, consonant, l, d, b, s }

    public let ko: String
    public let kind: Kind
    private let stem: [Character]

    private static let irregularD = ["듣다", "걷다", "싣다", "깨닫다", "일컫다"]
    private static let irregularS = ["짓다", "낫다", "붓다", "잇다", "긋다", "젓다"]
    private static let regularB = ["입다", "잡다", "뽑다", "씹다", "접다", "집다", "좁다", "업다", "꼽다", "수줍다", "비집다", "헤집다"]
    private static let regularH = ["좋다", "넣다", "놓다", "낳다", "쌓다", "닿다", "찧다", "빻다"]
    /// 르 here only loses its ㅡ: 따라, not 딸라.
    private static let plainReu = ["따르다", "들르다", "치르다", "다다르다", "우러르다"]
    /// 묻다 is ask or bury, 이르다 is early, tell or reach; 푸르다 and 푸다 follow rules of their own.
    private static let unclear = ["묻다", "이르다", "푸르다", "누르다", "푸다", "뵙다", "붇다", "이다", "아니다"]
    private static let adjectives: Set<String> = [
        "좋다", "싫다", "크다", "작다", "많다", "적다", "길다", "짧다", "높다", "낮다", "넓다", "좁다", "멀다", "바쁘다", "아프다", "예쁘다", "기쁘다", "슬프다",
        "나쁘다", "배고프다", "비싸다", "싸다", "빠르다", "다르다", "느리다", "춥다", "덥다", "맵다", "쉽다", "어렵다", "무겁다", "가볍다", "가깝다", "고맙다",
        "반갑다", "즐겁다", "무섭다", "귀엽다", "아름답다", "피곤하다", "편하다", "불편하다", "중요하다", "필요하다", "행복하다", "건강하다", "조용하다", "따뜻하다",
        "시원하다", "깨끗하다", "유명하다", "친절하다", "복잡하다", "간단하다", "이상하다", "심심하다", "젊다", "밝다", "어둡다", "짜다", "달다",
        "괜찮다", "부럽다", "아쉽다", "외롭다", "부끄럽다", "시끄럽다", "부드럽다", "뜨겁다", "차갑다", "답답하다", "억울하다", "민망하다", "지루하다", "초라하다",
        "평범하다", "죄송하다", "한심하다", "친하다", "부족하다", "미약하다", "약하다", "강하다", "불쌍하다", "뿌듯하다", "위험하다", "어색하다", "서투르다", "얇다", "두껍다",
    ]

    /// Known not to be an action. Not complete, so it's a safety net, not a rule.
    public var isAdjective: Bool { Self.adjectives.contains(ko) }

    public init?(_ text: String) {
        let ko = Library.clean(text)
        let stem = Array(ko.dropLast())
        guard ko.hasSuffix("다"), let last = stem.last.flatMap(Syllable.init), !Self.unclear.contains(ko) else { return nil }
        func ends(in list: [String]) -> Bool { list.contains { ko.hasSuffix($0) } }
        switch last.final {
        case 0: kind = .vowel
        case Syllable.l: kind = .l
        case Syllable.d: kind = ends(in: Self.irregularD) ? .d : .consonant
        case Syllable.b: kind = ends(in: Self.regularB) ? .consonant : .b
        case Syllable.s: kind = ends(in: Self.irregularS) ? .s : .consonant
        case Syllable.h: guard ends(in: Self.regularH) else { return nil }; kind = .consonant
        default: kind = .consonant
        }
        self.ko = ko
        self.stem = stem
    }

    /// Whether this ending goes with it.
    func takes(_ ending: Ending) -> Bool {
        switch ending {
        case .adjective: isAdjective
        case .neun, .nda: !isAdjective
        case .o: kind == .vowel
        case .noun, .ordinal: false
        default: true
        }
    }

    // MARK: Forms

    public func form(_ ending: Ending) -> String {
        switch ending {
        case .eu(let rest): return soft + (takesEu ? "으" : "") + rest
        case .l(let rest): return takesEu ? soft + "을" + rest : Self.closing(soft, with: Syllable.l) + rest
        case .n(let rest): return takesEu ? soft + "은" + rest : Self.closing(soft, with: Syllable.n) + rest
        case .neun(let rest): return (kind == .l ? Self.closing(String(stem), with: 0) : String(stem)) + rest
        case .plain(let rest): return String(stem) + rest
        case .eo(let rest): return connected + rest
        case .past(let rest): return Self.closing(connected, with: Syllable.ss) + "을" + rest
        case .ss(let rest): return Self.closing(connected, with: Syllable.ss) + rest
        case .na(let rest): return (kind == .l ? Self.closing(soft, with: 0) : soft + (takesEu ? "으" : "")) + rest
        case .nda(let rest): return ([.vowel, .l].contains(kind) ? Self.closing(String(stem), with: Syllable.n) : String(stem) + "는") + rest
        case .adjective(let rest): return String(stem) + rest
        case .o(let rest): return String(stem) + "오" + rest
        case .noun, .ordinal: return ko
        }
    }

    /// A form a learner might write by mistake, which is never right.
    public func mistake(_ ending: Ending) -> String {
        let stem = String(stem), last = Syllable(self.stem.last!)!
        let other = [0, 8].contains(last.vowel) ? "어" : "아"
        switch ending {
        case .eu(let rest): return kind == .consonant ? stem + rest : stem + "으" + rest
        case .l(let rest): return kind == .consonant ? stem + "으" + "는" + rest : stem + "을" + rest
        case .n(let rest): return kind == .consonant ? stem + "으" + "는" + rest : stem + "은" + rest
        case .neun(let rest): return kind == .l ? stem + rest : stem + "으" + rest
        case .plain(let rest): return stem + "으" + rest
        case .eo(let rest): return stem + (ko.hasSuffix("하다") ? "아" : other) + rest
        case .past(let rest): return Self.closing(stem + (ko.hasSuffix("하다") ? "아" : other), with: Syllable.ss) + "을" + rest
        case .ss(let rest): return Self.closing(stem + (ko.hasSuffix("하다") ? "아" : other), with: Syllable.ss) + rest
        case .na(let rest): return kind == .vowel ? stem + "으" + rest : stem + rest
        case .nda(let rest): return [.vowel, .l].contains(kind) ? stem + "는" + rest : stem + rest
        case .adjective(let rest): return stem + "는" + rest
        case .o(let rest): return stem + "으오" + rest
        case .noun, .ordinal: return stem
        }
    }

    /// The rule behind the form, in a line.
    public func rule(for ending: Ending) -> String {
        switch ending {
        case .neun: return kind == .l ? "ㄹ drops out before ㄴ." : "It goes straight onto the stem."
        case .plain: return "It goes straight onto the stem."
        case .adjective, .o: return "It goes straight onto the stem."
        case .noun, .ordinal: return ""
        case .nda:
            return kind == .vowel ? "After a vowel, add ㄴ." : kind == .l ? "ㄹ drops out and ㄴ takes its place." : "After a final consonant, add 는."
        case .eo, .past, .ss:
            if ko.hasSuffix("하다") { return "하 becomes 해." }
            let last = Syllable(stem.last!)!
            switch kind {
            case .d: return "\(ko): ㄷ becomes ㄹ before a vowel."
            case .b: return "\(ko): ㅂ becomes 우 or 오 before a vowel."
            case .s: return "\(ko): ㅅ drops out before a vowel."
            default: break
            }
            if last.vowel == 18, last.final == 0 { return isReu ? "르 becomes ㄹ라 or ㄹ러." : "ㅡ drops out before 아 or 어." }
            return [0, 2, 8].contains(last.vowel) ? "After ㅏ or ㅗ, it’s 아." : "After any vowel but ㅏ or ㅗ, it’s 어."
        case .eu, .l, .n, .na:
            switch kind {
            case .vowel: return "No final consonant, so no 으."
            case .consonant: return "After a final consonant, add 으."
            case .l:
                switch ending { case .n, .na: return "ㄹ drops out before ㄴ."; default: break }
                return "After a final ㄹ, there’s no 으."
            case .d: return "\(ko): ㄷ becomes ㄹ before a vowel."
            case .b: return "\(ko): ㅂ becomes 우 before a vowel."
            case .s: return "\(ko): ㅅ drops out, but 으 stays."
            }
        }
    }

    // MARK: Pieces

    private var isReu: Bool { ko.hasSuffix("르다") && !Self.plainReu.contains { ko.hasSuffix($0) } }
    private var takesEu: Bool { [.consonant, .d, .s].contains(kind) }

    /// The stem as it stands before 으 or a vowel.
    private var soft: String {
        switch kind {
        case .vowel, .consonant, .l: String(stem)
        case .d: Self.closing(String(stem), with: Syllable.l)
        case .b: Self.closing(String(stem), with: 0) + "우"
        case .s: Self.closing(String(stem), with: 0)
        }
    }

    /// The stem with 아 or 어, drawn together the usual way.
    private var connected: String {
        if ko.hasSuffix("하다") { return String(stem.dropLast()) + "해" }
        if kind == .b { return Self.closing(String(stem), with: 0) + (["돕다", "곱다"].contains { ko.hasSuffix($0) } ? "와" : "워") }
        var last = Syllable(stem.last!)!
        let isBright = [0, 2, 8].contains(last.vowel)
        guard last.final == 0 else { return soft + (isBright ? "아" : "어") }
        var head = String(stem.dropLast())
        switch last.vowel {
        case 8: last.vowel = 9 // ㅗ, ㅘ
        case 13: last.vowel = 14 // ㅜ, ㅝ
        case 20: last.vowel = 6 // ㅣ, ㅕ
        case 11: last.vowel = 10 // ㅚ, ㅙ
        case 16, 19: return String(stem) + "어" // ㅟ, ㅢ
        case 18:
            let before = head.last.flatMap(Syllable.init)
            last.vowel = before.map { [0, 2, 8].contains($0.vowel) } == true ? 0 : 4
            if isReu { head = Self.closing(head, with: Syllable.l) }
        default: break
        }
        return head + String(last.character)
    }

    private static func closing(_ text: String, with final: Int) -> String {
        guard var last = text.last.flatMap(Syllable.init) else { return text }
        // A final ㄹ gives way to ㄴ, and stays as it is for ㄹ
        last.final = final
        return String(text.dropLast()) + String(last.character)
    }
}

/// One block of Hangul, taken apart.
struct Syllable {
    static let n = 4, d = 7, l = 8, b = 17, s = 19, ss = 20, h = 27
    var initial: Int, vowel: Int, final: Int

    init?(_ character: Character) {
        guard let value = String(character).precomposedStringWithCanonicalMapping.unicodeScalars.first?.value, (0xAC00...0xD7A3).contains(value) else { return nil }
        let i = Int(value) - 0xAC00
        (initial, vowel, final) = (i / 588, i % 588 / 28, i % 28)
    }
    var character: Character { Character(Unicode.Scalar(UInt32(0xAC00 + initial * 588 + vowel * 28 + final))!) }
}

// MARK: Naming an ending

extension Verb {
    /// The ending of a conjugated form as a textbook writes it: ~아/어서 for 부끄러워서. Nil if it can't be told.
    public func ending(of text: String) -> String? {
        let text = Library.clean(text)
        guard text != ko else { return nil }
        /// What follows, if it starts with one of these. "" stands for nothing following.
        func rest(after start: String, _ allowed: [String]) -> String? {
            guard text.hasPrefix(start) else { return nil }
            let rest = String(text.dropFirst(start.count))
            return allowed.contains { $0.isEmpty ? rest.isEmpty : rest.hasPrefix($0) } ? rest : nil
        }
        let stem = String(stem), dropped = form(.na(""))
        let past = form(.ss(""))
        if text.hasPrefix(past), text != past { return "~았/었" + text.dropFirst(past.count) }

        if rest(after: stem, ["습니"]) != nil { return "~ㅂ/" + text.dropFirst(stem.count) }
        if kind == .vowel || kind == .l, let rest = rest(after: Self.closing(dropped, with: Syllable.b), ["니다", "니까"]) { return "~ㅂ/습" + rest }

        // 들 of 들다 is its stem as well as its ~(으)ㄹ form, so the ending decides
        let future = form(.l("")), clear = ["게요", "걸", "까", "수록", "래", "뿐", "텐", "만"]
        if let rest = rest(after: future, future == stem ? clear : clear + ["", " ", "게", "지", "거", "때"]) { return "~(으)ㄹ" + rest }
        let present = form(.n(""))
        if let rest = rest(after: present, ["다", "단"]), kind == .vowel || kind == .l { return "~ㄴ/는" + rest }
        if let rest = rest(after: stem, ["는다", "는단"]) { return "~ㄴ/" + rest }
        if let rest = rest(after: present, ["", " ", "데", "지", "가"]) { return "~(으)ㄴ" + rest }

        // ㄹ is gone before these: 만드세요, 만드는
        if let rest = rest(after: dropped, ["세", "시", "십", "니까"]) { return "~(으)" + rest }
        if kind == .l, let rest = rest(after: dropped, ["는", "네", "느", "니"]) { return "~" + rest }
        if let rest = rest(after: form(.eu("")), ["면", "며", "려", "러", "므로", "니까", "라고", "라는", "라면"]) { return "~(으)" + rest }
        // 가 of 가다 is its stem as well as its ~아/어 form
        let connected = form(.eo("")), clearer = ["", " ", "서", "요", "도", "야", "라", "봐", "보", "줘", "주", "버", "하", "해", "져", "졌", "지는", "지다", "지고", "진"]
        if let rest = rest(after: connected, connected == stem ? clearer.filter { !["지는", "지다", "지고"].contains($0) } : clearer) {
            // 가도록 and 가더라 go on the stem
            if !(connected == stem && rest.hasPrefix("도록")) { return "~아/어" + rest }
        }
        return rest(after: stem, ["고", "지", "게", "거", "기", "네", "는", "던", "더", "도록", "자", "다", "구", "군", "냐", "느", "든", "겠", "잖", "니", "나"]).map { "~" + $0 }
    }
}
