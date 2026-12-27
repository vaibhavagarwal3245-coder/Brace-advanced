# Phase 6 — Editor and project workspace

## Goals

1. Make nested project folders browsable and usable.
2. Improve C/C++ editor readability and layout.
3. Replace regex-based colour matching with parser-backed syntax highlighting for every supported language, not only C/C++.
4. Add regression tests for folder navigation, editor selection/caret stability, and language tokenization.

## Implementation notes

- The project explorer must navigate recursively inside the selected project root. It must never allow navigation outside that root.
- File creation and folder creation should occur in the currently browsed directory.
- The compiler must continue receiving the project root even when the selected source file is nested.
- The current `CodeEditorView` uses hand-written regular expressions. This is not a real parser and can miscolour identifiers, comments, strings, raw strings, macros, and nested syntax.
- The target is parser-backed tokenization for every supported language using language-specific Tree-sitter grammars and upstream highlight queries. Highlighting must preserve UTF-16 text ranges, caret position, selection, and scroll position.
- Do not claim parser-backed highlighting until the parser and its grammar/query assets are bundled offline and exercised by tests on iPad.

## Work started on this branch

- Added current-directory state and safe folder navigation to `ProjectStore`.
- Changed the explorer row action so folders open instead of being passed to the text-file opener.
- Changed new-file and new-folder creation to target the currently browsed folder.
- Added a parent-folder control and current-folder path display.
- Increased the editor font size for improved C/C++ readability.
- Updated the shared graphics canvas to stay centered at a stable fixed position as the viewport changes.
- Changed touch dispatch to send one SDL mouse event sequence per finger interaction, avoiding duplicate finger+mouse activation for apps that handle both input APIs.
- Removed automatic hidden-input focus when switching to terminal mode; the on-screen keyboard now opens only after the user taps the Keyboard control.
- Added regression assertions for single-dispatch touch input and no automatic keyboard focus on terminal display.

## Still required before Phase 6 is complete

- [x] Add Runestone editor framework through Swift Package Manager.
- [x] Add official Tree-sitter C and C++ grammars with their upstream highlight queries.
- [x] Add Tree-sitter grammars and Runestone highlight-query integrations for Python, Java, Swift, Lua, SQL, JavaScript, TypeScript, HTML, CSS, and JSON.
- [x] Route the listed file extensions to their matching grammar; keep .sql editable while retaining SQL execution on Run.
- [ ] Add more grammars for other supported and future languages through the same extension-to-language registry.
- [x] Route .c/.h files to the C grammar and .cpp/.cc/.cxx/.hpp/.hh/.hxx files to the C++ grammar.
- [x] Bundle the parser and query resources into the app through the package build.
- [ ] Retain and verify a safe fallback for file types without a bundled grammar.
- [ ] Verify package resolution and IPA compilation in GitHub Actions.
- [ ] Manually test parser highlighting and editing behaviour on iPad.

- Add tests for nested folder navigation, folder creation, nested file open/save/rename/delete, and project-root containment.
- Add grammar-selection and highlighting tests for C/C++, Python, Java, Swift, Lua, SQL, JavaScript, TypeScript/TSX, HTML, CSS, and JSON, including comments, strings, literals, operators, and malformed/incomplete source while typing.
- Verify that project-wide C/C++ compilation still works for files nested at arbitrary depth.
- Build the IPA and manually test on iPad.


## SQL result-table presentation

- [x] Replace the minimal pipe-separated SQL result display with a full bordered grid using box-drawing characters.
- [x] Draw outer borders, vertical cell boundaries, header separators, and row separators; preserve monospaced alignment and existing output colours.
- [ ] Verify table rendering on the iPad at narrow and wide terminal sizes, including long values, NULLs, and empty result sets.
