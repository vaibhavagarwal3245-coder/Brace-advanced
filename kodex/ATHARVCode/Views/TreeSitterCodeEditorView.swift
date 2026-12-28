import SwiftUI
import UIKit
import Runestone
import TreeSitterCRunestone
import TreeSitterCPPRunestone
import TreeSitterPythonRunestone
import TreeSitterJavaRunestone
import TreeSitterSwiftRunestone
import TreeSitterLuaRunestone
import TreeSitterSQLRunestone
import TreeSitterJavaScriptRunestone
import TreeSitterTypeScriptRunestone
import TreeSitterTSXRunestone
import TreeSitterHTMLRunestone
import TreeSitterCSSRunestone
import TreeSitterJSONRunestone

/// Multi-language Tree-sitter editor. Each supported extension selects its own
/// bundled grammar and upstream highlight query; parsing works offline.
struct TreeSitterCodeEditorView: UIViewRepresentable {
    @Binding var text: String
    let fileExtension: String
    let controller: EditorController

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> Runestone.TextView {
        let view = Runestone.TextView(frame: .zero)
        view.editorDelegate = context.coordinator
        view.backgroundColor = BraceParserTheme.background
        view.showLineNumbers = true
        view.isLineWrappingEnabled = false
        view.autocapitalizationType = .none
        view.autocorrectionType = .no
        view.spellCheckingType = .no
        view.smartQuotesType = .no
        view.smartDashesType = .no
        view.smartInsertDeleteType = .no
        view.keyboardDismissMode = .interactive
        view.insertionPointColor = BraceParserTheme.accent
        view.selectionBarColor = BraceParserTheme.accent
        view.selectionHighlightColor = BraceParserTheme.selection
        view.setState(makeState(for: text, extension: fileExtension))
        attach(view, context.coordinator)
        return view
    }

    func updateUIView(_ view: Runestone.TextView, context: Context) {
        context.coordinator.parent = self
        attach(view, context.coordinator)
        guard view.text != text else { return }
        let oldSelection = view.selectedRange
        view.setState(makeState(for: text, extension: fileExtension))
        let utf16Length = (text as NSString).length
        let location = min(oldSelection.location, utf16Length)
        let length = min(oldSelection.length, max(0, utf16Length - location))
        view.selectedRange = NSRange(location: location, length: length)
    }

    private func attach(_ view: Runestone.TextView, _ coordinator: Coordinator) {
        controller.attach(view) { [weak view, weak coordinator] in
            if let view { coordinator?.textViewDidChange(view) }
        }
    }

    private func makeState(for source: String, extension ext: String) -> TextViewState {
        let language: TreeSitterLanguage
        switch ext.lowercased() {
        // C family
        case "c", "h":
            language = .c
        case "cc", "cpp", "cxx", "hpp", "hh", "hxx":
            language = .cpp

        // Main Brace languages
        case "py", "pyw":
            language = .python
        case "java":
            language = .java
        case "swift":
            language = .swift
        case "lua":
            language = .lua
        case "sql":
            language = .sql

        // Web languages
        case "js", "mjs", "cjs":
            language = .javaScript
        case "jsx":
            language = .jsx
        case "ts", "mts", "cts":
            language = .typeScript
        case "tsx":
            language = .tsx
        case "html", "htm":
            language = .html
        case "css":
            language = .css
        case "json", "ipynb":
            language = .json

        default:
            // The caller only routes known grammar extensions here.
            language = .cpp
        }
        return TextViewState(text: source, theme: BraceParserTheme.shared, language: language)
    }

    final class Coordinator: NSObject, TextViewDelegate {
        var parent: TreeSitterCodeEditorView
        init(_ parent: TreeSitterCodeEditorView) { self.parent = parent }

        func textViewDidChange(_ textView: Runestone.TextView) {
            parent.text = textView.text
        }
    }
}

private final class BraceParserTheme: Theme {
    static let shared = BraceParserTheme()
    static let background = UIColor(red: 0.047, green: 0.081, blue: 0.086, alpha: 1)
    static let accent = UIColor(red: 0.420, green: 0.807, blue: 0.880, alpha: 1)
    static let selection = UIColor(red: 0.220, green: 0.393, blue: 0.422, alpha: 0.55)

    let font = UIFont.monospacedSystemFont(ofSize: 17, weight: .regular)
    let textColor = UIColor(red: 0.910, green: 0.963, blue: 0.871, alpha: 1)
    let gutterBackgroundColor = UIColor(red: 0.038, green: 0.067, blue: 0.072, alpha: 1)
    let gutterHairlineColor = UIColor(red: 0.170, green: 0.250, blue: 0.255, alpha: 1)
    let lineNumberColor = UIColor(red: 0.450, green: 0.550, blue: 0.528, alpha: 1)
    let lineNumberFont = UIFont.monospacedSystemFont(ofSize: 13, weight: .regular)
    let selectedLineBackgroundColor = UIColor(red: 0.110, green: 0.183, blue: 0.194, alpha: 1)
    let selectedLinesLineNumberColor = UIColor(red: 0.720, green: 0.907, blue: 0.880, alpha: 1)
    let selectedLinesGutterBackgroundColor = UIColor(red: 0.080, green: 0.147, blue: 0.158, alpha: 1)
    let invisibleCharactersColor = UIColor(red: 0.310, green: 0.410, blue: 0.405, alpha: 1)
    let pageGuideHairlineColor = UIColor.clear
    let pageGuideBackgroundColor = UIColor.clear
    let markedTextBackgroundColor = UIColor(red: 0.220, green: 0.393, blue: 0.422, alpha: 0.35)

    func textColor(for highlightName: String) -> UIColor? {
        let name = highlightName.lowercased()
        if name.hasPrefix("comment") { return UIColor(red: 0.470, green: 0.607, blue: 0.581, alpha: 1) }
        if name.hasPrefix("string") || name.hasPrefix("character") { return UIColor(red: 0.500, green: 0.970, blue: 0.720, alpha: 1) }
        if name.hasPrefix("number") || name.hasPrefix("float") { return UIColor(red: 1.000, green: 0.780, blue: 0.400, alpha: 1) }
        if name.hasPrefix("keyword") || name.hasPrefix("conditional") || name.hasPrefix("repeat") { return UIColor(red: 0.560, green: 0.853, blue: 0.880, alpha: 1) }
        if name.hasPrefix("type") || name.hasPrefix("constructor") { return UIColor(red: 0.460, green: 0.860, blue: 1.000, alpha: 1) }
        if name.hasPrefix("function") || name.hasPrefix("method") { return UIColor(red: 0.670, green: 0.800, blue: 1.000, alpha: 1) }
        if name.hasPrefix("operator") || name.hasPrefix("punctuation") { return UIColor(red: 0.790, green: 0.890, blue: 0.827, alpha: 1) }
        if name.hasPrefix("constant") || name.hasPrefix("boolean") { return UIColor(red: 1.000, green: 0.620, blue: 0.450, alpha: 1) }
        if name.hasPrefix("property") || name.hasPrefix("field") { return UIColor(red: 0.720, green: 0.873, blue: 0.836, alpha: 1) }
        return nil
    }

    func fontTraits(for highlightName: String) -> FontTraits {
        let name = highlightName.lowercased()
        return (name.hasPrefix("keyword") || name.hasPrefix("type")) ? .bold : []
    }
}
