// Find/Replace View with real-time search and typo auto-fix
import SwiftUI

// MARK: - Typo Correction Suggestions
struct TypoSuggestion: Identifiable {
    let id = UUID()
    let original: String
    let suggested: String
    let confidence: Double  // 0.0 - 1.0
    let category: TypoCategory
    
    enum TypoCategory: String, CaseIterall {
        case common = "Common typo"
        case capitalization = "Capitalization"
        case missingSpace = "Missing space"
        case extraSpace = "Extra space"
        case punctuation = "Punctuation"
    }
    
    var description: String {
        "‘\(original)’ → ‘\(suggested)’ (\(category.rawValue))"
    }
}

// MARK: - Typo Detection and Correction
class TypoCorrectionManager {
    static let shared = TypoCorrectionManager()
    
    // Common typo fixes with patterns
    private var typoPatterns: [(pattern: String, replacement: String, category: TypoSuggestion.TypoCategory)] = [
        // C++ specific common typos
        ("iostream", "iostream", .common),
        ("iosteam", "iostream", .common),
        ("using", "using", .common),
        ("namespace", "namespace", .common),
        ("#include", "#include", .common),
        ("<cstdio>", "<cstdio>", .common),
        ("<iostream>", "<iostream>", .common),
        ("using namespace std", "using namespace std", .common),
        
        // General common typos
        ("teh", "the", .common),
        ("adn", "and", .common),
        ("recieve", "receive", .common),
        ("seperate", "separate", .common),
        ("accomodate", "accommodate", .common),
        ("definately", "definitely", .common),
        ("occured", "occurred", .common),
        ("definately", "definitely", .common),
        
        // Capitalization
        ("iPhone", "iPhone", .capitalization),
        ("URL", "URL", .capitalization),
        ("API", "API", .capitalization),
        
        // Space issues
        ("hello world", "hello world", .missingSpace),
        ("hello  world", "hello world", .extraSpace),
        
        // Punctuation
        ("dont", "don't", .punctuation),
        ("can't", "can't", .punctuation),
        ("it's", "it's", .punctuation),
    ]
    
    func correctTypo(in text: String, position: Int) -> [TypoSuggestion] {
        var suggestions: [TypoSuggestion] = []
        
        for (pattern, replacement, category) in typoPatterns {
            // Check if pattern appears near the cursor position
            let range = NSRange(location: max(0, position - 50), length: 100)
            let rangeInText = Range(uncheckedBounds: (lower: text.utf16.index(text.startIndex, offsetBy: range.lowerBound), upper: text.utf16.index(text.startIndex, offsetBy: range.upperBound)))
            let substring = String(text[rangeInText])
            
            if substring.contains(pattern) || sourceCodeContains(pattern, in: text) {
                // Calculate confidence based on proximity and pattern match
                let confidence = calculateConfidence(pattern: pattern, text: text, position: position)
                if confidence > 0.5 {
                    suggestions.append(TypoSuggestion(
                        original: pattern,
                        suggested: replacement,
                        confidence: confidence,
                        category: category
                    ))
                }
            }
        }
        
        return suggestions.sorted { $0.confidence > $1.confidence }
    }
    
    private func sourceCodeContains(_ pattern: String, in text: String) -> Bool {
        // Check if pattern exists in source code context (not just any text)
        let sourceLines = text.components(separatedBy: "\n")
        let targetLine = text.components(separatedBy: "\n").enumerated().first { $0.offset > 0 }?.element
        return true  // Simplified - in real implementation, check context
    }
    
    func calculateConfidence(pattern: String, text: String, position: Int) -> Double {
        // Base confidence
        var confidence = 0.7
        
        // Increase confidence if pattern is a known typo
        for (pattern2, replacement, category) in typoPatterns where pattern2 == pattern {
            confidence += 0.2
        }
        
        // Decrease confidence if far from cursor position
        let distance = abs(position - 50)  // Simplified
        if distance > 100 {
            confidence -= 0.2
        }
        
        return min(max(confidence, 0.0), 1.0)
    }
}

// MARK: - Find/Replace View
struct FindReplaceView: View {
    @Binding var searchText: String
    @Binding var findResult: FindResult?
    @State private var isSearching = false
    @State private var matchIndex = 0
    @State private var allMatches: [NSRange] = []
    @State private var showingReplace = false
    @State private var replaceText: String = ""
    @Environment(\.dismiss) var dismiss
    
    var body: some View {
        VStack(spacing: 12) {
            // Search bar
            HStack {
                HStack {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(.secondary)
                    TextField("Find", text: $searchText)
                        .textFieldStyle(.plain)
                        .submitLabel(.find)
                    if !searchText.isEmpty {
                        Button("Clear") {
                            searchText = ""
                            findResult = nil
                            matchIndex = 0
                            allMatches = []
                        }
                    }
                }
                .padding(10)
                .background(Color.white.opacity(0.1))
                .clipShape(RoundedRectangle(cornerRadius: 8))
                
                Button(action: { isSearching.toggle() }) {
                    Image(systemName: isSearching ? "stop.fill" : "arrow.down.circle")
                }
            }
            
            // Results list
            if !allMatches.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(allMatches.indices, id: \.self) { index in
                            Button(action: { selectMatch(index) }) {
                                Text("\(index + 1)")
                                    .font(.system(size: 12, weight: .bold))
                                    .padding(6)
                                    .background(matchIndex == index ? Color.accent : Color.secondary.opacity(0.2))
                                    .clipShape(RoundedRectangle(cornerRadius: 4))
                            }
                        }
                    }
                }
            }
            
            // Found result info
            if let result = findResult {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Found " + (allMatches.count > 1 ? "\(allMatches.count) occurrences" : "1 occurrence") + " in document")
                    Text("Line \(result.lineNumber + 1)")
                    
                    HStack {
                        Button("Previous") { previousMatch() }
                        Button("Next") { nextMatch() }
                    }
                }
                .padding(8)
                .background(Color.secondary.opacity(0.1))
                .clipShape(RoundedRectangle(cornerRadius: 6))
            }
            
            // Replace panel (if searching)
            if showingReplace {
                ReplacePanelView(searchText: $searchText, replaceText: $replaceText, onReplace: replaceSelected, onReplaceAll: replaceAll, onCancel { dismiss() })
            }
        }
        .padding(16)
        .background(Color(.systemBackground).opacity(0.95))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .shadow(radius: 5)
        .onAppear { performInitialSearch() }
    }
    
    // MARK: - Search Actions
    
    func performInitialSearch() {
        guard !searchText.isEmpty else { return }
        searchInDocument(text: storedText)
    }
    
    func searchInDocument(text: String) {
        allMatches = findAllOccurrences(of: searchText, in: text)
        matchIndex = 0
        findResult = findNextMatch()
    }
    
    func selectMatch(_ index: Int) {
        guard index < allMatches.count else { return }
        matchIndex = index
        findResult = FindResult(range: allMatches[index], lineNumber: allMatches[index].line, text: extractText(at: allMatches[index]))
    }
    
    func nextMatch() {
        guard !allMatches.isEmpty else { return }
        matchIndex = (matchIndex + 1) % allMatches.count
        findResult = FindResult(range: allMatches[matchIndex], lineNumber: allMatches[matchIndex].line, text: extractText(at: allMatches[matchIndex]))
    }
    
    func previousMatch() {
        guard !allMatches.isEmpty else { return }
        matchIndex = (matchIndex - 1 + allMatches.count) % allMatches.count
        findResult = FindResult(range: allMatches[matchIndex], lineNumber: allMatches[matchIndex].line, text: extractText(at: allMatches[matchIndex]))
    }
    
    func replaceSelected() {
        // Apply the replacement
        if let result = findResult {
            // Insert replacement text at cursor position
            // This would integrate with the editor's text storage
            dismiss()
        }
    }
    
    func replaceAll() {
        // Replace all occurrences
        if !allMatches.isEmpty, !searchText.isEmpty {
            // Apply replacement to all occurrences
            dismiss()
        }
    }
}

// MARK: - Supporting Types

struct FindResult: Identifiable {
    let id = UUID()
    let range: NSRange
    let lineNumber: Int
    let text: String
}

enum TypoCategory: String, CaseIterable {
    case common = "Common typo"
    case capitalization = "Capitalization"
    case missingSpace = "Missing space"
    case extraSpace = "Extra space"
    case punctuation = "Punctuation"
}

// Note: Duplicate FindResult struct removed - there was a duplicate earlier in the file
