import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @EnvironmentObject private var store: ProjectStore
    @EnvironmentObject private var console: ConsoleModel
    @EnvironmentObject private var execution: ExecutionService
    @AppStorage("atharv.optimization") private var optimization = "-O1"
    @State private var showNewFile = false
    @State private var showNewFolder = false
    @State private var showRename = false
    @State private var renameTarget: URL?
    @State private var nameInput = ""
    @State private var showPreview = false
    @State private var showAbout = false
    @State private var showSettings = false
    @ObservedObject private var display = BraceDisplayModel.shared
    @StateObject private var editor = EditorController()
    @EnvironmentObject private var router: AppRouter
    @State private var showSearch = false
    @State private var terminalVisible = true
    @State private var inputLine = ""
    @State private var sqlMode = false
    @State private var sqlPrompt = "sql> "
    @State private var sqlDatabase = SQLiteService.databaseName
    @State private var sqlHistory = InputHistory()
    @FocusState private var inputFocused: Bool
    @State private var showWheelImporter = false
    @State private var packages: [PythonPackage] = []
    @State private var packageMessage = ""
    /// Controls the left file explorer. When detail-only, editor+terminal use a side-by-side layout.
    @State private var columnVisibility: NavigationSplitViewVisibility = .all

    // Palette: ink-violet surfaces with an electric violet / hot pink / mint accent set.
    private static let accent = Color(red: 0.420, green: 0.807, blue: 0.880)
    private static let pink = Color(red: 1.000, green: 0.600, blue: 0.270)
    private static let mint = Color(red: 0.360, green: 1.000, blue: 0.750)
    private static let bgMain = Color(red: 0.047, green: 0.081, blue: 0.086)
    private static let bgPanel = Color(red: 0.068, green: 0.116, blue: 0.123)
    private static let bgBar = Color(red: 0.083, green: 0.141, blue: 0.150)
    private static let glow = LinearGradient(colors: [accent, pink], startPoint: .leading, endPoint: .trailing)

    private var selectedName: String { store.selectedFile?.lastPathComponent ?? "No file open" }
    private var sidebarHidden: Bool { columnVisibility == .detailOnly }

    /// .sql / database files open as a pure SQL terminal: no editor, just the prompt.
    private var isSQLFile: Bool {
        guard let ext = store.selectedFile?.pathExtension.lowercased() else { return false }
        return ["sql", "db", "sqlite", "sqlite3"].contains(ext)
    }

    private var selectedSQLDatabaseURL: URL? {
        guard let url = store.selectedFile else { return nil }
        return ["db", "sqlite", "sqlite3"].contains(url.pathExtension.lowercased()) ? url : nil
    }

    /// Opens the SQL terminal on a database (nil keeps the current one) and shows the file in the explorer.
    private func activateSQL(_ databaseURL: URL?) {
        SQLiteService.shell.activateDatabase(projectURL: store.projectURL, databaseURL: databaseURL) {
            sqlPrompt = SQLiteService.shell.prompt
            sqlDatabase = SQLiteService.shell.databaseName
            console.append("SQL terminal • \(sqlDatabase) • type .help for commands\n", kind: .system)
            store.refreshFiles()
        }
    }

    private func enterSQLScreenIfNeeded() {
        if isSQLFile {
            terminalVisible = true
            sqlMode = true
            activateSQL(selectedSQLDatabaseURL)
            focusInput()
        } else if sqlMode && !execution.isRunning {
            sqlMode = false
        }
    }

    var body: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            sidebar
                .navigationSplitViewColumnWidth(min: 220, ideal: 260, max: 330)
        } detail: {
            VStack(spacing: 0) {
                topBar
                if showPreview {
                    HTMLPreview(projectURL: store.projectURL)
                        .overlay(alignment: .topLeading) {
                            Text("LIVE HTML PREVIEW").font(.caption2.bold()).padding(8)
                                .background(.black.opacity(0.65)).clipShape(RoundedRectangle(cornerRadius: 6)).padding(12)
                        }
                } else if isSQLFile {
                    terminalBody(fillHeight: true)
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Self.accent.opacity(0.25), lineWidth: 1))
                        .padding(12)
                } else if sidebarHidden && terminalVisible {
                    // Expanded writing area: editor 60% | terminal 40% on the right
                    GeometryReader { geo in
                        HStack(spacing: 0) {
                            editorArea
                                .frame(width: geo.size.width * 0.60)
                            Rectangle()
                                .fill(Self.accent.opacity(0.45))
                                .frame(width: 1)
                            sideTerminalPanel
                                .frame(width: geo.size.width * 0.40)
                        }
                    }
                } else {
                    editorArea
                    if terminalVisible { terminalPanel }
                }
                statusBar
            }
            .background(LinearGradient(colors: [Self.bgMain, Color(red: 0.055, green: 0.125, blue: 0.141)],
                                       startPoint: .top, endPoint: .bottom))
            .onAppear { enterSQLScreenIfNeeded() }
            .onChange(of: store.selectedFile) { _ in enterSQLScreenIfNeeded() }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { showAbout = true } label: { Image(systemName: "info.circle") }
                }
            }
        }
        .tint(Self.accent)
        .preferredColorScheme(.dark)
        .alert("New file", isPresented: $showNewFile) {
            TextField("example.swift", text: $nameInput)
            Button("Create") { store.createFile(named: nameInput); nameInput = "" }
            Button("Cancel", role: .cancel) { nameInput = "" }
        } message: { Text("Create a file in the current project root.") }
        .alert("New folder", isPresented: $showNewFolder) {
            TextField("Folder name", text: $nameInput)
            Button("Create") { store.createFolder(named: nameInput); nameInput = "" }
            Button("Cancel", role: .cancel) { nameInput = "" }
        }
        .alert("Rename", isPresented: $showRename) {
            TextField("New name", text: $nameInput)
            Button("Rename") {
                if let target = renameTarget { store.rename(target, to: nameInput) }
                nameInput = ""; renameTarget = nil
            }
            Button("Cancel", role: .cancel) { nameInput = ""; renameTarget = nil }
        }
        .sheet(isPresented: $showAbout) { aboutSheet }
        .sheet(isPresented: $showSettings) { settingsSheet }
        .sheet(isPresented: $display.isPresented) { BraceDisplayView() }
        .onChange(of: router.request) { request in handle(request) }
        .overlay { LiveBackdrop(active: router.stage == .workspace) }
    }

    private func handle(_ request: AppRouter.Request?) {
        guard let request else { return }
        router.request = nil
        switch request {
        case .files:
            showPreview = false
            columnVisibility = .all
            store.languageFilter = nil
            store.navigateToProjectRoot()
        case .settings:
            showSettings = true
        }
    }

    private var sidebar: some View {
        VStack(spacing: 0) {
            HStack {
                Image("KodexMark").resizable().scaledToFit().frame(width: 30, height: 30)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                Text("brace").font(.system(size: 22, weight: .black, design: .rounded))
                    .foregroundStyle(Self.glow)
            }.padding(.vertical, 18)
            HStack(spacing: 8) {
                if !store.isAtProjectRoot {
                    Button { store.navigateUp() } label: { Image(systemName: "arrow.up") }
                        .help("Go to parent folder")
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.currentDirectoryURL.lastPathComponent).font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    if !store.isAtProjectRoot {
                        Text(store.currentDirectoryURL.path.replacingOccurrences(of: store.projectURL.path, with: ""))
                            .font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                Spacer(minLength: 4)
                Button { showNewFile = true } label: { Image(systemName: "doc.badge.plus") }.help("New file in this folder")
                Button { showNewFolder = true } label: { Image(systemName: "folder.badge.plus") }.help("New folder here")
                Button { store.refreshFiles() } label: { Image(systemName: "arrow.clockwise") }
            }.padding(.horizontal, 12).padding(.bottom, 10)
            Divider()
            if let language = store.languageFilter {
                HStack {
                    Text("\(language) files only").font(.caption.bold())
                    Spacer()
                    Button("All files") { store.languageFilter = nil }.font(.caption)
                }.padding(.horizontal, 12).padding(.vertical, 8)
            }
            List {
                ForEach(store.visibleFiles) { file in
                    fileRow(file)
                }
            }
            .listStyle(.sidebar)
            Spacer(minLength: 0)
            VStack(alignment: .leading, spacing: 8) {
                Button { showSettings = true } label: { Label("Settings", systemImage: "gearshape") }
                Button { showAbout = true } label: { Label("About Brace", systemImage: "info.circle") }
                Text("made by atharv").font(.system(size: 11, weight: .semibold, design: .rounded)).foregroundStyle(Self.glow)
            }.frame(maxWidth: .infinity, alignment: .leading).padding(14)
        }
        .background(Self.bgPanel)
    }

    @ViewBuilder private func fileRow(_ file: ProjectFile) -> some View {
        HStack(spacing: 9) {
            Image(systemName: file.isDirectory ? "folder.fill" : icon(for: file.fileExtension))
                .foregroundStyle(file.isDirectory ? .yellow : Self.accent)
            Text(file.name).lineLimit(1)
            Spacer(minLength: 0)
            if store.selectedFile == file.url { Circle().fill(Self.accent).frame(width: 6, height: 6) }
        }
        .contentShape(Rectangle())
        .onTapGesture { file.isDirectory ? store.navigateIntoFolder(file.url) : store.open(file.url) }
        .contextMenu {
            Button("Rename", systemImage: "pencil") {
                renameTarget = file.url; nameInput = file.name; showRename = true
            }
            Button("Delete", systemImage: "trash", role: .destructive) { store.delete(file.url) }
        }
    }

    private func icon(for ext: String) -> String {
        switch ext {
        case "swift": return "swift"
        case "html", "htm": return "globe"
        case "css": return "paintbrush"
        case "py": return "chevron.left.forwardslash.chevron.right"
        case "c", "h", "cpp", "cc", "hpp", "java": return "curlybraces"
        case "sql", "db": return "cylinder"
        case "md": return "text.alignleft"
        default: return "doc.text"
        }
    }

    private var topBar: some View {
        HStack(spacing: 12) {
            Button { router.go(.launcher) } label: { Image(systemName: "square.grid.2x2.fill") }
                .accessibilityLabel("Open launcher")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 5) {
                    ForEach(store.openFiles, id: \.path) { url in
                        HStack(spacing: 7) {
                            Button { showPreview = false; store.selectedFile = url } label: {
                                Text(url.lastPathComponent)
                                    .font(.system(.caption, design: .rounded).weight(store.selectedFile == url ? .bold : .regular))
                                    .foregroundStyle(store.selectedFile == url ? .white : .secondary)
                            }
                            Button { store.closeTab(url) } label: { Image(systemName: "xmark").font(.system(size: 9, weight: .bold)) }
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 10).padding(.vertical, 8)
                        .background(store.selectedFile == url ? Self.accent.opacity(0.22) : Color.white.opacity(0.05))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(store.selectedFile == url ? Self.accent.opacity(0.75) : Color.clear, lineWidth: 1))
                    }
                }
            }
            Menu {
                Section("Create or open a language file") {
                    Button { store.openOrCreateLanguageFile("Python") } label: { Label("Python · .py", systemImage: "chevron.left.forwardslash.chevron.right") }
                    Button { store.openOrCreateLanguageFile("C") } label: { Label("C · .c", systemImage: "curlybraces") }
                    Button { store.openOrCreateLanguageFile("C++") } label: { Label("C++ · .cpp", systemImage: "curlybraces") }
                    Button { store.openOrCreateLanguageFile("Java") } label: { Label("Java · .java", systemImage: "cup.and.saucer") }
                }
            } label: {
                Label("Languages", systemImage: "chevron.left.forwardslash.chevron.right").labelStyle(.iconOnly)
            }.help("Create or open Python, C, C++ and Java source files")
            Button { showSearch.toggle() } label: { Image(systemName: "magnifyingglass") }.help("Find and replace").keyboardShortcut("f", modifiers: .command)
                .accessibilityLabel("Find and replace")
            Button { store.saveAll() } label: { Image(systemName: "square.and.arrow.down") }.help("Save all")
            if execution.isRunning {
                Button { execution.stop() } label: {
                    Label("Stop", systemImage: "stop.fill")
                        .font(.system(.subheadline, design: .rounded).weight(.bold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(Self.pink.opacity(0.22), in: Capsule())
                        .overlay(Capsule().stroke(Self.pink.opacity(0.6), lineWidth: 1))
                        .foregroundStyle(Self.pink)
                }
                .help("Stop the running program")
            } else {
                Button { runSelectedFile() } label: {
                    Label("Run", systemImage: "play.fill")
                        .font(.system(.subheadline, design: .rounded).weight(.bold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(Self.mint.opacity(0.20), in: Capsule())
                        .overlay(Capsule().stroke(Self.mint.opacity(0.55), lineWidth: 1))
                        .foregroundStyle(Self.mint)
                }
                .disabled(store.selectedFile == nil)
                .help("Run the selected file; results appear in the terminal")
            }
            Button { showPreview = true } label: { Label("Preview", systemImage: "globe") }.labelStyle(.iconOnly).help("Preview local HTML project")
            Button { showPreview = false; terminalVisible.toggle() } label: { Image(systemName: "terminal") }.help("Toggle output")
            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    columnVisibility = sidebarHidden ? .all : .detailOnly
                }
            } label: {
                Image(systemName: sidebarHidden ? "sidebar.left" : "sidebar.leading")
            }
            .help(sidebarHidden ? "Show file explorer" : "Hide file explorer and expand editor")
        }
        .padding(10)
        .background(Self.bgBar)
        .overlay(alignment: .bottom) { Divider() }
    }

    /// Extensions with bundled Tree-sitter grammars and Runestone highlight queries.
    private static let treeSitterExtensions: Set<String> = [
        "c", "h", "cc", "cpp", "cxx", "hpp", "hh", "hxx",
        "py", "pyw", "java", "swift", "lua", "sql",
        "js", "mjs", "cjs", "jsx", "ts", "mts", "cts", "tsx",
        "html", "htm", "css", "json", "ipynb"
    ]

    private var editorArea: some View {
        VStack(spacing: 0) {
            if showSearch, let url = store.selectedFile {
                FindReplaceView(editor: editor, text: store.content(for: url)) { showSearch = false }
                    .id(url)
            }
            if let url = store.selectedFile {
                HStack {
                    Text(url.path.replacingOccurrences(of: store.projectURL.path + "/", with: ""))
                        .font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button { showSearch.toggle() } label: { Label("Find & Replace", systemImage: "magnifyingglass") }.font(.caption)
                    Text(url.pathExtension.uppercased()).font(.caption2.bold()).foregroundStyle(Self.accent)
                }.padding(.horizontal, 14).padding(.vertical, 7)
                if let issue = CodeCheck.first(in: store.content(for: url), ext: url.pathExtension.lowercased()) {
                    Button { editor.show(issue.range) } label: {
                        Label("Line \(issue.line): \(issue.message)", systemImage: "exclamationmark.triangle.fill")
                            .font(.caption).frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .foregroundStyle(.red).padding(.horizontal, 14).padding(.bottom, 6)
                }
                if Self.treeSitterExtensions.contains(url.pathExtension.lowercased()) {
                    TreeSitterCodeEditorView(text: Binding(
                        get: { store.content(for: url) },
                        set: { store.update($0, for: url) }
                    ), fileExtension: url.pathExtension, controller: editor)
                } else {
                    CodeEditorView(text: Binding(
                        get: { store.content(for: url) },
                        set: { store.update($0, for: url) }
                    ), fileExtension: url.pathExtension, controller: editor)
                }
            } else {
                VStack(spacing: 10) {
                    Image(systemName: "sparkles").font(.system(size: 34)).foregroundStyle(Self.glow)
                    Text("nothing open yet").font(.system(.headline, design: .rounded))
                    Text("pick a file from the explorer or start a new one.")
                        .font(.system(.caption, design: .rounded)).foregroundStyle(.secondary)
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private func runSelectedFile() {
        guard let url = store.selectedFile else { return }
        store.saveAll()
        showPreview = false
        terminalVisible = true
        let ext = url.pathExtension.lowercased()
        if !["sql", "db", "sqlite", "sqlite3"].contains(ext) { sqlMode = false }
        switch ext {
        case "sql", "db", "sqlite", "sqlite3":
            // SQL files and database files open the persistent interactive shell; Run does not replay a script.
            sqlMode = true
            activateSQL(selectedSQLDatabaseURL)
            focusInput()
        case "html", "htm":
            showPreview = true
            console.append("Opened local HTML preview for \(url.lastPathComponent).\n")
        case "java":
            console.append("RUN FAILED: Java compiler and JVM are not bundled in this build.\nYour source file is saved; no code was executed.\n")
        default:
            // Python, C and C++ run on the real embedded engines; anything else reports clearly.
            execution.run(file: url, projectURL: store.projectURL, console: console)
        }
    }

    /// Terminal below the editor (fixed height range).
    private var terminalPanel: some View { terminalBody(fillHeight: false) }

    /// Terminal beside the editor when the file explorer is hidden (fills the available height).
    private var sideTerminalPanel: some View { terminalBody(fillHeight: true) }

    private func terminalBody(fillHeight: Bool) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Label("terminal", systemImage: "terminal")
                    .font(.system(.subheadline, design: .rounded).weight(.bold)).foregroundStyle(.secondary)
                modeSwitch
                if sqlMode {
                    Label(sqlDatabase, systemImage: "cylinder").font(.caption.monospaced()).foregroundStyle(Self.mint)
                        .lineLimit(1)
                }
                if execution.isRunning {
                    Text("running").font(.system(.caption2, design: .rounded).weight(.bold)).foregroundStyle(Self.mint)
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Self.mint.opacity(0.16), in: Capsule())
                }
                Spacer()
                Button { UIPasteboard.general.string = console.text } label: { Image(systemName: "doc.on.doc") }
                Button { console.clear(message: "Brace • Terminal cleared\n") } label: { Image(systemName: "trash") }
            }.padding(.horizontal, 12).padding(.vertical, 7)
            Divider()
            ConsoleTextView(console: console)
            .frame(minHeight: 220, maxHeight: fillHeight ? .infinity : 280)
            if execution.isRunning || sqlMode { inputBar }
        }
        .background(Color.black.opacity(0.42))
        .overlay(alignment: .top) { Rectangle().fill(Self.glow).frame(height: 1.5) }
        .onChange(of: execution.isRunning) { running in
            // The program is waiting for input as soon as it starts: put the cursor in the input
            // field so you can type straight away.
            if running { focusInput() }
        }
    }

    /// Output ⇄ SQL switch.
    private var modeSwitch: some View {
        HStack(spacing: 4) {
            modeButton("output", active: !sqlMode) { sqlMode = false }
            modeButton("sql", active: sqlMode) {
                guard !execution.isRunning else { return }
                if !sqlMode {
                    sqlMode = true
                    activateSQL(selectedSQLDatabaseURL)
                    focusInput()
                }
            }
        }
        .padding(3).background(Color.white.opacity(0.06), in: Capsule())
    }

    private func modeButton(_ title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.system(.caption, design: .rounded).weight(.bold))
                .padding(.horizontal, 10).padding(.vertical, 3)
                .foregroundStyle(active ? Color.black : Color.secondary)
                .background(active ? AnyShapeStyle(Self.glow) : AnyShapeStyle(Color.clear), in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private var inputBar: some View {
        HStack(spacing: 8) {
            Text(sqlMode ? sqlPrompt : ">").font(.system(.callout, design: .monospaced))
                .foregroundStyle(sqlMode ? Self.mint : Self.pink)
            TextField(sqlMode ? "SQL — end with ; and press Return" : "type here and press Return", text: $inputLine)
                .font(.system(.callout, design: .monospaced))
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled(true)
                .submitLabel(.send)
                .focused($inputFocused)
                .onSubmit { submitInput() }
            if sqlMode {
                Button { inputLine = sqlHistory.back(from: inputLine); focusInput() } label: { Image(systemName: "chevron.up") }
                    .disabled(sqlHistory.isEmpty)
                    .accessibilityLabel("Previous SQL line")
                Button { inputLine = sqlHistory.forward(from: inputLine); focusInput() } label: { Image(systemName: "chevron.down") }
                    .disabled(!sqlHistory.canGoForward)
                    .accessibilityLabel("Next SQL line")
            }
            Button("Send") { submitInput() }
                .buttonStyle(.borderedProminent)
            if !sqlMode {
                Button("EOF") { execution.sendEOF(); focusInput() }.help("Send end-of-file (Ctrl-D)")
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(Color.white.opacity(0.06))
        .overlay(alignment: .top) { Divider() }
    }

    /// Puts the cursor in the terminal input. Deferred a moment so the field exists (it only appears
    /// once a program is running or SQL mode is on) and so it survives the field losing focus on Return.
    private func focusInput() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { inputFocused = true }
    }

    private func submitInput() {
        let line = inputLine
        inputLine = ""
        if sqlMode {
            sqlHistory.add(line)
            SQLiteService.shell.submit(line, projectURL: store.projectURL, console: console,
                                       onExit: { sqlMode = false },
                                       done: {
                                           sqlPrompt = SQLiteService.shell.prompt
                                           sqlDatabase = SQLiteService.shell.databaseName
                                           store.refreshFiles()
                                       })
        } else {
            execution.sendInput(line)
        }
        // Return ends editing on iPadOS; take the focus straight back so there is no second tap.
        DispatchQueue.main.async { inputFocused = true }
    }

    private var statusBar: some View {
        HStack {
            Circle().fill(Self.glow).frame(width: 7, height: 7)
            Text(store.status).lineLimit(1)
            Spacer()
            Text(selectedName).lineLimit(1)
            Text("UTF-8").padding(.leading, 8)
        }
        .font(.system(size: 10, weight: .medium, design: .monospaced))
        .foregroundStyle(.secondary).padding(.horizontal, 12).padding(.vertical, 7)
        .background(Self.bgBar)
    }

    private var aboutSheet: some View {
        ScrollView {
            VStack(spacing: 18) {
                Image("KodexMark").resizable().scaledToFit().frame(width: 96, height: 96)
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                Text("brace").font(.system(size: 38, weight: .black, design: .rounded)).foregroundStyle(Self.glow)
                Text("code anywhere. no wifi needed.").font(.system(.body, design: .rounded))

                aboutCard(title: "ABOUT THE APP", text:
                    "Brace is an offline code editor for iPad. Write and run Python, C and C++ with a real compiler "
                    + "and interpreter built into the app, no internet needed. The terminal is colour-coded, so errors, "
                    + "compiler messages and your program's output are easy to tell apart, and a built-in SQL shell "
                    + "keeps your database saved and lets Python and C/C++ connect to it.")

                aboutCard(title: "ABOUT THE CREATOR", text:
                    "Atharv is a young, innovative mind studying in Class 10, with a passion for building things that "
                    + "people can actually use. Brace started as an idea to make coding possible anywhere, on any iPad, "
                    + "and grew into a complete offline coding studio. Big respect for a student who chose to build "
                    + "the tools instead of waiting for them. Wishing him the very best for everything he creates next.")

                Text("MADE BY ATHARV").font(.system(.headline, design: .rounded)).tracking(2).foregroundStyle(Self.accent)
                Text("Version 1.6 • Offline Python, C and C++ • SQLite")
                    .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
                Button("Done") { showAbout = false }.buttonStyle(.borderedProminent)
            }.padding(28)
        }
        .presentationDetents([.large])
    }

    private func aboutCard(title: String, text: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.system(.caption, design: .rounded).weight(.bold)).tracking(1.5).foregroundStyle(Self.accent)
            Text(text).font(.system(.callout, design: .rounded)).foregroundStyle(.primary.opacity(0.9))
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Self.bgPanel, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var settingsSheet: some View {
        NavigationStack {
            Form {
                Section("Appearance") {
                    Label("Dark interface", systemImage: "moon.fill")
                    Text("The Stage 1 build uses a fixed dark theme. Additional themes are planned.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Section("Introduction") {
                    Button("Replay introduction") { showSettings = false; router.go(.intro) }
                }
                Section("Workspace") {
                    LabeledContent("Project", value: store.projectURL.lastPathComponent)
                    LabeledContent("Storage", value: "On this iPad")
                    Button("Save all open files") { store.saveAll() }
                }
                Section("Offline engines") {
                    Label("Python 3 (embedded CPython) — runs .py files", systemImage: "chevron.left.forwardslash.chevron.right")
                    Label("C (Clang → WebAssembly → WAMR) — runs .c files", systemImage: "curlybraces")
                    Label("C++ (Clang + libc++ → WebAssembly) — runs .cpp files", systemImage: "curlybraces")
                    Text("No network, server or JIT is used. Source is saved before every run. Java has an editor only; SQL and HTML preview keep their built-in engines.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Section("C / C++ compiler") {
                    Picker("Optimization", selection: $optimization) {
                        Text("-O0 (fastest compile)").tag("-O0")
                        Text("-O1 (default)").tag("-O1")
                        Text("-O2 (fastest programs)").tag("-O2")
                    }
                    Text("Programs run on an interpreter, so they are slower than native apps. C++ exceptions and threads each work, but not yet together in one program.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Section("C / C++ packages") {
                    NavigationLink("Browse and install…") { PackagesView(projectURL: store.projectURL) }
                }
                Section("Python packages (offline)") {
                    if packages.isEmpty {
                        Text("No extra packages installed.").font(.caption).foregroundStyle(.secondary)
                    }
                    ForEach(packages) { package in
                        HStack {
                            Text("\(package.name) \(package.version)")
                            Spacer()
                            Button(role: .destructive) { removePackage(package.name) } label: { Image(systemName: "trash") }
                        }
                    }
                    NavigationLink("Browse and install packages") { PyPIBrowser() }
                    Button("Import wheel (.whl)…") { showWheelImporter = true }
                    if !packageMessage.isEmpty { Text(packageMessage).font(.caption) }
                    Text("Only pure-Python wheels can be imported (no native code). Dependencies must be imported one by one.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .task { await refreshPackages() }
            .fileImporter(isPresented: $showWheelImporter,
                          allowedContentTypes: [.item],
                          allowsMultipleSelection: true) { result in
                switch result {
                case .success(let urls):
                    // Any file can be tapped, so check the extension here.
                    let wheels = urls.filter { ["whl", "zip"].contains($0.pathExtension.lowercased()) }
                    if wheels.isEmpty { packageMessage = "Choose a file ending in .whl" } else { importWheels(wheels) }
                case .failure(let error):
                    packageMessage = "File picker error: \(error.localizedDescription)"
                }
            }
            .navigationTitle("Settings")
            .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button("Done") { showSettings = false } } }
        }.presentationDetents([.medium, .large])
    }

    private func refreshPackages() async {
        let list = await PythonRuntime.shared.installedPackages()
        packages = list.map { PythonPackage(name: $0.name, version: $0.version) }
    }

    private func importWheels(_ urls: [URL]) {
        Task {
            for url in urls {
                let access = url.startAccessingSecurityScopedResource()
                let temporary = FileManager.default.temporaryDirectory
                    .appendingPathComponent(UUID().uuidString + "-" + url.lastPathComponent)
                do {
                    try FileManager.default.copyItem(at: url, to: temporary)
                } catch {
                    packageMessage = "Could not read \(url.lastPathComponent): \(error.localizedDescription)"
                    if access { url.stopAccessingSecurityScopedResource() }
                    continue
                }
                if access { url.stopAccessingSecurityScopedResource() }
                let result = await PythonRuntime.shared.installWheel(at: temporary)
                try? FileManager.default.removeItem(at: temporary)
                packageMessage = result.message
            }
            await refreshPackages()
        }
    }

    private func removePackage(_ name: String) {
        Task {
            let result = await PythonRuntime.shared.removePackage(named: name)
            packageMessage = result.message
            await refreshPackages()
        }
    }
}

/// Searchable C/C++ package list: install, choose a version, remove, read the log.
struct PackagesView: View {
    let projectURL: URL
    @State private var query = ""
    @State private var chosen: [String: String] = [:]
    @State private var enabled: [String: String] = [:]
    @State private var busy: String?
    @State private var message = ""

    private var packages: [Package] {
        PackageStore.catalog().filter { query.isEmpty || "\($0.name) \($0.title)".localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        List {
            if !message.isEmpty { Text(message).font(.caption) }
            ForEach(packages) { package in
                VStack(alignment: .leading, spacing: 6) {
                    Text(package.title).font(.headline)
                    Text("\(package.name) · \(package.license) · \(package.languages.joined(separator: ", "))").font(.caption).foregroundStyle(.secondary)
                    if !package.note.isEmpty { Text(package.note).font(.caption) }
                    HStack {
                        Picker("Version", selection: Binding(get: { chosen[package.name] ?? enabled[package.name] ?? package.versions[0].version },
                                                             set: { chosen[package.name] = $0 })) {
                            ForEach(package.versions, id: \.version) { Text($0.version).tag($0.version) }
                        }
                        Spacer()
                        if busy == package.name { ProgressView() }
                        Button("Install") { install(package) }.disabled(busy != nil)
                        if enabled[package.name] != nil { Button("Remove", role: .destructive) { remove(package.name) }.disabled(busy != nil) }
                    }
                    .buttonStyle(.borderless)
                }
            }
            NavigationLink("Installation log") {
                ScrollView { Text((try? String(contentsOf: PackageStore.logURL, encoding: .utf8)) ?? "Empty").font(.caption.monospaced()).padding() }
            }
        }
        .searchable(text: $query)
        .navigationTitle("C / C++ packages")
        .onAppear(perform: refresh)
    }

    private func refresh() {
        do { enabled = try PackageStore.dependencies(projectURL: projectURL) } catch { message = error.localizedDescription }
    }

    private func install(_ package: Package) {
        let wanted = chosen[package.name] ?? enabled[package.name] ?? package.versions[0].version
        guard let version = package.versions.first(where: { $0.version == wanted }) else { return }
        busy = package.name
        Task { @MainActor in
            do {
                try await PackageStore.install(package, version, projectURL: projectURL) { done, total in
                    Task { @MainActor in message = "\(package.name): \(done)/\(total)" }
                }
                message = "\(package.name) \(wanted) enabled for this project."
            } catch { message = error.localizedDescription }
            busy = nil
            refresh()
        }
    }

    private func remove(_ name: String) {
        do { try PackageStore.uninstall(name, projectURL: projectURL, deleteDownload: false); message = "\(name) removed from this project." }
        catch { message = error.localizedDescription }
        refresh()
    }
}

struct PythonPackage: Identifiable {
    let name: String
    let version: String
    var id: String { name }
}

/// Quick as-you-type check: brackets, unterminated strings and Python's missing colon.
enum CodeCheck {
    struct Issue { let line: Int; let message: String; let range: NSRange }

    static func first(in text: String, ext: String) -> Issue? {
        let python = ext == "py"
        guard python || ["c", "h", "cpp", "cc", "hpp", "java", "js"].contains(ext) else { return nil }
        let pairs: [Character: Character] = [")": "(", "]": "[", "}": "{"]
        var stack: [(Character, Int, Int)] = []
        var block: String?
        var offset = 0
        for (number, line) in text.components(separatedBy: "\n").enumerated() {
            let chars = Array(line)
            let depthAtStart = stack.count
            var i = 0, position = offset
            var quote: Character?
            func issue(_ message: String, _ at: Int) -> Issue { Issue(line: number + 1, message: message, range: NSRange(location: at, length: 1)) }
            while i < chars.count {
                let ch = chars[i]
                let rest = String(chars[i..<min(i + 3, chars.count)])
                var step = 1
                if let end = block {
                    if rest.hasPrefix(end) { block = nil; step = end.count }
                } else if let q = quote {
                    if ch == "\\" { step = 2 } else if ch == q { quote = nil }
                } else if python && (rest == "\"\"\"" || rest == "\u{27}\u{27}\u{27}") { block = rest; step = 3 }
                else if !python && rest.hasPrefix("/*") { block = "*/"; step = 2 }
                else if (python && ch == "#") || (!python && rest.hasPrefix("//")) { break }
                else if ch == "\"" || ch == "'" || (ext == "js" && ch == "`") { quote = ch }
                else if "([{".contains(ch) { stack.append((ch, number + 1, position)) }
                else if let open = pairs[ch] {
                    if stack.last?.0 != open { return issue("unexpected \(ch)", position) }
                    stack.removeLast()
                }
                for k in i..<min(i + step, chars.count) { position += chars[k].utf16.count }
                i += step
            }
            if quote != nil && quote != "`" && !line.hasSuffix("\\") { return issue("string is not closed", offset) }
            let code = line.trimmingCharacters(in: .whitespaces)
            let first = code.prefix { $0.isLetter }
            if python && depthAtStart == 0 && stack.isEmpty && block == nil && !code.contains(":") && !code.hasSuffix("\\")
                && ["if", "for", "while", "def", "class", "elif", "else", "try", "except", "finally", "with"].contains(String(first)) {
                return issue("missing : after \(first)", offset)
            }
            offset += line.utf16.count + 1
        }
        if let open = stack.last { return Issue(line: open.1, message: "\(open.0) is never closed", range: NSRange(location: open.2, length: 1)) }
        return nil
    }
}

/// Always-moving code symbols, HUD rings and a scan line, drawn faintly over the workspace.
struct LiveBackdrop: View {
    let active: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !active || reduceMotion || scenePhase != .active)) { timeline in
            Canvas { context, size in
                let t = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3600)
                let w = Double(size.width), h = Double(size.height)
                let symbols = ["{ }", "</>", "=>", "def", "int", "#", "&&"].map {
                    context.resolve(Text($0).font(.system(size: 18, design: .monospaced)).foregroundColor(BraceStyle.cyan))
                }
                for i in 0..<34 {
                    let seed = Double(i) + 1
                    let speed = 12 + 30 * SpaceRenderer.unit(seed * 3)
                    var layer = context
                    layer.opacity = 0.10 + 0.14 * SpaceRenderer.unit(seed * 5)
                    layer.draw(symbols[i % symbols.count], at: CGPoint(
                        x: SpaceRenderer.unit(seed * 7) * w + sin(t + seed) * 14,
                        y: h - (SpaceRenderer.unit(seed * 11) * h + t * speed).truncatingRemainder(dividingBy: max(h, 1))))
                }
                let center = CGPoint(x: w - 110, y: h * 0.32)
                for i in 0..<4 {
                    var ring = context
                    ring.translateBy(x: center.x, y: center.y)
                    ring.rotate(by: .radians(t * (0.3 + 0.2 * Double(i)) * (i % 2 == 0 ? 1 : -1)))
                    let r = 36 + Double(i) * 20
                    ring.stroke(Path(ellipseIn: CGRect(x: -r, y: -r, width: r * 2, height: r * 2)),
                                with: .color((i % 2 == 0 ? BraceStyle.violet : BraceStyle.pink).opacity(0.35)),
                                style: StrokeStyle(lineWidth: 2, dash: [CGFloat(r), 14, 4, 14]))
                }
                let y = (t * 90).truncatingRemainder(dividingBy: max(h, 1))
                context.fill(Path(CGRect(x: 0, y: y - 40, width: w, height: 40)), with: .linearGradient(
                    Gradient(colors: [.clear, BraceStyle.violet.opacity(0.12)]),
                    startPoint: CGPoint(x: 0, y: y - 40), endPoint: CGPoint(x: 0, y: y)))
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Browse every project name on PyPI and install pure-Python wheels with their dependencies.
struct PyPIBrowser: View {
    @State private var names: [String] = []
    @State private var query = ""
    @State private var message = "Loading the package list (large, please wait)…"
    @State private var busy: String?

    private static let popular = ["requests", "rich", "beautifulsoup4", "flask", "sympy", "networkx", "tabulate",
                                  "colorama", "click", "jinja2", "python-dateutil", "tqdm", "mpmath", "pyfiglet"]

    private var results: [String] {
        let q = query.lowercased()
        if q.isEmpty { return Self.popular }
        // The exact name first, then other matches.
        let exact = names.contains(q) ? [q] : []
        return exact + Array(names.lazy.filter { $0 != q && $0.contains(q) }.prefix(100))
    }

    var body: some View {
        List {
            Text(message).font(.caption).foregroundStyle(.secondary)
            ForEach(results, id: \.self) { name in
                HStack {
                    Text(name).font(.body.monospaced())
                    Spacer()
                    if busy == name { ProgressView() }
                    else { Button("Install") { Task { await install(name) } }.buttonStyle(.bordered).disabled(busy != nil) }
                }
            }
        }
        .searchable(text: $query, prompt: "Search packages")
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled(true)
        .navigationTitle("Python packages")
        .task { await loadNames() }
    }

    private func loadNames() async {
        struct Index: Decodable { struct Project: Decodable { let name: String }; let projects: [Project] }
        var request = URLRequest(url: URL(string: "https://pypi.org/simple/")!)
        request.setValue("application/vnd.pypi.simple.v1+json", forHTTPHeaderField: "Accept")
        do {
            let (data, _) = try await URLSession.shared.data(for: request)
            names = try JSONDecoder().decode(Index.self, from: data).projects.map { $0.name.lowercased() }
            message = "\(names.count) packages. Only pure-Python ones can be installed."
        } catch {
            message = "Could not load the list: \(error.localizedDescription)"
        }
    }

    private func install(_ root: String) async {
        struct Release: Decodable {
            struct Info: Decodable { let requires_dist: [String]? }
            struct File: Decodable { let filename: String; let url: URL }
            let info: Info
            let urls: [File]
        }
        busy = root
        defer { busy = nil }
        // NumPy and pandas come with the app when the build includes them.
        var done: Set<String> = ["numpy", "pandas"]
        if root == "numpy" || root == "pandas" { message = "\(root) is bundled with the app and cannot be installed here."; return }
        var queue = [root]
        var failed: [String] = []
        var installed = 0
        while let name = queue.popLast() {
            if !done.insert(name.lowercased()).inserted { continue }
            message = "Installing \(name)…"
            do {
                guard let address = URL(string: "https://pypi.org/pypi/\(name)/json") else { continue }
                let (data, _) = try await URLSession.shared.data(from: address)
                let release = try JSONDecoder().decode(Release.self, from: data)
                guard let wheel = release.urls.first(where: { $0.filename.hasSuffix("-none-any.whl") }) else {
                    failed.append("\(name) (needs compiled code)")
                    continue
                }
                let (downloaded, _) = try await URLSession.shared.download(from: wheel.url)
                let result = await PythonRuntime.shared.installWheel(at: downloaded)
                try? FileManager.default.removeItem(at: downloaded)
                if !result.ok { failed.append("\(name): \(result.message)"); continue }
                installed += 1
                for requirement in release.info.requires_dist ?? [] {
                    // Skip optional extras and dependencies meant only for other systems.
                    if ["extra ==", "win32", "Windows", "python_version <"].contains(where: requirement.contains) { continue }
                    let dependency = requirement.prefix { $0.isLetter || $0.isNumber || "-_.".contains($0) }
                    queue.append(String(dependency))
                }
            } catch {
                failed.append("\(name): \(error.localizedDescription)")
            }
        }
        message = failed.isEmpty ? "Installed \(root) (\(installed) package(s))."
            : "Installed \(installed). Failed: \(failed.joined(separator: "; "))"
    }
}
