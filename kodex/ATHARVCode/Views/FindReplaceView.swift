import SwiftUI

/// Find and replace bar for the file in the editor.
struct FindReplaceView: View {
    let editor: EditorController
    let text: String
    let onClose: () -> Void

    @State private var query = ""
    @State private var replacement = ""
    @State private var caseSensitive = false
    @State private var matches: [NSRange] = []
    @State private var current = 0
    @FocusState private var queryFocused: Bool

    private var currentMatch: NSRange? { matches.indices.contains(current) ? matches[current] : nil }

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                field("Find", text: $query, icon: "magnifyingglass")
                    .focused($queryFocused)
                    .onSubmit { move(1) }
                Text(query.isEmpty ? "" : matches.isEmpty ? "No matches" : "\(current + 1) of \(matches.count)")
                    .font(.caption.monospacedDigit()).foregroundStyle(.secondary).frame(minWidth: 76)
                Button { move(-1) } label: { Image(systemName: "chevron.up") }
                    .disabled(matches.isEmpty).accessibilityLabel("Previous match")
                Button { move(1) } label: { Image(systemName: "chevron.down") }
                    .disabled(matches.isEmpty).accessibilityLabel("Next match")
                Button { caseSensitive.toggle() } label: {
                    Text("Aa").fontWeight(caseSensitive ? .heavy : .regular)
                        .foregroundStyle(caseSensitive ? Color.accentColor : Color.secondary)
                }
                .accessibilityLabel("Match case")
                .accessibilityValue(caseSensitive ? "On" : "Off")
                Button { editor.finish(selecting: currentMatch); onClose() } label: { Image(systemName: "xmark.circle.fill") }
                    .accessibilityLabel("Close find")
            }
            HStack(spacing: 10) {
                field("Replace with", text: $replacement, icon: "arrow.2.squarepath")
                Button("Replace") {
                    if let range = currentMatch { editor.replace([range], with: replacement) }
                }
                .disabled(currentMatch == nil)
                Button("Replace all") { editor.replace(matches, with: replacement) }
                    .disabled(matches.isEmpty)
            }
            let typos = TextSearch.typos(in: text)
            if !typos.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        Text("Possible typos:").font(.caption).foregroundStyle(.secondary)
                        ForEach(typos, id: \.range.location) { typo in
                            Button("\(typo.original) → \(typo.suggestion)") {
                                editor.replace([typo.range], with: typo.suggestion)
                            }
                            .font(.caption.monospaced()).buttonStyle(.bordered)
                        }
                    }
                }
            }
        }
        .padding(10)
        .background(Color.white.opacity(0.05))
        .onAppear { queryFocused = true; refresh(from: editor.cursor) }
        .onDisappear { editor.show(nil) }
        .onChange(of: query) { _ in refresh(from: editor.cursor) }
        .onChange(of: caseSensitive) { _ in refresh(from: editor.cursor) }
        .onChange(of: text) { newText in refresh(from: currentMatch?.location ?? 0, in: newText) }
    }

    private func field(_ title: String, text: Binding<String>, icon: String) -> some View {
        HStack {
            Image(systemName: icon).foregroundStyle(.secondary)
            TextField(title, text: text)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled(true)
        }
        .padding(8)
        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
    }

    private func refresh(from location: Int, in source: String? = nil) {
        matches = TextSearch.matches(of: query, in: source ?? text, caseSensitive: caseSensitive)
        current = TextSearch.index(atOrAfter: location, in: matches) ?? 0
        editor.show(currentMatch)
    }

    private func move(_ delta: Int) {
        current = TextSearch.step(current, by: delta, count: matches.count)
        editor.show(currentMatch)
    }
}
