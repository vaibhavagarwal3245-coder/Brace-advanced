import Foundation
import SwiftUI

/// Dispatches "Run" to the real engines: CPython (embedded) for .py and Clang→WebAssembly→WAMR for C/C++.
/// SQL and HTML keep their existing handlers in ContentView.
@MainActor
final class ExecutionService: ObservableObject {
    enum Kind {
        case python
        case native(NativeLanguage)
    }

    @Published private(set) var isRunning = false

    private var input: InputPipe?
    private var activeConsole: ConsoleModel?
    private var activeKind: Kind?
    /// Fresh for every `execute`. Stop and delayed messages only affect the matching run.
    private var runID = UUID()
    private var stopRequested = false
    private var stopMessageTask: Task<Void, Never>?
    private var wasmRunner: WasmProgramRunner?

    // MARK: - Classification

    static func kind(for url: URL) -> Kind? {
        switch url.pathExtension.lowercased() {
        case "py": return .python
        case "c": return .native(.c)
        case "cc", "cpp", "cxx": return .native(.cpp)
        default: return nil
        }
    }

    static func isHeader(_ url: URL) -> Bool {
        ["h", "hh", "hpp", "hxx"].contains(url.pathExtension.lowercased())
    }

    // MARK: - Interaction

    /// Fire-and-forget entry point used by the Run button.
    func run(file: URL, projectURL: URL, console: ConsoleModel) {
        Task { _ = await execute(file: file, projectURL: projectURL, console: console) }
    }

    func sendInput(_ line: String) {
        guard isRunning, let input = input else { return }
        activeConsole?.append(line + "\n", kind: .input)      // echo, like a terminal
        input.send(line + "\n")
    }

    func sendEOF() {
        guard isRunning else { return }
        activeConsole?.append("^D\n", kind: .input)
        input?.closeInput()
    }

    func stop() {
        guard isRunning else { return }
        stopRequested = true
        switch activeKind {
        case .some(.python):
            PythonRuntime.shared.interrupt()
            input?.closeInput()
        case .some(.native):
            wasmRunner?.stop(input: input)
            input?.closeInput()
        case .none:
            break
        }
        // Delayed message is scoped to this run only; a later execute invalidates it.
        let console = activeConsole
        let expectedID = runID
        stopMessageTask?.cancel()
        stopMessageTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 6_000_000_000)
            guard let self = self else { return }
            // Only the still-active run that was stopped may emit the message.
            guard self.isRunning, self.stopRequested, self.runID == expectedID else { return }
            console?.append("\n[Still stopping… the program is not responding to Stop. A tight loop inside a native library cannot be interrupted; restart the app if it never finishes.]\n")
        }
    }

    // MARK: - Execution

    /// Runs `file` and returns its exit code (-1 when it could not be started).
    /// `inputLines` are pre-loaded into stdin and followed by EOF (used by the self-test).
    func execute(file: URL, projectURL: URL, console: ConsoleModel, inputLines: [String]? = nil) async -> Int32 {
        guard !isRunning else {
            console.append("A program is already running. Press Stop first.\n")
            return -1
        }
        if ExecutionService.isHeader(file) {
            console.append("$ \(file.lastPathComponent)\nHeader files cannot be run. Select a .c, .cpp or .py file.\n")
            return -1
        }
        guard let kind = ExecutionService.kind(for: file) else {
            console.append("RUN FAILED: no execution engine for .\(file.pathExtension) files.\n")
            return -1
        }
        guard let pipe = InputPipe() else {
            console.append("RUN FAILED: could not create the input pipe.\n")
            return -1
        }

        // Fresh lifecycle for this run: new ID, clear any prior stop state / delayed message.
        let thisRun = UUID()
        runID = thisRun
        stopRequested = false
        stopMessageTask?.cancel()
        stopMessageTask = nil
        isRunning = true
        input = pipe
        activeConsole = console
        activeKind = kind
        let started = Date()
        console.append("$ Run \(file.lastPathComponent)\n")

        if let lines = inputLines {
            for line in lines { pipe.send(line + "\n") }
            pipe.closeInput()
        }

        var code: Int32 = -1
        switch kind {
        case .python:
            brace_host_reset_events()
            BraceDisplayModel.shared.begin(input: nil, console: console) { [weak self] in self?.stop() }
            defer { BraceDisplayModel.shared.end() }
            code = await PythonRuntime.shared.run(script: file, workingDirectory: projectURL,
                                                  console: console, input: pipe)
        case .native(let language):
            code = await runNative(language: language, file: file, projectURL: projectURL,
                                   console: console, pipe: pipe, runID: thisRun)
        }

        // Only clear state if we are still the active run (a concurrent stop/teardown is fine).
        if runID == thisRun {
            pipe.closeAll()
            input = nil
            wasmRunner = nil
            activeKind = nil
            activeConsole = nil
            stopMessageTask?.cancel()
            stopMessageTask = nil
            isRunning = false
            stopRequested = false
        }
        let elapsed = String(format: "%.2f", Date().timeIntervalSince(started))
        console.append("\n[Process finished with exit code \(code) • \(elapsed)s]\n")
        return code
    }

    private func runNative(language: NativeLanguage, file: URL, projectURL: URL,
                           console: ConsoleModel, pipe: InputPipe, runID expectedID: UUID) async -> Int32 {
        guard ClangToolchain.isBundled else {
            console.append("RUN FAILED: the C/C++ compiler toolchain is not bundled in this build.\n")
            return 127
        }
        let gathered = ExecutionService.gatherSources(projectURL: projectURL, selected: file)
        if let problem = gathered.problem {
            console.append("RUN FAILED: \(problem)\n")
            return -1
        }
        let optimization = UserDefaults.standard.string(forKey: "atharv.optimization") ?? "-O1"
        var request = CompileRequest(language: language, files: gathered.files, entry: gathered.entry,
                                     optimization: optimization, skipped: gathered.skipped)
        // A C program that also has C++ sources builds as C++, which needs the C++ package plan.
        let mayNeedCpp = language == .cpp || gathered.files.keys.contains {
            NativeLanguage.cpp.sourceExtensions.contains(($0 as NSString).pathExtension.lowercased())
        }
        do {
            if language == .c { request.cPackages = try PackageStore.plan(projectURL: projectURL, language: .c) }
            if language == .cpp { request.cppPackages = try PackageStore.plan(projectURL: projectURL, language: .cpp) }
        } catch {
            console.append("RUN FAILED: \(error.localizedDescription)\n")
            return -1
        }
        if language == .c && mayNeedCpp {
            // Only an error if the build really turns out to be C++.
            do { request.cppPackages = try PackageStore.plan(projectURL: projectURL, language: .cpp) }
            catch { request.packageError = error.localizedDescription }
        }
        console.append("Compiling \(gathered.entry) and its project (offline Clang)…\n")

        let result = await ClangToolchain.shared.compile(request)
        // Cancellation must only apply to this run. A prior Stop must not cancel a later compile.
        if stopRequested && runID == expectedID {
            console.append("[Cancelled]\n")
            return 130
        }
        for note in result.notes { console.append(note + "\n") }
        if let profile = result.profile {
            let name = profile == "exceptions" ? "Exception-enabled C++ profile" : "Standard C++ profile"
            console.append(name + (result.profileReason.map { " (\($0))" } ?? "") + "\n")
        }
        if result.compiled.count > 1 {
            let cached = result.reused > 0 ? " (\(result.reused) unchanged object(s) reused)" : ""
            console.append("Sources: \(result.compiled.joined(separator: ", "))\(cached)\n")
        }
        let cleaned = result.diagnostics.replacingOccurrences(of: "work/", with: "")
        guard result.ok, let wasm = result.wasm else {
            console.append(cleaned.isEmpty ? "" : cleaned + (cleaned.hasSuffix("\n") ? "" : "\n"))
            if !["project", "compile", "link"].contains(result.stage) {
                console.append("TOOLCHAIN FAILURE at stage: \(result.stage). The compiler did not finish.\n")
            }
            console.append("Compilation failed.\n")
            return 1
        }
        if !cleaned.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            console.append(cleaned + (cleaned.hasSuffix("\n") ? "" : "\n"))
        }
        // If Stop arrived during compile for this run, do not start WAMR.
        if stopRequested && runID == expectedID {
            console.append("[Cancelled]\n")
            return 130
        }
        console.append("Running…\n")
        BraceDisplayModel.shared.begin(input: pipe, console: console) { [weak self] in self?.stop() }
        defer { BraceDisplayModel.shared.end() }
        let runner = WasmProgramRunner()
        wasmRunner = runner
        return await runner.run(wasm: wasm, projectDirectory: projectURL, console: console, input: pipe)
    }

    // MARK: - Project source collection

    private static let textExtensions: Set<String> = ["c", "cc", "cpp", "cxx", "h", "hh", "hpp", "hxx", "inc", "inl", "tpp", "ipp"]

    /// Every C/C++ source and header inside the project folder, keyed by relative path.
    /// Which of them are compiled is decided by Toolchain/project.js.
    static func gatherSources(projectURL: URL, selected: URL)
        -> (files: [String: String], entry: String, skipped: [String: String], problem: String?) {
        let fm = FileManager.default
        let rootPath = projectURL.standardizedFileURL.path
        var files: [String: String] = [:]
        var skipped: [String: String] = [:]
        var total = 0

        let selectedPath = selected.standardizedFileURL.path
        guard selectedPath.hasPrefix(rootPath + "/") else {
            return ([:], "", [:], "the file is outside the project folder.")
        }
        let entry = String(selectedPath.dropFirst(rootPath.count + 1))
        // The selected file is loaded first, so the size limits can never drop it.
        guard let entryText = try? String(contentsOf: selected, encoding: .utf8) else {
            return ([:], "", [:], "could not read \(selected.lastPathComponent) as UTF-8 text.")
        }
        files[entry] = entryText
        total = entryText.utf8.count

        if let enumerator = fm.enumerator(at: projectURL,
                                          includingPropertiesForKeys: [.isRegularFileKey, .isDirectoryKey, .fileSizeKey],
                                          options: [.skipsHiddenFiles]) {
            for case let url as URL in enumerator {
                let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .isDirectoryKey, .fileSizeKey])
                if values?.isDirectory == true && url.lastPathComponent == "node_modules" {
                    enumerator.skipDescendants()
                    continue
                }
                guard values?.isRegularFile == true, textExtensions.contains(url.pathExtension.lowercased()) else { continue }
                let path = url.standardizedFileURL.path
                guard path.hasPrefix(rootPath + "/") else { continue }
                let relative = String(path.dropFirst(rootPath.count + 1))
                if relative == entry { continue }
                let size = values?.fileSize ?? 0
                guard size <= 2_000_000 else { skipped[relative] = "larger than 2 MB"; continue }
                guard total + size <= 16_000_000 else { skipped[relative] = "the project is over 16 MB of source"; continue }
                guard let text = try? String(contentsOf: url, encoding: .utf8) else { skipped[relative] = "not UTF-8 text"; continue }
                files[relative] = text
                total += size
            }
        }
        return (files, entry, skipped, nil)
    }
}
