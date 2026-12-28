import SwiftUI

struct LauncherView: View {
    @EnvironmentObject private var store: ProjectStore
    @EnvironmentObject private var router: AppRouter
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var appeared = false
    @State private var picked: String?

    private struct Language: Identifiable {
        let id: String
        let glyph: String
        let detail: String
        let color: Color
    }

    private let languages = [
        Language(id: "C", glyph: "C", detail: "Compile and run", color: BraceStyle.cyan),
        Language(id: "C++", glyph: "C++", detail: "Compile and run", color: BraceStyle.violet),
        Language(id: "Python", glyph: "py", detail: "Run on this iPad", color: .yellow),
        Language(id: "SQL", glyph: "sql", detail: "SQLite terminal", color: .orange),
        Language(id: "HTML", glyph: "</>", detail: "Live preview", color: BraceStyle.pink),
        Language(id: "JavaScript", glyph: "js", detail: "Runs inside HTML pages", color: BraceStyle.mint),
        Language(id: "Swift", glyph: "sw", detail: "Editing only", color: .red),
        Language(id: "Lua", glyph: "lua", detail: "Editing only", color: .blue),
    ]

    var body: some View {
        ZStack {
            TimelineView(.animation(minimumInterval: 1.0 / 20.0, paused: reduceMotion || scenePhase != .active)) { timeline in
                Canvas { context, size in
                    SpaceRenderer.draw(&context, size: size,
                                       time: timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3600))
                }
            }
            .ignoresSafeArea()
            .accessibilityHidden(true)

            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    header
                    Button { router.open(.files) } label: {
                        card(glyph: "{ }", title: "View all files", detail: store.projectURL.lastPathComponent, color: .white)
                    }
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 170), spacing: 16)], spacing: 16) {
                        ForEach(Array(languages.enumerated()), id: \.element.id) { index, language in
                            Button { choose(language.id) } label: {
                                card(glyph: language.glyph, title: language.id, detail: language.detail, color: language.color)
                            }
                            .opacity(appeared ? 1 : 0)
                            .offset(y: appeared ? 0 : 24)
                            .animation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.75).delay(Double(index) * 0.05), value: appeared)
                        }
                    }
                    recent
                    HStack(spacing: 14) {
                        Button { router.open(.settings) } label: { pill("Settings", icon: "gearshape.fill") }
                        Button { router.go(.intro) } label: { pill("Replay introduction", icon: "play.circle.fill") }
                    }
                }
                .padding(32)
                .frame(maxWidth: 940)
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(PressStyle())
        }
        .foregroundStyle(.white)
        .onAppear { appeared = true }
        .sheet(isPresented: Binding(get: { picked != nil }, set: { if !$0 { picked = nil } })) {
            if let language = picked { fileList(language) }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("brace")
                .font(.system(size: 54, weight: .black, design: .rounded))
                .foregroundStyle(BraceStyle.glow)
                .shadow(color: BraceStyle.violet.opacity(0.7), radius: 16)
            Text("What would you like to build?")
                .font(.system(.title3, design: .rounded))
                .foregroundStyle(.white.opacity(0.75))
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder private var recent: some View {
        let items = store.recentFiles
        if !items.isEmpty {
            Text("Recent files").font(.system(.headline, design: .rounded))
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(items, id: \.url) { item in
                        Button { store.open(item.url); router.go(.workspace) } label: { pill(item.name, icon: "doc.text") }
                    }
                }
            }
        }
    }

    private func choose(_ language: String) {
        picked = language
    }

    private func fileList(_ language: String) -> some View {
        let files = store.allFiles(for: language)
        return NavigationStack {
            List {
                if files.isEmpty { Text("No \(language) files yet").foregroundStyle(.secondary) }
                ForEach(files, id: \.path) { url in
                    Button {
                        picked = nil
                        store.languageFilter = language
                        store.open(url)
                        router.go(.workspace)
                    } label: {
                        VStack(alignment: .leading) {
                            Text(url.lastPathComponent).font(.system(.body, design: .monospaced))
                            Text(url.deletingLastPathComponent().lastPathComponent).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                Button {
                    picked = nil
                    store.navigateToProjectRoot()
                    store.openOrCreateLanguageFile(language)
                    router.go(.workspace)
                } label: {
                    Label(files.isEmpty ? "Create a \(language) file" : "Open the main \(language) file",
                          systemImage: files.isEmpty ? "plus" : "doc")
                }
            }
            .navigationTitle("\(language) files")
            .toolbar { Button("Close") { picked = nil } }
        }
        .preferredColorScheme(.dark)
    }

    private func card(glyph: String, title: String, detail: String, color: Color) -> some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        return VStack(alignment: .leading, spacing: 10) {
            Text(glyph)
                .font(.system(size: 30, weight: .heavy, design: .monospaced))
                .foregroundStyle(color)
                .shadow(color: color.opacity(0.8), radius: 9)
            Text(title).font(.system(.title3, design: .rounded).weight(.bold))
            Text(detail).font(.system(.footnote, design: .rounded)).foregroundStyle(.white.opacity(0.7))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(LinearGradient(colors: [.white.opacity(0.13), color.opacity(0.07)], startPoint: .topLeading, endPoint: .bottomTrailing), in: shape)
        .overlay(shape.stroke(LinearGradient(colors: [color.opacity(0.8), .white.opacity(0.08), color.opacity(0.35)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.2))
        .contentShape(shape)
        .accessibilityElement(children: .combine)
    }

    private func pill(_ title: String, icon: String) -> some View {
        Label(title, systemImage: icon)
            .font(.system(.subheadline, design: .rounded).weight(.semibold))
            .lineLimit(1)
            .padding(.horizontal, 18).padding(.vertical, 12)
            .background(.white.opacity(0.10), in: Capsule())
            .overlay(Capsule().stroke(.white.opacity(0.22)))
    }

    private struct PressStyle: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .scaleEffect(configuration.isPressed ? 0.95 : 1)
                .brightness(configuration.isPressed ? 0.12 : 0)
                .animation(.spring(response: 0.25, dampingFraction: 0.6), value: configuration.isPressed)
        }
    }
}
