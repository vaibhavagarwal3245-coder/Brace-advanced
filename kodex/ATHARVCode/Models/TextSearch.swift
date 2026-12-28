import Foundation

/// Find/replace logic. All ranges are UTF-16 `NSRange`s, which is what UITextView and Runestone use.
enum TextSearch {
    static func matches(of query: String, in text: String, caseSensitive: Bool) -> [NSRange] {
        let source = text as NSString
        guard !query.isEmpty, source.length > 0 else { return [] }
        let options: NSString.CompareOptions = caseSensitive ? [] : [.caseInsensitive]
        var result: [NSRange] = []
        var start = 0
        while start < source.length {
            let found = source.range(of: query, options: options,
                                     range: NSRange(location: start, length: source.length - start))
            if found.location == NSNotFound || found.length == 0 { break }
            result.append(found)
            start = NSMaxRange(found)
        }
        return result
    }

    /// First match at or after `location`, wrapping to the top.
    static func index(atOrAfter location: Int, in matches: [NSRange]) -> Int? {
        if matches.isEmpty { return nil }
        return matches.firstIndex { $0.location >= location } ?? 0
    }

    static func step(_ index: Int, by delta: Int, count: Int) -> Int {
        count > 0 ? ((index + delta) % count + count) % count : 0
    }

    static func replacing(_ ranges: [NSRange], in text: String, with replacement: String) -> String {
        let result = NSMutableString(string: text)
        for range in ranges.sorted(by: { $0.location > $1.location }) {
            result.replaceCharacters(in: range, with: replacement)
        }
        return result as String
    }

    struct Typo: Equatable {
        let range: NSRange
        let original: String
        let suggestion: String
    }

    /// Only known misspellings, matched as whole words with exact case, so correct code is never flagged.
    private static let knownTypos: [String: String] = [
        "iosteam": "iostream", "iostrem": "iostream", "inlcude": "include", "incldue": "include",
        "pritnf": "printf", "prinft": "printf", "pirnt": "print", "pritn": "print",
        "retrun": "return", "retrn": "return", "reutrn": "return", "naemspace": "namespace",
        "fucntion": "function", "funtion": "function", "slef": "self", "improt": "import",
        "teh": "the", "adn": "and", "recieve": "receive", "seperate": "separate",
        "occured": "occurred", "definately": "definitely", "accomodate": "accommodate",
    ]

    static func typos(in text: String, limit: Int = 8) -> [Typo] {
        guard let regex = try? NSRegularExpression(pattern: "[\\p{L}\\p{N}_]+") else { return [] }
        let source = text as NSString
        var result: [Typo] = []
        regex.enumerateMatches(in: text, range: NSRange(location: 0, length: source.length)) { match, _, stop in
            guard let range = match?.range else { return }
            let word = source.substring(with: range)
            if let fix = knownTypos[word] {
                result.append(Typo(range: range, original: word, suggestion: fix))
                if result.count >= limit { stop.pointee = true }
            }
        }
        return result
    }
}
