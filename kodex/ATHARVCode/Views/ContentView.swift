import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @EnvironmentObject private var store: ProjectStore
    @EnvironmentObject private var console: ConsoleModel
    @EnvironmentObject private var execution: ExecutionService
    @AppStorage("atharv.themeMode") private var themeMode: String = "dark"
    @FocusState private var inputFocused: Bool
    @State private var searchText = ""
    @State private var showSearch = false
    @State private var terminalVisible = true
    @State private var sqlMode = false
    @State private var sqlPrompt = "sql> "
    @State private var sqlDatabase = SQLiteService.databaseName
    @State private var sqlHistory = InputHistory()
    @State private var showWheelImporter = false
    @State private var packages: [PythonPackage] = []
    @State private var packageMessage = ""
    /// Controls the left file explorer. When detail-only, editor+terminal use a side-by-side layout.
    @State private var columnVisibility: NavigationSplitViewVisibility = .all
    
    // MARK: - Theme Configuration
    private static let accent = Color(red: 0.62, green: 0.42, blue: 1.00)
    private static let cyanAccent = Color(red: 0.0, green: 1.0, blue: 0.89)
    private static let violetAccent = Color(red: 0.58, green: 0.0, blue: 1.0)
    private static let magentaAccent = Color(red: 1.0, green: 0.0, blue: 0.65)
    private static let secondaryAccent = Color(red: 1.0, green: 0.48, blue: 0.96)
    private static let bgMain = LinearGradient(gradients: [
        Color(red: 0.02, green: 0.01, blue: 0.08),
        Color(red: 0.05, green: 0.03, blue: 0.12),
        Color(red: 0.01, green: 0.01, blue: 0.05)
    ], startPoint: .topLeading, endPoint: .bottomTrailing)
    private static let bgPanel = LinearGradient(gradients: [
        Color(red: 0.08, green: 0.05, blue: 0.14),
        Color(red: 0.05, green: 0.04, blue: 0.12),
        Color(red: 0.03, green: 0.02, blue: 0.08)
    ], startPoint: .topLeading, endPoint: .bottomTrailing)
    private static let bgBar = LinearGradient(gradients: [
        Color(red: 0.12, green: 0.08, blue: 0.2),
        Color(red: 0.08, green: 0.05, blue: 0.14),
    ], startPoint: .leading, endPoint: .trailing)
    private static let glow = LinearGradient(gradients: [
        cyanAccent, violetAccent, magentaAccent
    ], startPoint: .topLeading, endPoint: .bottomTrailing)
    private static let cardBackground = Color(red: 0.07, green: 0.04, blue: 0.1, opacity: 0.85)
    private static let cardShadow = Color.black.opacity(0.45)
    
    // Theme mode enum
    private enum ThemeMode: String, CaseIterable, Identifiable {
        case dark, light
        var id: String { self.rawValue }
    }
    
    // MARK: - Body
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
                } else if sqlMode && !execution.isRunning {
                    terminalBody(fillHeight: true)
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Self.accent.opacity(0.25), lineWidth: 1))
                        .padding(12)
                } else if columnVisibility == .detailOnly && terminalVisible {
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
                    } else {
                        editorArea
                        if terminalVisible { terminalPanel }
                    }
                statusBar
            }
            .background(backgroundGradient)
            .onAppear { enterSQLScreenIfNeeded() }
            .onChange(of: store.selectedFile) { _ in enterSQLScreenIfNeeded() }
        }
        .tint(Self.accent)
        .preferredColorScheme(themeMode == .dark ? .dark : .light)
        .toolbar(.hidden, for: .navigationBar)
    }
    
    // MARK: - Background Gradient
    var backgroundGradient: some View {
        GroupBasedOn(themeMode == .dark ? darkGradient : lightGradient)
    }
    
    var darkGradient: some View {
        LinearGradient(gradients: [
            Color(red: 0.02, green: 0.01, blue: 0.08),
            Color(red: 0.05, green: 0.03, blue: 0.12),
            Color(red: 0.01, green: 0.01, blue: 0.05)
        ], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
    
    var lightGradient: some View {
        LinearGradient(gradients: [
            Color(red: 0.95, green: 0.96, blue: 0.98),
            Color(red: 0.9, green: 0.91, blue: 0.89),
        ], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
    
    // MARK: - Sidebar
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
                        Text(store.currentDirectoryURL.path.replacingOccurrences(of: store.projectURL.path + "/", with: ""))
                            .font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                Spacer(minLength: 4)
                Button { showNewFile = true } label: { Image(systemName: "doc.badge.plus") }.help("New file in this folder")
                Button { showNewFolder = true } label: { Image(systemName: "folder.badge.plus") }.help("New folder here")
                Button { store.refreshFiles() } label: { Image(systemName: "arrow.clockwise") }
            }.padding(.horizontal, 12).padding(.bottom, 10)
            Divider()
            List {
                ForEach(store.files) { file in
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
    
    // MARK: - File Row
    private func fileRow(_ file: ProjectFile) -> some View {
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
    
    // MARK: - Top Bar
    private var topBar: some View {
        HStack(spacing: 12) {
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
            Button { showSearch.toggle() } label: { Image(systemName: "magnifyingglass") }.help("Search in file")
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
            Button { showPreview = true } label: { Image(systemName: "globe") }.labelStyle(.iconOnly).help("Preview local HTML project")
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
    
    // MARK: - Mode Switcher
    private var modeSwitch: some View {
        HStack(spacing: 4) {
            modeButton("output", active: !sqlMode) { sqlMode = false }
            modeButton("sql", active: sqlMode) {
                guard !execution.isRunning else { return }
                if !sqlMode {
                    sqlMode = true
                    SQLiteService.shell.activateDatabase(projectURL: store.projectURL, databaseURL: nil) {
                        sqlPrompt = SQLiteService.shell.prompt
                        sqlDatabase = SQLiteService.shell.databaseName
                        console.append("SQL terminal • \(sqlDatabase) • type .help for commands\n", kind: .system)
                        store.refreshFiles()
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
    }
    
    // MARK: - Input Bar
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
    
    // MARK: - Focus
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
        DispatchQueue.main.async { inputFocused = true }
    }
    
    // MARK: - Status Bar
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
    
    // MARK: - About Sheet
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
                Text("Version 1.7 • Offline Python, C and C++ • SQLite")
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
    
    // MARK: - Settings Sheet
    private var settingsSheet: some View {
        NavigationStack {
            Form {
                Section("Appearance") {
                    Picker("Theme", selection: $themeMode) {
                        Text("Dark").tag(ThemeMode.dark)
                        Text("Light").tag(ThemeMode.light)
                    }
                    .font(.caption).foregroundStyle(.secondary)
                    .onChange(of: themeMode) { newValue in
                        // Theme change handled on view refresh
                    }
                    
                    // Color appearance preview
                    HStack {
                        Circle()
                            .fill(Self.accent)
                            .frame(width: 30, height: 30)
                        Text("Accent color").font(.system(.caption, design: .rounded)).foregroundStyle(.secondary)
                    }
                    
                    Toggle("Reduced motion", systemImage: "moon.fill")
                        .font(.caption).foregroundStyle(.secondary)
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
                    Text("Programs run on an interpreter, so they are slower than native apps. C++ exceptions and threads are not supported by this WebAssembly toolchain.")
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
                    Button("Import wheel (.whl)…") { showWheelImporter = true }
                    if !packageMessage.isEmpty { Text(packageMessage).font(.caption) }
                    Text("Only pure-Python wheels can be imported (no native code). Dependencies must be imported one by one.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .task { await refreshPackages() }
                .fileImporter(isPresented: $showWheelImporter,
                              allowedContentTypes: [UTType(filenameExtension: "whl") ?? .data, .zip],
                              allowsMultipleSelection: true) { result in
                    if case .success(let urls) = result { importWheels(urls) }
                }
                .navigationTitle("Settings")
                .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button("Done") { showSettings = false } } }
            }
            .task { await refreshPackages() }
        }
    }
    
    private func refreshPackages() async {
        let list = await PythonRuntime.shared.installedPackages()
        packages = list.map { PythonPackage(name: $0.name, version: $0.version) }
    }
    
    private func importWheels(_ urls: [URL]) {
        Task {
            for url in urls {
                let gain = url.startAccessingSecurityScopedResource()
                let temporary = FileManager.default.temporaryDirectory
                    .appendingPathComponent(UUID().uuidString + "-" + url.lastPathComponent)
                do {
                    try FileManager.default.copyItem(at: url, to: temporary)
                } catch {
                    packageMessage = "Could not read \(url.lastPathComponent): \(error.localizedDescription)"
                    if gain { url.stopAccessingSecurityScopedResource() }
                    continue
                }
                if gain { url.stopAccessingSecurityScopedResource() }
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

// MARK: - Package Management Structures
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
