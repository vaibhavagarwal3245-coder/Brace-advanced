import Foundation
import SwiftUI

@MainActor
final class ProjectStore: ObservableObject {
    @Published var projectURL: URL
    @Published private(set) var currentDirectoryURL: URL
    var isAtProjectRoot: Bool { currentDirectoryURL.standardizedFileURL == projectURL.standardizedFileURL }
    @Published var files: [ProjectFile] = []
    @Published var openFiles: [URL] = []
    @Published var selectedFile: URL?
    @Published var fileContents: [String: String] = [:]
    @Published var status = "Ready"
    /// Language picked by the user; nil shows every file.
    @Published var languageFilter: String?

    var visibleFiles: [ProjectFile] {
        guard let language = languageFilter else { return files }
        let allowed = Self.extensions(for: language)
        return files.filter { $0.isDirectory || allowed.contains($0.fileExtension.lowercased()) }
    }

    /// Every file of one language, including those in subfolders.
    func allFiles(for language: String) -> [URL] {
        let allowed = Self.extensions(for: language)
        let found = FileManager.default.enumerator(at: projectURL, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])
        return (found?.allObjects as? [URL] ?? [])
            .filter { allowed.contains($0.pathExtension.lowercased()) }
            .sorted { $0.lastPathComponent.localizedCaseInsensitiveCompare($1.lastPathComponent) == .orderedAscending }
    }

    static func extensions(for language: String) -> [String] {
        let map = ["python": ["py", "pyw"], "c": ["c", "h"], "c++": ["cpp", "cc", "cxx", "hpp", "h"], "java": ["java"],
                   "sql": ["sql", "db", "sqlite", "sqlite3"], "html": ["html", "htm", "css"], "javascript": ["js", "mjs"],
                   "swift": ["swift"], "lua": ["lua"]]
        return map[language.lowercased()] ?? []
    }

    private let fileManager = FileManager.default
    private var pendingSaves: [String: DispatchWorkItem] = [:]

    init() {
        let documents = fileManager.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let projectsDirectory = documents.appendingPathComponent("ATHARVProjects", isDirectory: true)
        let starterDirectory = projectsDirectory.appendingPathComponent("MyFirstProject", isDirectory: true)
        projectURL = starterDirectory
        currentDirectoryURL = starterDirectory

        do {
            try fileManager.createDirectory(at: starterDirectory, withIntermediateDirectories: true)
            createStarterFilesIfNeeded(in: starterDirectory)
        } catch {
            status = "Workspace setup failed: \(error.localizedDescription)"
        }

        refreshFiles()
        if let firstFile = files.first(where: { !$0.isDirectory }) {
            open(firstFile.url)
        }
    }

    private func createStarterFilesIfNeeded(in folder: URL) {
        let starterFiles: [(String, String)] = [
            ("index.html", """
            <!doctype html>
            <html>
            <head>
              <meta name="viewport" content="width=device-width, initial-scale=1">
              <link rel="stylesheet" href="styles.css">
              <title>My first page</title>
            </head>
            <body>
              <main>
                <h1>Hello, Kodex!</h1>
                <p>Edit index.html and styles.css, then open Preview.</p>
              </main>
            </body>
            </html>
            """),
            ("styles.css", """
            body { font-family: -apple-system, sans-serif; background: #111827; color: white; }
            main { max-width: 680px; margin: 15vh auto; padding: 2rem; }
            h1 { color: #60a5fa; }
            """),
            ("main.py", "# Python source file\nprint(\"Hello from Kodex!\")\n"),
            ("main.c", """
            #include <stdio.h>

            int main(void) {
                printf("Hello from C!\\n");
                return 0;
            }
            """),
            ("main.cpp", """
            #include <iostream>
            #include <string>

            int main() {
                std::string name = "Kodex";
                std::cout << "Hello from " << name << "!\\n";
                return 0;
            }
            """),
            ("Main.java", """
            public class Main {
                public static void main(String[] args) {
                    System.out.println("Hello from Kodex!");
                }
            }
            """),
            (SQLiteService.databaseName, ""),      // an empty file is a valid, empty SQLite database
            ("sample.sql", """
            -- Runs one statement at a time. Everything is saved in ATHARV.sqlite (this project folder),
            -- so the data is still there next time and Python / C++ can open the same file.
            CREATE TABLE IF NOT EXISTS tasks (
                id INTEGER PRIMARY KEY,
                title TEXT NOT NULL UNIQUE,
                completed INTEGER NOT NULL DEFAULT 0
            );

            INSERT OR IGNORE INTO tasks (title, completed)
            VALUES ('Explore Kodex', 1), ('Build my first app', 0);

            SELECT id, title, completed FROM tasks ORDER BY id;
            """),
            ("sql_demo.py", """
            # Python talks to the same database as the SQL terminal: ATHARV.sqlite in this folder.
            import sqlite3

            db = sqlite3.connect("ATHARV.sqlite")
            db.execute("CREATE TABLE IF NOT EXISTS notes (id INTEGER PRIMARY KEY, body TEXT)")
            db.execute("INSERT INTO notes (body) VALUES (?)", ("written from Python",))
            db.commit()

            for row in db.execute("SELECT id, body FROM notes ORDER BY id"):
                print(row)
            db.close()
            """),
            ("sql_demo.cpp", """
            // C and C++ use the normal SQLite API. The database is ATHARV.sqlite in this folder,
            // the same file the SQL terminal and Python use.
            #include <sqlite3.h>
            #include <cstdio>

            int main() {
                sqlite3 *db = nullptr;
                if (sqlite3_open("ATHARV.sqlite", &db) != SQLITE_OK) { std::puts("could not open the database"); return 1; }

                sqlite3_exec(db, "CREATE TABLE IF NOT EXISTS notes (id INTEGER PRIMARY KEY, body TEXT)", nullptr, nullptr, nullptr);

                sqlite3_stmt *insert = nullptr;
                sqlite3_prepare_v2(db, "INSERT INTO notes (body) VALUES (?)", -1, &insert, nullptr);
                sqlite3_bind_text(insert, 1, "written from C++", -1, SQLITE_TRANSIENT);
                sqlite3_step(insert);
                sqlite3_finalize(insert);

                sqlite3_stmt *query = nullptr;
                sqlite3_prepare_v2(db, "SELECT id, body FROM notes ORDER BY id", -1, &query, nullptr);
                while (sqlite3_step(query) == SQLITE_ROW) {
                    std::printf("%d | %s\\n", sqlite3_column_int(query, 0), (const char *)sqlite3_column_text(query, 1));
                }
                sqlite3_finalize(query);
                sqlite3_close(db);
                return 0;
            }
            """),
            ("README.md", "# My First Project\n\nCreated with Kodex.\n\nOpen sample.sql and press Run, or switch the terminal to SQL mode and type statements. Data is saved in ATHARV.sqlite; sql_demo.py and sql_demo.cpp show how Python and C++ use the same database.\n")
        ]

        for (name, contents) in starterFiles {
            let url = folder.appendingPathComponent(name)
            guard !fileManager.fileExists(atPath: url.path) else { continue }
            do {
                try contents.write(to: url, atomically: true, encoding: .utf8)
            } catch {
                status = "Could not create \(name): \(error.localizedDescription)"
            }
        }
    }

    func refreshFiles() {
        let resourceKeys: [URLResourceKey] = [.isDirectoryKey]
        let urls = (try? fileManager.contentsOfDirectory(
            at: currentDirectoryURL,
            includingPropertiesForKeys: resourceKeys,
            options: [.skipsHiddenFiles]
        )) ?? []

        // Show database files so users can open each one directly in the SQL terminal.
        // Hide only SQLite's transient journal/sidecar files.
        let hidden: Set<String> = ["db-wal", "db-shm", "db-journal", "sqlite-wal", "sqlite-shm", "sqlite-journal"]
        let shown = urls.filter { !hidden.contains($0.pathExtension.lowercased()) }
        files = shown.map { ProjectFile(url: $0) }.sorted {
            if $0.isDirectory != $1.isDirectory { return $0.isDirectory }
            return $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
    }

    func navigateIntoFolder(_ url: URL) {
        let candidate = url.standardizedFileURL
        guard ProjectFile(url: candidate).isDirectory,
              candidate.path.hasPrefix(projectURL.standardizedFileURL.path + "/") else {
            status = "That folder is outside this project"
            return
        }
        currentDirectoryURL = candidate
        refreshFiles()
        status = "Opened folder \(candidate.lastPathComponent)"
    }

    func navigateToProjectRoot() {
        currentDirectoryURL = projectURL
        refreshFiles()
    }

    func navigateUp() {
        guard !isAtProjectRoot else { return }
        let parent = currentDirectoryURL.deletingLastPathComponent().standardizedFileURL
        guard parent.path == projectURL.standardizedFileURL.path ||
              parent.path.hasPrefix(projectURL.standardizedFileURL.path + "/") else {
            navigateToProjectRoot()
            return
        }
        currentDirectoryURL = parent
        refreshFiles()
    }

    func open(_ url: URL) {
        guard !ProjectFile(url: url).isDirectory else { return }
        let key = url.path
        let ext = url.pathExtension.lowercased()
        let isDatabase = ["db", "sqlite", "sqlite3"].contains(ext)
        if !isDatabase && fileContents[key] == nil {
            do {
                fileContents[key] = try String(contentsOf: url, encoding: .utf8)
            } catch {
                // Fonts, images and other binary files: never load them as empty text, or saving would erase them.
                status = "\(url.lastPathComponent) is not a text file, so it can't be edited here"
                return
            }
        }
        if !openFiles.contains(url) { openFiles.append(url) }
        selectedFile = url
        status = "Opened \(url.lastPathComponent)"
        rememberRecent(url)
    }

    private static let recentKey = "brace.recentFiles"

    private func rememberRecent(_ url: URL) {
        let root = projectURL.standardizedFileURL.path + "/"
        let path = url.standardizedFileURL.path
        guard path.hasPrefix(root) else { return }
        let relative = String(path.dropFirst(root.count))
        var list = UserDefaults.standard.stringArray(forKey: Self.recentKey) ?? []
        list.removeAll { $0 == relative }
        list.insert(relative, at: 0)
        UserDefaults.standard.set(Array(list.prefix(8)), forKey: Self.recentKey)
    }

    /// Recently opened files that still exist, newest first. Paths are relative to the project.
    var recentFiles: [(name: String, url: URL)] {
        (UserDefaults.standard.stringArray(forKey: Self.recentKey) ?? []).compactMap { relative in
            let url = projectURL.appendingPathComponent(relative)
            return FileManager.default.fileExists(atPath: url.path) ? (relative, url) : nil
        }
    }

    func content(for url: URL) -> String {
        fileContents[url.path] ?? ""
    }

    func update(_ text: String, for url: URL) {
        let key = url.path
        fileContents[key] = text
        pendingSaves[key]?.cancel()

        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.writeFile(at: url, contents: text, updateStatus: false)
            self.pendingSaves[key] = nil
        }
        pendingSaves[key] = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8, execute: work)
    }

    func save(_ url: URL) {
        // SQLite database files are owned by SQLite; never overwrite them with editor text.
        if ["db", "sqlite", "sqlite3"].contains(url.pathExtension.lowercased()) { return }
        pendingSaves[url.path]?.cancel()
        pendingSaves[url.path] = nil
        guard let contents = fileContents[url.path] else { return }     // never loaded: leave the file alone
        writeFile(at: url, contents: contents, updateStatus: true)
    }

    private func writeFile(at url: URL, contents: String, updateStatus: Bool) {
        do {
            try contents.write(to: url, atomically: true, encoding: .utf8)
            if updateStatus { status = "Saved \(url.lastPathComponent)" }
        } catch {
            status = "Save failed: \(error.localizedDescription)"
        }
    }

    func saveAll() {
        for url in openFiles { save(url) }
        status = "All open files saved"
    }

    /// Writes any debounced edits immediately and silently (called when the app leaves the foreground).
    func flushAllPendingSaves() {
        for url in openFiles where pendingSaves[url.path] != nil {
            pendingSaves[url.path]?.cancel()
            pendingSaves[url.path] = nil
            writeFile(at: url, contents: fileContents[url.path] ?? "", updateStatus: false)
        }
    }

    func createFile(named name: String) {
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isSafeSingleComponent(cleanName) else {
            status = "Enter a valid file name"
            return
        }
        let url = currentDirectoryURL.appendingPathComponent(cleanName)
        guard !fileManager.fileExists(atPath: url.path) else {
            status = "That file already exists"
            return
        }

        let starter = cleanName.lowercased().hasSuffix(".html")
            ? "<!doctype html>\n<html>\n<body>\n</body>\n</html>\n"
            : ""
        do {
            try starter.write(to: url, atomically: true, encoding: .utf8)
            refreshFiles()
            open(url)
        } catch {
            status = "Could not create file: \(error.localizedDescription)"
        }
    }

    func openOrCreateLanguageFile(_ language: String) {
        let fileName: String
        let starter: String
        switch language.lowercased() {
        case "python":
            fileName = "main.py"
            starter = "# Python source file\nprint(\"Hello from Kodex!\")\n"
        case "c":
            fileName = "main.c"
            starter = "#include <stdio.h>\n\nint main(void) {\n    printf(\"Hello from C!\\n\");\n    return 0;\n}\n"
        case "c++":
            fileName = "main.cpp"
            starter = "#include <iostream>\n#include <string>\n\nint main() {\n    std::string name = \"Kodex\";\n    std::cout << \"Hello from \" << name << \"!\\n\";\n    return 0;\n}\n"
        case "java":
            fileName = "Main.java"
            starter = "public class Main {\n    public static void main(String[] args) {\n        System.out.println(\"Hello from Kodex!\");\n    }\n}\n"
        case "sql":
            fileName = "query.sql"
            starter = "-- SQL notes. Type statements into the terminal below.\n"
        case "html":
            fileName = "index.html"
            starter = "<!doctype html>\n<meta name=\"viewport\" content=\"width=device-width\">\n<h1>Hello from Brace</h1>\n"
        case "javascript":
            fileName = "main.js"
            starter = "// Runs in Preview when index.html includes <script src=\"main.js\"></script>\nconsole.log(\"Hello from Brace\");\n"
        case "swift":
            fileName = "main.swift"
            starter = "// Editing only: Brace has no Swift compiler.\nprint(\"Hello from Swift\")\n"
        case "lua":
            fileName = "main.lua"
            starter = "-- Editing only: Brace has no Lua interpreter.\nprint(\"Hello from Lua\")\n"
        default:
            status = "Unknown language"
            return
        }

        languageFilter = language
        let url = currentDirectoryURL.appendingPathComponent(fileName)
        if fileManager.fileExists(atPath: url.path) {
            open(url)
            status = "Opened \(fileName)"
            return
        }
        do {
            try starter.write(to: url, atomically: true, encoding: .utf8)
            refreshFiles()
            open(url)
            status = "Created \(fileName) — press Run to execute it"
        } catch {
            status = "Could not create \(fileName): \(error.localizedDescription)"
        }
    }

    func createFolder(named name: String) {
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isSafeSingleComponent(cleanName) else {
            status = "Enter a valid folder name"
            return
        }
        do {
            try fileManager.createDirectory(
                at: currentDirectoryURL.appendingPathComponent(cleanName, isDirectory: true),
                withIntermediateDirectories: false
            )
            refreshFiles()
            status = "Created folder \(cleanName)"
        } catch {
            status = "Could not create folder: \(error.localizedDescription)"
        }
    }

    func rename(_ url: URL, to newName: String) {
        pendingSaves[url.path]?.cancel()
        pendingSaves[url.path] = nil
        let cleanName = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isSafeSingleComponent(cleanName) else {
            status = "Enter a valid name"
            return
        }
        let destination = url.deletingLastPathComponent().appendingPathComponent(cleanName)
        guard !fileManager.fileExists(atPath: destination.path) else {
            status = "An item with that name already exists"
            return
        }

        do {
            try fileManager.moveItem(at: url, to: destination)
            if let index = openFiles.firstIndex(of: url) { openFiles[index] = destination }
            if let contents = fileContents.removeValue(forKey: url.path) {
                fileContents[destination.path] = contents
            }
            if selectedFile == url { selectedFile = destination }
            refreshFiles()
            status = "Renamed to \(cleanName)"
        } catch {
            status = "Rename failed: \(error.localizedDescription)"
        }
    }

    func delete(_ url: URL) {
        pendingSaves[url.path]?.cancel()
        pendingSaves[url.path] = nil
        do {
            try fileManager.removeItem(at: url)
            openFiles.removeAll { $0 == url || $0.path.hasPrefix(url.path + "/") }
            fileContents = fileContents.filter { !$0.key.hasPrefix(url.path) }
            if selectedFile == url || selectedFile?.path.hasPrefix(url.path + "/") == true {
                selectedFile = openFiles.last
            }
            refreshFiles()
            status = "Deleted \(url.lastPathComponent)"
        } catch {
            status = "Delete failed: \(error.localizedDescription)"
        }
    }

    func closeTab(_ url: URL) {
        save(url)
        openFiles.removeAll { $0 == url }
        if selectedFile == url { selectedFile = openFiles.last }
    }

    func projectHTML() -> String {
        let htmlURL = projectURL.appendingPathComponent("index.html")
        return (try? String(contentsOf: htmlURL, encoding: .utf8))
            ?? "<html><body><h2>No index.html found</h2></body></html>"
    }

    private func isSafeSingleComponent(_ name: String) -> Bool {
        !name.isEmpty && name != "." && name != ".." &&
        !name.contains("/") && !name.contains("\\")
    }
}
