import Foundation
import SQLite3

/// One line of SQL output and how it should be coloured.
struct SQLLine {
    let text: String
    let kind: ConsoleKind
}

/// An open SQLite database. The file lives in the project folder, so Python (`import sqlite3`) and
/// C/C++ (`#include <sqlite3.h>`) programs open the very same file and see the same data.
final class SQLSession {
    let url: URL
    private var db: OpaquePointer?
    private static let maxRowsShown = 500
    private static let maxColumnWidth = 48

    init?(url: URL) {
        self.url = url
        var handle: OpaquePointer?
        let flags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX
        guard sqlite3_open_v2(url.path, &handle, flags, nil) == SQLITE_OK, let opened = handle else {
            if let handle { sqlite3_close(handle) }
            return nil
        }
        db = opened
        sqlite3_busy_timeout(opened, 3000)
        // Desktop-style SQL: "text" falls back to a string when it is not a column name.
        atharv_sqlite_enable_dqs(UnsafeMutableRawPointer(opened))
        sqlite3_exec(opened, "PRAGMA foreign_keys = ON;", nil, nil, nil)
    }

    deinit {
        if let db { sqlite3_close(db) }
    }

    /// True between BEGIN and COMMIT/ROLLBACK (other programs cannot write meanwhile).
    var inTransaction: Bool {
        guard let db else { return false }
        return sqlite3_get_autocommit(db) == 0
    }

    func isComplete(_ sql: String) -> Bool { sqlite3_complete(sql) != 0 }

    // MARK: - Running SQL

    /// Runs every statement in `script`, one after the other, and returns the output of each.
    /// Stops at the first error, like the `sqlite3` command-line tool run with `-bail`.
    func run(_ script: String) -> [SQLLine] {
        guard let db else { return [SQLLine(text: "Error: the database is not open.\n", kind: .error)] }
        var output: [SQLLine] = []
        let bytes = Array(script.utf8CString)          // NUL-terminated
        bytes.withUnsafeBufferPointer { (buffer: UnsafeBufferPointer<CChar>) -> Void in
            guard let base = buffer.baseAddress else { return }
            var offset = 0
            while offset < bytes.count - 1 {
                var statement: OpaquePointer?
                var tail: UnsafePointer<CChar>?
                let start = base + offset
                let status = sqlite3_prepare_v2(db, start, -1, &statement, &tail)
                guard status == SQLITE_OK else {
                    output.append(SQLLine(text: "Error: \(String(cString: sqlite3_errmsg(db)))\n", kind: .error))
                    return
                }
                let consumed = tail.map { start.distance(to: $0) } ?? 0
                guard consumed > 0 else { return }
                offset += consumed
                guard let statement else { continue }       // blank text or a comment
                defer { sqlite3_finalize(statement) }
                if !runStatement(statement, db: db, into: &output) { return }
            }
        }
        return output
    }

    /// Returns false when the statement failed.
    private func runStatement(_ statement: OpaquePointer, db: OpaquePointer, into output: inout [SQLLine]) -> Bool {
        let started = Date()
        let columnCount = Int(sqlite3_column_count(statement))
        let names = (0..<columnCount).map { index -> String in
            sqlite3_column_name(statement, Int32(index)).map { String(cString: $0) } ?? "col\(index + 1)"
        }
        var rows: [[String]] = []
        var truncated = 0
        var step = sqlite3_step(statement)
        while step == SQLITE_ROW {
            if rows.count < SQLSession.maxRowsShown {
                rows.append((0..<columnCount).map { index -> String in
                    if sqlite3_column_type(statement, Int32(index)) == SQLITE_NULL { return "NULL" }
                    return sqlite3_column_text(statement, Int32(index)).map { String(cString: $0) } ?? ""
                })
            } else {
                truncated += 1
            }
            step = sqlite3_step(statement)
        }
        let elapsed = String(format: "%.3f", Date().timeIntervalSince(started))
        guard step == SQLITE_DONE else {
            output.append(SQLLine(text: "Error: \(String(cString: sqlite3_errmsg(db)))\n", kind: .error))
            return false
        }
        if columnCount > 0 {
            output.append(contentsOf: SQLSession.table(names: names, rows: rows))
            if truncated > 0 { output.append(SQLLine(text: "… \(truncated) more row(s) not shown\n", kind: .warning)) }
            let total = rows.count + truncated
            output.append(SQLLine(text: "\(total) row\(total == 1 ? "" : "s") • \(elapsed)s\n", kind: .success))
        } else {
            let changed = sqlite3_changes(db)
            output.append(SQLLine(text: "OK • \(changed) row\(changed == 1 ? "" : "s") changed • \(elapsed)s\n", kind: .success))
        }
        return true
    }

    /// MySQL Command Line Client-style ASCII result table.
    /// Uses only +, -, and | borders; rows are not separated by extra rules.
    static func table(names: [String], rows: [[String]]) -> [SQLLine] {
        guard !names.isEmpty else { return [] }

        func clip(_ value: String) -> String {
            let flat = value.replacingOccurrences(of: "\n", with: " ")
                .replacingOccurrences(of: "\r", with: " ")
            return flat.count > maxColumnWidth
                ? String(flat.prefix(maxColumnWidth - 3)) + "..."
                : flat
        }

        let headers = names.map(clip)
        let shownRows = rows.map { row in
            headers.indices.map { index in clip(index < row.count ? row[index] : "") }
        }
        var widths = headers.map { max(1, $0.count) }
        for row in shownRows {
            for index in row.indices {
                widths[index] = max(widths[index], row[index].count)
            }
        }

        func pad(_ value: String, to width: Int) -> String {
            value + String(repeating: " ", count: max(0, width - value.count))
        }
        func border() -> String {
            "+" + widths.map { String(repeating: "-", count: $0 + 2) }
                .joined(separator: "+") + "+\n"
        }
        func rowLine(_ cells: [String]) -> String {
            "|" + cells.enumerated().map { index, value in
                " " + pad(value, to: widths[index]) + " "
            }.joined(separator: "|") + "|\n"
        }

        var lines: [SQLLine] = []
        lines.append(SQLLine(text: border(), kind: .system))
        lines.append(SQLLine(text: rowLine(headers), kind: .compiler))
        lines.append(SQLLine(text: border(), kind: .system))
        for row in shownRows {
            lines.append(SQLLine(text: rowLine(row), kind: .output))
        }
        lines.append(SQLLine(text: border(), kind: .system))
        return lines
    }

    // MARK: - Dot commands

    func tableNames() -> [String] {
        guard let db else { return [] }
        var names: [String] = []
        var statement: OpaquePointer?
        let sql = "SELECT name FROM sqlite_master WHERE type IN ('table','view') AND name NOT LIKE 'sqlite_%' ORDER BY name"
        if sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK {
            while sqlite3_step(statement) == SQLITE_ROW {
                if let text = sqlite3_column_text(statement, 0) { names.append(String(cString: text)) }
            }
        }
        sqlite3_finalize(statement)
        return names
    }

    func schema(for table: String?) -> [SQLLine] {
        guard let db else { return [] }
        var lines: [SQLLine] = []
        var statement: OpaquePointer?
        let sql = "SELECT sql FROM sqlite_master WHERE sql IS NOT NULL AND name NOT LIKE 'sqlite_%'"
            + (table == nil ? "" : " AND tbl_name = ?1") + " ORDER BY type DESC, name"
        if sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK {
            if let table { sqlite3_bind_text(statement, 1, table, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self)) }
            while sqlite3_step(statement) == SQLITE_ROW {
                if let text = sqlite3_column_text(statement, 0) { lines.append(SQLLine(text: String(cString: text) + ";\n", kind: .output)) }
            }
        }
        sqlite3_finalize(statement)
        if lines.isEmpty {
            lines.append(SQLLine(text: table == nil ? "No tables yet. Try CREATE TABLE.\n" : "No table named \(table ?? "").\n", kind: .warning))
        }
        return lines
    }
}

/// The SQL terminal: keeps one database open between commands, accepts statements over several
/// lines (until the closing `;`) and understands a few dot-commands. Everything runs on its own
/// serial queue; output goes to the console from there.
final class SQLShell {
    private let queue = DispatchQueue(label: "kodex.sql", qos: .userInitiated)
    /// Keep one live SQLite connection per database path. Switching files must never
    /// redirect one database's commands into another database's connection.
    private var sessions: [String: SQLSession] = [:]
    private var activeDatabaseKey: String?
    private var session: SQLSession? {
        guard let activeDatabaseKey else { return nil }
        return sessions[activeDatabaseKey]
    }
    private var buffer = ""
    /// Prompt for the next line. Read it on the main thread after `done` was called.
    private(set) var prompt = "sql> "
    /// File name of the database in use. Read it on the main thread after `done` was called.
    private(set) var databaseName = SQLiteService.databaseName

    static let helpText = """
    Type SQL and finish it with ;  — it runs right away and is saved to the database file.
      .tables            list tables and views
      .schema [table]    show CREATE statements
      .open <file>       switch to another database file in this project
      .read <file.sql>   run a SQL script from this project
      .databases         show the database file in use
      .clear             clear the terminal
      .exit              leave SQL mode
    Python:  sqlite3.connect("\(SQLiteService.databaseName)")
    C / C++: #include <sqlite3.h>  then  sqlite3_open("\(SQLiteService.databaseName)", &db)

    """

    /// Feeds one typed line to the shell. `done` runs on the main thread once the output is in the console.
    func submit(_ rawLine: String, projectURL: URL, console: ConsoleModel, onExit: @escaping () -> Void, done: @escaping () -> Void) {
        // The iPad keyboard turns ' and " into curly quotes; SQL needs the straight ones.
        let line = rawLine
            .replacingOccurrences(of: "\u{2018}", with: "'").replacingOccurrences(of: "\u{2019}", with: "'")
            .replacingOccurrences(of: "\u{201C}", with: "\"").replacingOccurrences(of: "\u{201D}", with: "\"")
        queue.async { [self] in
            ensureSession(projectURL)
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            var exitRequested = false
            if buffer.isEmpty && trimmed.hasPrefix(".") {
                console.append("\(prompt)\(line)\n", kind: .input)
                exitRequested = dotCommand(trimmed, projectURL: projectURL, console: console)
            } else if buffer.isEmpty && trimmed.isEmpty {
                // nothing typed
            } else {
                console.append("\(prompt)\(line)\n", kind: .input)
                buffer += (buffer.isEmpty ? "" : "\n") + line
                if let session, session.isComplete(buffer) {
                    let statements = buffer
                    buffer = ""
                    emit(session.run(statements), to: console)
                }
            }
            updatePrompt()
            DispatchQueue.main.async {
                done()
                if exitRequested { onExit() }
            }
        }
    }

    /// Types a script into the shell one line at a time, as if it was entered by hand; the shell stays open after.
    func replay(_ script: String, projectURL: URL, databaseURL: URL? = nil, console: ConsoleModel, done: @escaping () -> Void) {
        activateDatabase(projectURL: projectURL, databaseURL: databaseURL, done: {})
        let lines = script.components(separatedBy: .newlines)
        for line in lines {
            let t = line.trimmingCharacters(in: .whitespaces)
            if t.isEmpty || t.hasPrefix("--") { continue }
            submit(line, projectURL: projectURL, console: console, onExit: {}, done: done)
        }
        queue.async { DispatchQueue.main.async { done() } }
    }

    /// Runs a whole script (the "Run" button on a .sql file), statement by statement.
    func runScript(_ script: String, projectURL: URL, databaseURL: URL? = nil, console: ConsoleModel, done: @escaping () -> Void) {
        queue.async { [self] in
            ensureSession(projectURL, databaseURL: databaseURL)
            if let session {
                let started = Date()
                let lines = session.run(script)
                emit(lines, to: console)
                let code = lines.contains { $0.kind == .error } ? 1 : 0
                console.append("[Process finished with exit code \(code) • \(String(format: "%.2f", Date().timeIntervalSince(started)))s]\n")
            } else {
                console.append("Error: could not open \(SQLiteService.databaseName).\n", kind: .error)
            }
            updatePrompt()
            DispatchQueue.main.async { done() }
        }
    }

    /// Activates a database by its canonical file path, reusing its own connection if
    /// it has already been opened during this SQL-shell lifetime.
    private func activateSession(for url: URL) {
        let canonicalURL = url.standardizedFileURL
        let key = canonicalURL.path
        // A file deleted or renamed since it was opened must not keep receiving commands.
        if sessions[key] != nil && !FileManager.default.fileExists(atPath: key) { sessions[key] = nil }
        if activeDatabaseKey == key, sessions[key] != nil { return }
        if activeDatabaseKey != key { buffer = "" }
        activeDatabaseKey = key
        if sessions[key] == nil {
            sessions[key] = SQLSession(url: canonicalURL)
        }
        updatePrompt()
    }

    /// Switches to `databaseURL` (a database file the user selected). With nil, keeps the current database.
    func activateDatabase(projectURL: URL, databaseURL: URL?, done: @escaping () -> Void) {
        queue.async { [self] in
            ensureSession(projectURL, databaseURL: databaseURL)
            DispatchQueue.main.async { done() }
        }
    }

    private func ensureSession(_ projectURL: URL, databaseURL: URL? = nil) {
        var wanted = databaseURL
        if wanted == nil, let key = activeDatabaseKey, key.hasPrefix(projectURL.standardizedFileURL.path + "/"),
           FileManager.default.fileExists(atPath: key) {
            wanted = URL(fileURLWithPath: key)
        }
        activateSession(for: wanted ?? SQLiteService.databaseURL(in: projectURL))
        updatePrompt()
    }

    private func updatePrompt() {
        databaseName = session?.url.lastPathComponent ?? SQLiteService.databaseName
        if !buffer.isEmpty { prompt = "   ...> " }
        else if session?.inTransaction == true { prompt = "sql*> " }
        else { prompt = "sql> " }
    }

    private func emit(_ lines: [SQLLine], to console: ConsoleModel) {
        for line in lines { console.append(line.text, kind: line.kind) }
    }

    /// Returns true when the user asked to leave SQL mode.
    private func dotCommand(_ command: String, projectURL: URL, console: ConsoleModel) -> Bool {
        let parts = command.split(separator: " ", maxSplits: 1).map(String.init)
        let name = parts.first ?? ""
        let argument = parts.count > 1 ? parts[1].trimmingCharacters(in: .whitespaces) : ""
        switch name {
        case ".help":
            console.append(SQLShell.helpText, kind: .system)
        case ".tables":
            let names = session?.tableNames() ?? []
            console.append(names.isEmpty ? "No tables yet.\n" : names.joined(separator: "   ") + "\n",
                           kind: names.isEmpty ? .warning : .output)
        case ".schema":
            if let session { emit(session.schema(for: argument.isEmpty ? nil : argument), to: console) }
        case ".databases":
            let path = session?.url.lastPathComponent ?? SQLiteService.databaseName
            let size = (try? FileManager.default.attributesOfItem(atPath: session?.url.path ?? ""))?[.size] as? Int ?? 0
            console.append("\(path) • \(size) bytes • in this project folder\n", kind: .output)
        case ".open":
            let safe = argument.filter { $0.isLetter || $0.isNumber || $0 == "." || $0 == "_" || $0 == "-" }
            if safe.isEmpty || safe.hasPrefix(".") || safe != argument {
                console.append("Error: give a plain file name such as notes.db\n", kind: .error)
            } else {
                let targetURL = projectURL.appendingPathComponent(safe).standardizedFileURL
                activateSession(for: targetURL)
                if session != nil {
                    console.append("Using \(safe)\n", kind: .success)
                } else {
                    console.append("Error: could not open \(safe).\n", kind: .error)
                }
            }
        case ".read":
            let file = projectURL.appendingPathComponent(argument)
            if argument.isEmpty || argument.contains("..") {
                console.append("Error: usage .read <file.sql>\n", kind: .error)
            } else if let script = try? String(contentsOf: file, encoding: .utf8), let session {
                emit(session.run(script), to: console)
            } else {
                console.append("Error: could not read \(argument).\n", kind: .error)
            }
        case ".clear":
            DispatchQueue.main.async { console.clear(message: "Brace • SQL terminal cleared\n") }
        case ".exit", ".quit":
            return true
        default:
            console.append("Error: unknown command \(name). Type .help\n", kind: .error)
        }
        return false
    }
}
/// Previously entered SQL lines, for the up and down arrows.
struct InputHistory {
    private var lines: [String] = []
    private var position: Int?          // nil = editing a new line
    private var draft = ""

    var isEmpty: Bool { lines.isEmpty }
    var canGoForward: Bool { position != nil }

    mutating func add(_ line: String) {
        position = nil
        guard !line.trimmingCharacters(in: .whitespaces).isEmpty, lines.last != line else { return }
        lines.append(line)
        if lines.count > 200 { lines.removeFirst() }
    }

    /// The line before the one shown; `current` is remembered so that `forward` can return to it.
    mutating func back(from current: String) -> String {
        guard !lines.isEmpty else { return current }
        if position == nil { draft = current }
        let index = max(0, (position ?? lines.count) - 1)
        position = index
        return lines[index]
    }

    mutating func forward(from current: String) -> String {
        guard let index = position else { return current }
        if index + 1 < lines.count {
            position = index + 1
            return lines[index + 1]
        }
        position = nil
        return draft
    }
}

enum SQLiteService {
    /// Default database every language in a project shares.
    static let databaseName = "ATHARV.sqlite"
    static let shell = SQLShell()

    static func databaseURL(in projectDirectory: URL) -> URL {
        projectDirectory.appendingPathComponent(databaseName)
    }
}
