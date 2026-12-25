import Foundation
import SwiftUI

/// What a line of terminal output is, which decides its colour.
enum ConsoleKind {
    case output      // what the running program prints
    case error       // compiler errors, tracebacks, failed runs, SQL errors
    case warning     // compiler warnings, cancelled / stopped notices
    case compiler    // compiler progress and notes, SQL result headers
    case system      // "$ Run", "Running…", terminal housekeeping
    case success     // clean exits, "OK" lines
    case input       // what you typed into the terminal

    var color: Color {
        switch self {
        case .output:   return Color(red: 0.88, green: 0.96, blue: 0.92)
        case .error:    return Color(red: 1.00, green: 0.38, blue: 0.47)
        case .warning:  return Color(red: 1.00, green: 0.80, blue: 0.35)
        case .compiler: return Color(red: 0.46, green: 0.84, blue: 1.00)
        case .system:   return Color(red: 0.62, green: 0.58, blue: 0.80)
        case .success:  return Color(red: 0.42, green: 0.96, blue: 0.66)
        case .input:    return Color(red: 0.84, green: 0.66, blue: 1.00)
        }
    }
}

/// Decides the kind of each line from its text. Compiler diagnostics and Python tracebacks span
/// several lines (message, source excerpt, caret), so the previous line's kind carries forward to
/// the indented lines that follow it.
struct ConsoleClassifier {
    private var carry: ConsoleKind?

    /// Kind of `line` given the current state; does not change the state.
    func peek(_ line: String) -> ConsoleKind { evaluate(line).kind }

    mutating func commit(_ line: String) -> ConsoleKind {
        let result = evaluate(line)
        carry = result.carry
        return result.kind
    }

    mutating func reset() { carry = nil }

    private func evaluate(_ line: String) -> (kind: ConsoleKind, carry: ConsoleKind?) {
        if line.hasPrefix("$ ") || line.hasPrefix("Kodex •") || line.hasPrefix("Brace •") || line == "Running…" { return (.system, nil) }
        if line.hasPrefix("Compiling ") { return (.compiler, nil) }
        if line.hasPrefix("Compilation failed") || line.hasPrefix("RUN FAILED") || line.hasPrefix("SQL ERROR")
            || line.hasPrefix("Error:") || line.hasPrefix("WAMR runtime") || line.hasPrefix("Runtime error") {
            return (.error, nil)
        }
        if line.hasPrefix("[Process finished") {
            return (line.hasPrefix("[Process finished with exit code 0 ") ? .success : .error, nil)
        }
        if line.hasPrefix("[Cancelled") || line.hasPrefix("[Program stopped") || line.hasPrefix("[Still stopping") {
            return (.warning, nil)
        }
        if let diagnostic = ConsoleClassifier.diagnosticKind(line) { return (diagnostic, diagnostic) }
        if line.hasPrefix("Traceback (most recent call last)") { return (.error, .error) }
        if let carried = carry {
            let first = line.first
            if first == " " || first == "\t" || first == "^" || first == "~" || first == "|" {
                return (carried, carried)
            }
            if carried == .error, ConsoleClassifier.looksLikeExceptionLine(line) { return (.error, nil) }
        }
        if ConsoleClassifier.looksLikeExceptionLine(line) { return (.error, nil) }
        return (.output, nil)
    }

    /// "main.c:4:5: error: ...", "wasm-ld: error: ...", "N errors generated."
    private static func diagnosticKind(_ line: String) -> ConsoleKind? {
        if line.contains(" generated.") {
            if line.contains("error") { return .error }
            if line.contains("warning") { return .warning }
        }
        let markers: [(String, ConsoleKind)] = [
            (": fatal error:", .error), (": error:", .error),
            (": warning:", .warning), (": note:", .compiler), (": remark:", .compiler)
        ]
        for (marker, kind) in markers where line.contains(marker) { return kind }
        return nil
    }

    /// "ValueError: bad", "ZeroDivisionError: division by zero", "KeyboardInterrupt"
    private static func looksLikeExceptionLine(_ line: String) -> Bool {
        guard let first = line.first, first.isLetter, first.isUppercase else { return false }
        let head = line.prefix(while: { $0.isLetter || $0.isNumber || $0 == "_" || $0 == "." })
        if head.hasSuffix("Error") || head.hasSuffix("Exception") { return true }
        if head == "KeyboardInterrupt" || head == "SystemExit" { return true }
        return head.hasSuffix("Warning") && line.contains(":")
    }
}

/// Output panel model. `append` is thread-safe and may be called from any thread;
/// UI updates are coalesced (about 25 per second) so heavy output cannot freeze SwiftUI.
final class ConsoleModel: ObservableObject {
    @Published private(set) var text: String
    /// The same text with a colour per line (what the terminal shows).
    @Published private(set) var styled = AttributedString()
    @Published private(set) var revision: Int = 0

    private let lock = NSLock()
    private var pending: [(text: String, kind: ConsoleKind?)] = []
    private var flushScheduled = false
    private var capture = ""
    private let maxCharacters = 200_000
    private let maxCaptureCharacters = 2_000_000
    private let maxLines = 3_000

    // Main thread only.
    private var classifier = ConsoleClassifier()
    private var lineStore: [(text: String, kind: ConsoleKind)] = []
    private var committed = AttributedString()
    private var partial = ""
    private var partialForced: ConsoleKind?

    init(initial: String = "Brace • Workspace ready\n") {
        text = initial
        consume(initial, forced: .system)
        styled = committed
    }

    /// Thread-safe. `kind` forces the colour of the appended lines; nil classifies them by content.
    func append(_ chunk: String, kind: ConsoleKind? = nil) {
        guard !chunk.isEmpty else { return }
        lock.lock()
        pending.append((chunk, kind))
        if capture.count < maxCaptureCharacters { capture += chunk }
        let needsSchedule = !flushScheduled
        flushScheduled = true
        lock.unlock()
        if needsSchedule {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.04) { [weak self] in
                self?.flush()
            }
        }
    }

    /// Main thread only.
    func flush() {
        lock.lock()
        let chunks = pending
        pending = []
        flushScheduled = false
        lock.unlock()
        guard !chunks.isEmpty else { return }
        var combined = text
        for chunk in chunks {
            combined += chunk.text
            consume(chunk.text, forced: chunk.kind)
        }
        if combined.count > maxCharacters {
            combined = "… (earlier output trimmed)\n" + String(combined.suffix(maxCharacters))
        }
        text = combined
        styled = committed + partialStyled()
        revision += 1
    }

    /// Everything currently shown, line by line with its kind (main thread). Used by the selectable terminal view.
    func segments() -> [(text: String, kind: ConsoleKind)] {
        var out = lineStore.map { (text: $0.text + "\n", kind: $0.kind) }
        if !partial.isEmpty { out.append((text: partial, kind: partialForced ?? classifier.peek(partial))) }
        return out
    }

    /// Main thread only.
    func clear(message: String) {
        lock.lock()
        pending = []
        flushScheduled = false
        lock.unlock()
        classifier.reset()
        lineStore = []
        committed = AttributedString()
        partial = ""
        partialForced = nil
        text = message
        consume(message, forced: .system)
        styled = committed
        revision += 1
    }

    // MARK: - Styling (main thread)

    private func consume(_ chunk: String, forced: ConsoleKind?) {
        var rest = Substring(chunk)
        while let newline = rest.firstIndex(of: "\n") {
            let line = partial + String(rest[rest.startIndex..<newline])
            let kind = partialForced ?? forced ?? classifier.commit(line)
            if partialForced != nil || forced != nil { classifier.reset() }
            commit(line: line, kind: kind)
            partial = ""
            partialForced = nil
            rest = rest[rest.index(after: newline)...]
        }
        if !rest.isEmpty {
            partial += rest
            if partialForced == nil { partialForced = forced }
        }
    }

    private func commit(line: String, kind: ConsoleKind) {
        lineStore.append((line, kind))
        committed += ConsoleModel.styledLine(line + "\n", kind)
        if lineStore.count > maxLines + 500 {
            lineStore.removeFirst(lineStore.count - maxLines)
            var rebuilt = ConsoleModel.styledLine("… (earlier output trimmed)\n", .system)
            for entry in lineStore { rebuilt += ConsoleModel.styledLine(entry.text + "\n", entry.kind) }
            committed = rebuilt
        }
    }

    /// The unfinished last line (for example a prompt such as "Name? ") is shown immediately.
    private func partialStyled() -> AttributedString {
        guard !partial.isEmpty else { return AttributedString() }
        return ConsoleModel.styledLine(partial, partialForced ?? classifier.peek(partial))
    }

    private static func styledLine(_ text: String, _ kind: ConsoleKind) -> AttributedString {
        var piece = AttributedString(text)
        piece.foregroundColor = kind.color
        return piece
    }

    /// Non-consuming view of the captured output (used by the self-test to wait for a marker).
    func captureSnapshot() -> String {
        lock.lock()
        defer { lock.unlock() }
        return capture
    }

    /// Returns everything appended since the last call (used by the self-test).
    func takeCapture() -> String {
        lock.lock()
        defer { lock.unlock() }
        let value = capture
        capture = ""
        return value
    }
}

/// Decodes a byte stream into text without splitting multi-byte UTF-8 characters.
struct UTF8StreamDecoder {
    private var carry: [UInt8] = []

    mutating func decode(_ bytes: [UInt8]) -> String {
        carry.append(contentsOf: bytes)
        var cut = carry.count
        var index = carry.count - 1
        var steps = 0
        while index >= 0 && steps < 4 {
            let byte = carry[index]
            if byte & 0xC0 == 0x80 {          // continuation byte: keep walking back
                index -= 1
                steps += 1
                continue
            }
            let needed: Int = byte >= 0xF0 ? 4 : (byte >= 0xE0 ? 3 : (byte >= 0xC0 ? 2 : 1))
            if needed > carry.count - index { cut = index }
            break
        }
        let head = Array(carry[0..<cut])
        carry = Array(carry[cut...])
        return String(decoding: head, as: UTF8.self)
    }

    mutating func flush() -> String {
        let value = String(decoding: carry, as: UTF8.self)
        carry = []
        return value
    }
}
