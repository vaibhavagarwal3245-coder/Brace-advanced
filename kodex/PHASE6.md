# Phase 6 — Editor and project workspace

## Goals

1. Make nested project folders browsable and usable.
2. Improve C/C++ editor readability and layout.
3. Replace regex-based colour matching with parser-backed syntax highlighting.
4. Add regression tests for folder navigation, editor selection/caret stability, and language tokenization.

## Implementation notes

- The project explorer must navigate recursively inside the selected project root. It must never allow navigation outside that root.
- File creation and folder creation should occur in the currently browsed directory.
- The compiler must continue receiving the project root even when the selected source file is nested.
- The current `CodeEditorView` uses hand-written regular expressions. This is not a real parser and can miscolour identifiers, comments, strings, raw strings, macros, and nested syntax.
- The target for C/C++ is parser-backed tokenization (Tree-sitter C and C++ grammars, or Clang lexer/token output where it provides better compatibility). Highlighting must preserve UTF-16 text ranges, caret position, selection, and scroll position.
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
- [x] Route .c/.h files to the C grammar and .cpp/.cc/.cxx/.hpp/.hh/.hxx files to the C++ grammar.
- [x] Bundle the parser and query resources into the app through the package build.
- [x] Keep the previous editor as fallback for non-C/C++ languages.
- [ ] Verify package resolution and IPA compilation in GitHub Actions.
- [ ] Manually test parser highlighting and editing behaviour on iPad.

- Add tests for nested folder navigation, folder creation, nested file open/save/rename/delete, and project-root containment.
- Add tests for C/C++ strings, raw strings, comments, preprocessor directives, templates, concepts, operators, and malformed/incomplete source while typing.
- Verify that project-wide C/C++ compilation still works for files nested at arbitrary depth.
- Build the IPA and manually test on iPad.
