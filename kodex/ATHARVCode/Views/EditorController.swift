import UIKit
import Runestone
import Combine

/// What find/replace needs from whichever editor is on screen.
protocol EditableTextView: UIResponder {
    var currentText: String { get }
    var selectedRange: NSRange { get set }
    func showMatch(_ range: NSRange?)
    func replaceRanges(_ ranges: [NSRange], with replacement: String)
}

extension UITextView: EditableTextView {
    var currentText: String { text ?? "" }

    func showMatch(_ range: NSRange?) {
        let full = NSRange(location: 0, length: textStorage.length)
        textStorage.removeAttribute(.backgroundColor, range: full)
        guard let range, NSMaxRange(range) <= textStorage.length else { return }
        textStorage.addAttribute(.backgroundColor, value: UIColor.systemPurple.withAlphaComponent(0.55), range: range)
        scrollRangeToVisible(range)
    }

    /// Goes through UITextInput so that every replacement can be undone.
    func replaceRanges(_ ranges: [NSRange], with replacement: String) {
        undoManager?.beginUndoGrouping()
        for range in ranges.sorted(by: { $0.location > $1.location }) {
            guard let start = position(from: beginningOfDocument, offset: range.location),
                  let end = position(from: start, offset: range.length),
                  let target = textRange(from: start, to: end) else { continue }
            replace(target, withText: replacement)
        }
        undoManager?.endUndoGrouping()
    }
}

extension Runestone.TextView: EditableTextView {
    var currentText: String { text }

    func showMatch(_ range: NSRange?) {
        guard let range else { highlightedRanges = []; return }
        highlightedRanges = [HighlightedRange(range: range, color: UIColor.systemPurple.withAlphaComponent(0.55))]
        scrollRangeToVisible(range)
    }

    func replaceRanges(_ ranges: [NSRange], with replacement: String) {
        let items = ranges.sorted { $0.location < $1.location }
            .map { BatchReplaceSet.Replacement(range: $0, text: replacement) }
        replaceText(in: BatchReplaceSet(replacements: items))
    }
}

/// Holds a weak link to the visible editor.
final class EditorController: ObservableObject {
    private weak var view: (any EditableTextView)?
    private var didEdit: (() -> Void)?

    func attach(_ view: any EditableTextView, didEdit: @escaping () -> Void) {
        self.view = view
        self.didEdit = didEdit
    }

    var cursor: Int { view?.selectedRange.location ?? 0 }

    func show(_ range: NSRange?) {
        guard let view else { return }
        if let range, NSMaxRange(range) > (view.currentText as NSString).length { return }
        view.showMatch(range)
    }

    /// Selects the match and returns the keyboard to the editor.
    func finish(selecting range: NSRange?) {
        guard let view else { return }
        view.showMatch(nil)
        if let range, NSMaxRange(range) <= (view.currentText as NSString).length {
            view.selectedRange = range
            view.becomeFirstResponder()
        }
    }

    func replace(_ ranges: [NSRange], with replacement: String) {
        guard let view, !ranges.isEmpty else { return }
        let length = (view.currentText as NSString).length
        guard ranges.allSatisfy({ NSMaxRange($0) <= length }) else { return }
        view.showMatch(nil)
        view.replaceRanges(ranges, with: replacement)
        didEdit?()
    }
}
