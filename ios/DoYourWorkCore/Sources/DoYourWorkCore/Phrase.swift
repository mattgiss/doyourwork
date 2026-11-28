import Foundation

/// Plain-English sentences about chores, so the app talks like a person: "Sam emptied the kids
/// bathroom trash today." Chore names are written as instructions ("empty kids bathroom trash"),
/// so the first word is put in the past tense. The same rules as Android's Phrase.kt.
public enum Phrase {
    private static let irregular: [String: String] = [
        "bring": "brought", "buy": "bought", "do": "did", "feed": "fed", "get": "got", "give": "gave",
        "go": "went", "hang": "hung", "lay": "laid", "leave": "left", "make": "made", "put": "put",
        "read": "read", "ride": "rode", "run": "ran", "set": "set", "shut": "shut", "sweep": "swept",
        "take": "took", "throw": "threw", "write": "wrote", "sit": "sat", "spin": "spun", "hide": "hid",
        "beat": "beat", "sell": "sold", "tell": "told", "find": "found", "hold": "held", "keep": "kept",
        "cut": "cut", "shake": "shook", "wring": "wrung", "split": "split", "spread": "spread", "dig": "dug", "hit": "hit", "let": "let",
        "blow": "blew", "grow": "grew", "draw": "drew", "fly": "flew", "drive": "drove", "eat": "ate", "break": "broke",
        "wake": "woke", "wear": "wore", "send": "sent", "lend": "lent", "spend": "spent", "build": "built", "bend": "bent",
        "stick": "stuck", "teach": "taught", "catch": "caught", "pay": "paid", "wind": "wound", "freeze": "froze",
    ]
    /// Short verbs that double their last letter: scrub → scrubbed.
    private static let doubles: Set<String> = ["scrub", "mop", "wrap", "chop", "prep", "drop", "plan", "stir", "pat", "rub", "tap", "trim", "stop", "dip", "plug", "pop", "tug", "hug", "jog",
                                                    // Irregular in the past (put → put), but doubled before -ing: putting.
                                                    "put", "cut", "get", "set", "sit", "run", "shut", "spin", "dig", "hit", "let"]
    /// Words that start a chore name but aren't something you do ("dishes", "trash out").
    private static let notVerbs: Set<String> = ["the", "a", "an", "my", "your", "all", "dishes", "laundry", "trash", "bed", "room", "homework"]
    /// Words after which "the" would read wrong: "feed the fish", "take out the trash", "fold and put away".
    private static let noArticleAfter: Set<String> = ["out", "up", "down", "off", "away", "in", "on", "over", "around", "the", "a", "an", "my", "your",
                                                      "his", "her", "their", "our", "all", "some", "every", "and", "or", "with", "to", "for", "at", "from", "into", "of"]

    /// "empty" → "emptied", "sweep" → "swept", "wipe" → "wiped", "scrub" → "scrubbed".
    public static func past(_ verb: String) -> String {
        let v = verb.lowercased()
        let out: String
        if let irr = irregular[v] { out = irr }
        else if doubles.contains(v) { out = v + String(v.last!) + "ed" }
        else if v.hasSuffix("e") { out = v + "d" }
        else if v.count > 1, v.hasSuffix("y"), !"aeiou".contains(v[v.index(v.endIndex, offsetBy: -2)]) { out = String(v.dropLast()) + "ied" }
        else { out = v + "ed" }
        return verb.first?.isUppercase == true ? out.prefix(1).uppercased() + out.dropFirst() : out
    }

    /// What someone did, as the second half of a sentence: "emptied the kids bathroom trash". A name
    /// that doesn't start with a verb is said as it is: "did dishes".
    public static func did(_ chore: String) -> String {
        let t = trimmed(chore)
        if t.isEmpty { return "did a chore" }
        return phrase(chore, verb: past) ?? "did \(t)"
    }

    /// "blow" → "blowing", "make" → "making", "tie" → "tying", "scrub" → "scrubbing".
    public static func ing(_ verb: String) -> String {
        let v = verb.lowercased()
        let out: String
        if v.hasSuffix("ie") { out = String(v.dropLast(2)) + "ying" }
        else if doubles.contains(v) { out = v + String(v.last!) + "ing" }
        else if v.count > 2, v.hasSuffix("e"), !v.hasSuffix("ee"), !v.hasSuffix("oe"), !v.hasSuffix("ye") { out = String(v.dropLast()) + "ing" }
        else { out = v + "ing" }
        return verb.first?.isUppercase == true ? out.prefix(1).uppercased() + out.dropFirst() : out
    }

    /// A chore name as words: the first one changed by `verb`, "the" put in where it reads right,
    /// or nil for a name that doesn't start with something you do ("dishes").
    private static func phrase(_ chore: String, verb: (String) -> String) -> String? {
        let words = chore.trimmingCharacters(in: .whitespacesAndNewlines).split(whereSeparator: \.isWhitespace).map(String.init)
        guard let first = words.first, !notVerbs.contains(first.lowercased()), first.allSatisfy({ $0.isLetter || $0 == "'" }) else { return nil }
        var rest = Array(words.dropFirst())
        let article = !rest.isEmpty && !noArticleAfter.contains(rest[0].lowercased()) && !(rest[0].first?.isNumber ?? false)
        // A second verb joined by "and" changes like the first: "folding and putting away laundry".
        if rest.count > 1, rest[0].lowercased() == "and", !notVerbs.contains(rest[1].lowercased()), rest[1].allSatisfy({ $0.isLetter || $0 == "'" }) {
            rest[1] = verb(rest[1])
        }
        return ([verb(first)] + (article ? ["the"] : []) + rest).joined(separator: " ")
    }

    private static func trimmed(_ chore: String) -> String { chore.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// What someone's in the middle of: "is blowing the leaves"; "is doing dishes".
    public static func doing(_ chore: String) -> String {
        "is " + (phrase(chore, verb: ing) ?? (trimmed(chore).isEmpty ? "doing a chore" : "doing \(trimmed(chore))"))
    }

    /// A chore after "to": "load the dishwasher"; "do dishes".
    public static func toDo(_ chore: String) -> String {
        phrase(chore, verb: { $0.lowercased() == $0 ? $0 : $0.lowercased() }) ?? (trimmed(chore).isEmpty ? "do a chore" : "do \(trimmed(chore))")
    }

    /// "Push is blowing the leaves today."
    public static func doingSentence(_ name: String, _ chore: String) -> String {
        "\(name.prefix(1).uppercased() + name.dropFirst()) \(doing(chore)) today."
    }

    /// "today", "yesterday", "on Thursday" within the week, else "on Nov 12".
    public static func when(_ day: Date, today: Date, calendar: Calendar) -> String {
        let d = calendar.startOfDay(for: day), t = calendar.startOfDay(for: today)
        let days = calendar.dateComponents([.day], from: d, to: t).day ?? 0
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US"); f.calendar = calendar; f.timeZone = calendar.timeZone
        switch days {
        case 0: return "today"
        case 1: return "yesterday"
        case 2..<7: f.dateFormat = "EEEE"; return "on " + f.string(from: d)
        default: f.dateFormat = "MMM d"; return "on " + f.string(from: d)
        }
    }

    /// "Sam emptied the kids bathroom trash today."
    public static func sentence(_ name: String, _ chore: String, on day: Date, today: Date, calendar: Calendar) -> String {
        // A sentence starts with a capital, even when someone's username doesn't.
        "\(name.prefix(1).uppercased() + name.dropFirst()) \(did(chore)) \(when(day, today: today, calendar: calendar))."
    }

    /// "1 chore", "3 chores"; "1 minute", "25 minutes".
    public static func count(_ n: Int, _ word: String) -> String { "\(n) \(word)\(n == 1 ? "" : "s")" }
}
