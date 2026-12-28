import Foundation

var failures = 0
func check(_ condition: Bool, _ name: String) {
    print("\(condition ? "PASS" : "FAIL"): \(name)")
    if !condition { failures += 1 }
}

let text = "Cat cat CAT"
check(TextSearch.matches(of: "cat", in: text, caseSensitive: true) == [NSRange(location: 4, length: 3)], "case sensitive")
check(TextSearch.matches(of: "cat", in: text, caseSensitive: false).count == 3, "case insensitive")
check(TextSearch.matches(of: "", in: text, caseSensitive: false).isEmpty, "empty query")
check(TextSearch.matches(of: "aa", in: "aaaa", caseSensitive: true).count == 2, "no overlapping matches")
let emoji = "😀x😀x"
let found = TextSearch.matches(of: "x", in: emoji, caseSensitive: true)
check(found == [NSRange(location: 2, length: 1), NSRange(location: 5, length: 1)], "UTF-16 offsets after emoji")
check(TextSearch.replacing(found, in: emoji, with: "yy") == "😀yy😀yy", "replace all with emoji")
check(TextSearch.matches(of: "é", in: "cafe\u{301}", caseSensitive: true).first == NSRange(location: 3, length: 2), "composed matches decomposed")
check(TextSearch.index(atOrAfter: 3, in: found) == 1, "next from cursor")
check(TextSearch.index(atOrAfter: 99, in: found) == 0, "wraps to top")
check(TextSearch.step(0, by: -1, count: 3) == 2, "previous wraps")
check(TextSearch.typos(in: "retrun teh_value; the").map(\.original) == ["retrun"], "typos are whole words only")
check(TextSearch.typos(in: "#include <iostream>\nint main() { return 0; }").isEmpty, "correct code not flagged")
exit(failures == 0 ? 0 : 1)
