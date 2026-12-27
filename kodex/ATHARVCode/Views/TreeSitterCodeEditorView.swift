import SwiftUI
import UIKit
import Runestone
import TreeSitterCRunestone
import TreeSitterCPPRunestone

/// A Tree-sitter-backed editor for C and C++. The grammars and highlight queries
/// are compiled into the app by Swift Package Manager, so parsing works offline.
struct TreeSitterCodeEditorView: UIViewRepresentable {
    @Binding var text: String
    let fileExtension: String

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
        return view
    }

    func updateUIView(_ view: Runestone.TextView, context: Context) {
        context.coordinator.parent = self
        guard view.text != text else { return }
        let oldSelection = view.selectedRange
        view.setState(makeState(for: text, extension: fileExtension))
        let utf16Length = (text as NSString).length
        let location = min(oldSelection.location, utf16Length)
        let length = min(oldSelection.length, max(0, utf16Length - location))
        view.selectedRange = NSRange(location: location, length: length)
    }

    private func makeState(for source: String, extension ext: String) -> TextViewState {
        let language: TreeSitterLanguage
        switch ext.lowercased() {
        case "c", "h":
            language = .c
        default:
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
    static let background = UIColor(red: 0.055, green: 0.047, blue: 0.098, alpha: 1)
    static let accent = UIColor(red: 0.62, green: 0.42, blue: 1.0, alpha: 1)
    static let selection = UIColor(red: 0.30, green: 0.22, blue: 0.48, alpha: 0.55)

    let font = UIFont.monospacedSystemFont(ofSize: 17, weight: .regular)
    let textColor = UIColor(red: 0.93, green: 0.91, blue: 0.99, alpha: 1)
    let gutterBackgroundColor = UIColor(red: 0.045, green: 0.038, blue: 0.082, alpha: 1)
    let gutterHairlineColor = UIColor(red: 0.20, green: 0.17, blue: 0.29, alpha: 1)
    let lineNumberColor = UIColor(red: 0.48, green: 0.45, blue: 0.60, alpha: 1)
    let lineNumberFont = UIFont.monospacedSystemFont(ofSize: 13, weight: .regular)
    let selectedLineBackgroundColor = UIColor(red: 0.13, green: 0.11, blue: 0.22, alpha: 1)
    let selectedLinesLineNumberColor = UIColor(red: 0.80, green: 0.72, blue: 1.0, alpha: 1)
    let selectedLinesGutterBackgroundColor = UIColor(red: 0.10, green: 0.08, blue: 0.18, alpha: 1)
    let invisibleCharactersColor = UIColor(red: 0.35, green: 0.31, blue: 0.46, alpha: 1)
    let pageGuideHairlineColor = UIColor.clear
    let pageGuideBackgroundColor = UIColor.clear
    let markedTextBackgroundColor = UIColor(red: 0.30, green: 0.22, blue: 0.48, alpha: 0.35)

    func textColor(for highlightName: String) -> UIColor? {
        let name = highlightName.lowercased()
        if name.hasPrefix("comment") { return UIColor(red: 0.47, green: 0.50, blue: 0.66, alpha: 1) }
        if name.hasPrefix("string") or name.hasPrefix("character") { return UIColor(red: 0.50, green: 0.97, blue: 0.72, alpha: 1) }
        if name.hasPrefix("number") or name.hasPrefix("float") { return UIColor(red: 1.00, green: 0.78, blue: 0.40, alpha: 1) }
        if name.hasPrefix("keyword") or name.hasPrefix("conditional") or name.hasPrefix("repeat") { return UIColor(red: 0.78, green: 0.56, blue: 1.00, alpha: 1) }
        if name.hasPrefix("type") or name.hasPrefix("constructor") { return UIColor(red: 0.46, green: 0.86, blue: 1.00, alpha: 1) }
        if name.hasPrefix("function") or name.hasPrefix("method") { return UIColor(red: 0.67, green: 0.80, blue: 1.00, alpha: 1) }
        if name.hasPrefix("operator") or name.hasPrefix("punctuation") { return UIColor(red: 0.82, green: 0.79, blue: 0.94, alpha: 1) }
        if name.hasPrefix("constant") or name.hasPrefix("boolean") { return UIColor(red: 1.00, green: 0.62, blue: 0.45, alpha: 1) }
        if name.hasPrefix("property") or name.hasPrefix("field") { return UIColor(red: 0.90, green: 0.72, blue: 0.95, alpha: 1) }
        return nil
    }

    func fontTraits(for highlightName: String) -> FontTraits {
        let name = highlightName.lowercased()
        return (name.hasPrefix("keyword") || name.hasPrefix("type")) ? .bold : []
    }
}
