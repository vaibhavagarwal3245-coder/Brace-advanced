import Foundation
import UIKit
import WebKit

enum NativeLanguage {
    case c
    case cpp

    var label: String { self == .c ? "C" : "C++" }
    var driver: String { self == .c ? "clang" : "clang++" }
    var standardFlag: String { self == .c ? "-std=gnu17" : "-std=gnu++20" }
    var sourceExtensions: Set<String> { self == .c ? ["c"] : ["cc", "cpp", "cxx"] }
    var runtimeShimName: String { self == .c ? "__atharv_rt.c" : "__atharv_rt.cpp" }
}

struct CompileRequest {
    let language: NativeLanguage
    /// Relative path (inside the virtual work directory) -> file contents.
    let files: [String: String]
    /// The selected file. Toolchain/project.js decides which other sources belong to its program.
    let entry: String
    let optimization: String
    /// Project files that could not be loaded, with the reason.
    var skipped: [String: String] = [:]
    /// Installed packages, as planned for a C build and for a C++ build (nil when not needed or unavailable).
    var cPackages: PackagePlan?
    var cppPackages: PackagePlan?
    var packageError: String?
}

struct CompileResult {
    let ok: Bool
    let diagnostics: String
    let wasm: Data?
    /// "done", "project", "compile", "link", or the toolchain step that failed.
    var stage: String = "done"
    /// The project's translation units, and notes about files left out.
    var compiled: [String] = []
    var notes: [String] = []
    var reused = 0
    /// "standard" or "exceptions" for C++ builds (chosen by project.js), with the reason.
    var profile: String? = nil
    var profileReason: String? = nil
}

/// Serves files from <app bundle>/Toolchain through the atharv:// scheme (offline, read-only).
@MainActor
final class ToolchainSchemeHandler: NSObject, WKURLSchemeHandler {
    private let root: URL? = Bundle.main.resourceURL?.appendingPathComponent("Toolchain", isDirectory: true)
    private var active = Set<ObjectIdentifier>()   // main thread only
    private let chunkSize = 4 * 1024 * 1024

    func webView(_ webView: WKWebView, start urlSchemeTask: WKURLSchemeTask) {
        let id = ObjectIdentifier(urlSchemeTask as AnyObject)
        guard let url = urlSchemeTask.request.url, let root = root else {
            urlSchemeTask.didFailWithError(URLError(.badURL))
            return
        }
        let components = url.path.split(separator: "/").map(String.init)
        guard !components.isEmpty, !components.contains(".."), !components.contains(".") else {
            respond(status: 403, task: urlSchemeTask, url: url, body: Data("Forbidden".utf8), mime: "text/plain")
            return
        }
        let fileURL = components.reduce(root) { $0.appendingPathComponent($1) }
        guard let data = try? Data(contentsOf: fileURL, options: .alwaysMapped) else {
            respond(status: 404, task: urlSchemeTask, url: url, body: Data("Not found".utf8), mime: "text/plain")
            return
        }
        let headers = [
            "Content-Type": ToolchainSchemeHandler.mimeType(for: fileURL.pathExtension),
            "Content-Length": String(data.count),
            "Access-Control-Allow-Origin": "*",
            "Cache-Control": "no-store"
        ]
        guard let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: headers) else {
            urlSchemeTask.didFailWithError(URLError(.cannotParseResponse))
            return
        }
        active.insert(id)
        urlSchemeTask.didReceive(response)
        sendChunk(of: data, from: 0, task: urlSchemeTask, id: id)
    }

    func webView(_ webView: WKWebView, stop urlSchemeTask: WKURLSchemeTask) {
        active.remove(ObjectIdentifier(urlSchemeTask as AnyObject))
    }

    private func sendChunk(of data: Data, from offset: Int, task: WKURLSchemeTask, id: ObjectIdentifier) {
        guard active.contains(id) else { return }
        if offset >= data.count {
            active.remove(id)
            task.didFinish()
            return
        }
        let end = min(offset + chunkSize, data.count)
        task.didReceive(data.subdata(in: offset..<end))
        DispatchQueue.main.async { [weak self] in
            self?.sendChunk(of: data, from: end, task: task, id: id)
        }
    }

    private func respond(status: Int, task: WKURLSchemeTask, url: URL, body: Data, mime: String) {
        let headers = ["Content-Type": mime, "Content-Length": String(body.count)]
        if let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headers) {
            task.didReceive(response)
            task.didReceive(body)
            task.didFinish()
        } else {
            task.didFailWithError(URLError(.cannotParseResponse))
        }
    }

    static func mimeType(for pathExtension: String) -> String {
        switch pathExtension.lowercased() {
        case "js", "mjs": return "text/javascript; charset=utf-8"
        case "wasm": return "application/wasm"
        case "html", "htm": return "text/html; charset=utf-8"
        case "json": return "application/json"
        case "css": return "text/css; charset=utf-8"
        case "txt": return "text/plain; charset=utf-8"
        default: return "application/octet-stream"
        }
    }
}

@MainActor
private final class ToolchainMessageProxy: NSObject, WKScriptMessageHandler {
    weak var owner: ClangToolchain?
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any], let line = body["line"] as? String else { return }
        owner?.record(line)
    }
}

/// Offline Clang/LLD (WebAssembly) running in a hidden WKWebView. WebKit's web-content process
/// provides the JIT for the compiler itself; compiled user programs are run later by WAMR
/// (interpreter), so the app never needs a JIT entitlement.
@MainActor
final class ClangToolchain: NSObject, WKNavigationDelegate {
    static let shared = ClangToolchain()

    /// Progress lines from the toolchain host (optional).
    var onLog: ((String) -> Void)?

    private var webView: WKWebView?
    private let schemeHandler = ToolchainSchemeHandler()
    private let messageProxy = ToolchainMessageProxy()
    private var loadContinuation: CheckedContinuation<Void, Error>?
    private var idleWork: DispatchWorkItem?
    /// Progress and page errors for the current compile; shown only when the toolchain itself fails.
    private var trace: [String] = []
    private var processTerminated = false

    fileprivate func record(_ line: String) {
        trace.append(line)
        if trace.count > 40 { trace.removeFirst() }
        NSLog("[Brace toolchain] %@", line)
        onLog?(line)
    }

    /// Installed before host.js so that a script which fails to load or parse is still reported.
    private static let errorHook = """
    (function () {
      function send(text) {
        try { window.webkit.messageHandlers.atharv.postMessage({ type: 'log', line: text }); } catch (_) {}
      }
      window.addEventListener('error', function (e) {
        var where = (e.filename || (e.target && e.target.src) || '?') + ':' + (e.lineno || 0) + ':' + (e.colno || 0);
        send('page error: ' + (e.message || 'resource failed to load') + ' at ' + where
             + (e.error && e.error.stack ? '\\n' + e.error.stack : ''));
      }, true);
      window.addEventListener('unhandledrejection', function (e) {
        var r = e.reason;
        send('unhandled rejection: ' + String(r) + (r && r.stack ? '\\n' + r.stack : ''));
      });
    })();
    """

    /// Keeps the exception details that `localizedDescription` throws away.
    private static func describe(_ error: Error) -> String {
        let e = error as NSError
        var lines = ["\(e.domain) code \(e.code): \(e.localizedDescription)"]
        for key in ["WKJavaScriptExceptionMessage", "WKJavaScriptExceptionSourceURL",
                    "WKJavaScriptExceptionLineNumber", "WKJavaScriptExceptionColumnNumber"] {
            if let value = e.userInfo[key] { lines.append("\(key): \(value)") }
        }
        return lines.joined(separator: "\n")
    }

    private func failed(_ stage: String, _ detail: String) -> CompileResult {
        let log = trace.isEmpty ? "(none)" : trace.joined(separator: "\n")
        return CompileResult(ok: false, diagnostics: "\(detail)\nToolchain log:\n\(log)", wasm: nil, stage: stage)
    }

    /// True when host page and compiler resources are present in the app bundle.
    nonisolated static var isBundled: Bool {
        guard let root = Bundle.main.resourceURL?.appendingPathComponent("Toolchain", isDirectory: true) else { return false }
        let fm = FileManager.default
        return fm.fileExists(atPath: root.appendingPathComponent("host.html").path)
            && fm.fileExists(atPath: root.appendingPathComponent("clang/gen/bundle.js").path)
    }

    func compile(_ request: CompileRequest) async -> CompileResult {
        idleWork?.cancel()
        defer { scheduleIdleTeardown() }

        // Headers Brace provides; a header of the same name in the project wins (see project.js).
        var support: [String: String] = [:]
        // Display bridge and <termios.h> are always available.
        for name in ["brace_host.h", "termios.h"] {
            if let text = PackageStore.bundledText("runtime/" + name) { support[name] = text }
        }
        // <sqlite3.h> for C/C++ programs (see WasmRunner.c).
        support["sqlite3.h"] = ClangToolchain.sqliteHeader
        // Explicit target matches the YoWASP sysroot (wasm32-wasip1).
        // YoWASP ships the *no-exceptions* build of libc++ / libc++abi
        // (cxa_noexception.cpp.obj). Clang defaults to -fexceptions for C++,
        // which emits calls to __cxa_allocate_exception / __cxa_throw that
        // do not exist in that sysroot. -fno-exceptions is
        // therefore required for any C++ program that uses exceptions to link.
        // These are the standard profile's flags. Programs that use exceptions are built by project.js
        // with -fwasm-exceptions and the libraries in Toolchain/eh instead.
        // RTTI needs nothing extra: libc++abi already contains the type_info support.
        // 8 MiB program stack, memory capped at 512 MiB so a runaway program cannot exhaust the iPad.
        // The C++ runtime libs come last so wasm-ld resolves iostream/STL against the matching
        // no-exceptions ABI objects in the YoWASP sysroot (ordering matters for static archives).
        let flags: [String: Any] = [
            "target": "--target=wasm32-wasip1",
            "optimization": request.optimization,
            "c": ["driver": NativeLanguage.c.driver, "std": NativeLanguage.c.standardFlag,
                  "extra": [String](), "libs": [String]()] as [String: Any],
            "cpp": ["driver": NativeLanguage.cpp.driver, "std": NativeLanguage.cpp.standardFlag,
                    "extra": ["-frtti", "-fno-exceptions"], "libs": ["-lc++", "-lc++abi"]] as [String: Any],
            "link": ["-lwasi-emulated-signal", "-Wl,-z,stack-size=8388608",
                     "-Wl,--max-memory=536870912", "-Wl,--initial-memory=33554432"]
        ]
        var packages: [String: Any] = [:]
        for (key, plan) in [("c", request.cPackages), ("cpp", request.cppPackages)] {
            if let plan = plan {
                packages[key] = ["files": plan.files, "sources": plan.sources, "args": plan.args] as [String: Any]
            }
        }
        var project: [String: Any] = [
            "entry": request.entry, "files": request.files, "skipped": request.skipped,
            "support": support, "shim": ClangToolchain.runtimeShim,
            "shimNames": ["c": NativeLanguage.c.runtimeShimName, "cpp": NativeLanguage.cpp.runtimeShimName],
            "flags": flags, "packages": packages
        ]
        if let message = request.packageError { project["packageError"] = message }
        let payload: [String: Any] = ["project": project, "output": "work/out.wasm"]

        trace = []
        processTerminated = false
        var stage = "load-host-page"
        do {
            let view = try await ensureWebView()
            stage = "check-host-script"
            // WebKit can report the page as loaded before the module script (host.js) has run,
            // so wait for the function to exist instead of assuming it does.
            let waitForHost = """
            const deadline = Date.now() + 10000;
            while (typeof window.atharvCompile !== 'function' && Date.now() < deadline) {
              await new Promise((resolve) => setTimeout(resolve, 10));
            }
            return typeof window.atharvCompile;
            """
            let kind = try await view.callAsyncJavaScript(waitForHost,
                                                         arguments: [:], in: nil, contentWorld: .page) as? String
            guard kind == "function" else {
                let result = failed(stage, "host.js did not load (window.atharvCompile is \(kind ?? "unknown")).")
                teardown()
                return result
            }
            stage = "run-compiler"
            let watchdog = Task { [weak self] in
                try? await Task.sleep(nanoseconds: 300_000_000_000)
                if !Task.isCancelled {
                    self?.record("watchdog: no result after 300 s")
                    self?.teardown()
                }
            }
            defer { watchdog.cancel() }
            let script = """
            try {
              return await window.atharvCompile(request);
            } catch (e) {
              return { ok: false, stage: 'bridge', diagnostics: String(e) + '\\n' + ((e && e.stack) || '') };
            }
            """
            let raw = try await view.callAsyncJavaScript(script, arguments: ["request": payload],
                                                         in: nil, contentWorld: .page)
            guard let dict = raw as? [String: Any] else {
                return failed("bridge", "The toolchain returned an unexpected result: \(String(describing: raw))")
            }
            let ok = (dict["ok"] as? Bool) ?? false
            let diagnostics = (dict["diagnostics"] as? String) ?? ""
            let reported = (dict["stage"] as? String) ?? "unknown"
            let compiled = (dict["compiled"] as? [String]) ?? []
            let notes = (dict["notes"] as? [String]) ?? []
            let reused = (dict["reused"] as? Int) ?? 0
            let profile = dict["profile"] as? String
            let profileReason = dict["reason"] as? String
            if ok {
                if let base64 = dict["wasm"] as? String, let data = Data(base64Encoded: base64), !data.isEmpty {
                    return CompileResult(ok: true, diagnostics: diagnostics, wasm: data,
                                         compiled: compiled, notes: notes, reused: reused,
                                         profile: profile, profileReason: profileReason)
                }
                return failed("decode-output", "The compiled module could not be decoded.")
            }
            // Errors in the user's program: show clang's diagnostics alone.
            if reported == "project" || reported == "compile" || reported == "link" {
                return CompileResult(ok: false, diagnostics: diagnostics, wasm: nil, stage: reported,
                                     compiled: compiled, notes: notes, reused: reused,
                                         profile: profile, profileReason: profileReason)
            }
            return failed(reported, diagnostics)
        } catch {
            var detail = ClangToolchain.describe(error)
            if processTerminated {
                detail += "\niOS ended the web content process. Memory pressure is a common reason, but this does not prove it."
            }
            let result = failed(stage, detail)
            teardown()
            return result
        }
    }

    // MARK: - Web view lifecycle

    private func ensureWebView() async throws -> WKWebView {
        if let existing = webView { return existing }
        let configuration = WKWebViewConfiguration()
        configuration.setURLSchemeHandler(schemeHandler, forURLScheme: "atharv")
        messageProxy.owner = self
        configuration.userContentController.add(messageProxy, name: "atharv")
        configuration.userContentController.addUserScript(
            WKUserScript(source: ClangToolchain.errorHook, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        let view = WKWebView(frame: CGRect(x: 0, y: 0, width: 2, height: 2), configuration: configuration)
        view.navigationDelegate = self
        view.alpha = 0.01
        view.isUserInteractionEnabled = false
        attachToWindow(view)
        webView = view

        guard let hostURL = URL(string: "atharv://toolchain/host.html") else { throw URLError(.badURL) }
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            loadContinuation = continuation
            view.load(URLRequest(url: hostURL))
        }
        return view
    }

    private func attachToWindow(_ view: WKWebView) {
        let windows = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
        if let window = windows.first(where: { $0.isKeyWindow }) ?? windows.first {
            window.addSubview(view)
        }
    }

    func teardown() {
        idleWork?.cancel()
        webView?.stopLoading()
        webView?.removeFromSuperview()
        webView?.configuration.userContentController.removeAllScriptMessageHandlers()
        webView = nil
        if let continuation = loadContinuation {
            loadContinuation = nil
            continuation.resume(throwing: URLError(.cancelled))
        }
    }

    /// Frees the compiler's memory (hundreds of MB) when it has been idle for a while.
    private func scheduleIdleTeardown() {
        idleWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.teardown() }
        idleWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 120, execute: work)
    }

    // MARK: - WKNavigationDelegate

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        loadContinuation?.resume()
        loadContinuation = nil
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        loadContinuation?.resume(throwing: error)
        loadContinuation = nil
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        loadContinuation?.resume(throwing: error)
        loadContinuation = nil
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        processTerminated = true
        record("web content process terminated")
        teardown()
    }

    // MARK: - Runtime shim

    /// Compiled into every program so prompts appear before blocking reads: stdout is unbuffered
    /// (a pipe is otherwise fully buffered, which would hide `printf("Name? ")` until exit).
    /// Written as valid C and C++ so the same text works for both drivers.
    static let runtimeShim = """
    #include <stdio.h>
    #ifdef __cplusplus
    extern "C" {
    #endif
    __attribute__((constructor)) static void atharv_console_init(void) {
        setvbuf(stdout, NULL, _IONBF, 0);
    }
    #ifdef __cplusplus
    }
    #endif
    """

    // MARK: - SQL connector header

    /// `#include <sqlite3.h>` for C and C++ programs. The functions call the app's own SQLite engine
    /// through WAMR host imports ("kodex_sql", implemented in WasmRunner.c). Raw string: the C text
    /// contains backslashes. scripts/test_wamr_linux.sh extracts this exact text between the markers.
    // BEGIN-SQLITE3-HEADER
    static let sqliteHeader = #"""
#ifndef KODEX_SQLITE3_H
#define KODEX_SQLITE3_H
/* <sqlite3.h> for Brace. Same function names and result codes as SQLite, backed by the app's own
   SQLite engine. Databases are ordinary files in your project folder, so Python's sqlite3 module
   opens the very same file (default name: ATHARV.sqlite). Blob columns are not supported. */
#include <stdlib.h>
#ifdef __cplusplus
extern "C" {
#endif

typedef struct sqlite3 sqlite3;
typedef struct sqlite3_stmt sqlite3_stmt;
typedef long long sqlite3_int64;
typedef long long sqlite_int64;

#define SQLITE_OK 0
#define SQLITE_ERROR 1
#define SQLITE_BUSY 5
#define SQLITE_NOMEM 7
#define SQLITE_ABORT 4
#define SQLITE_MISUSE 21
#define SQLITE_ROW 100
#define SQLITE_DONE 101
#define SQLITE_INTEGER 1
#define SQLITE_FLOAT 2
#define SQLITE_TEXT 3
#define SQLITE_BLOB 4
#define SQLITE_NULL 5
#define SQLITE_OPEN_READONLY 0x01
#define SQLITE_OPEN_READWRITE 0x02
#define SQLITE_OPEN_CREATE 0x04
#define SQLITE_STATIC ((void (*)(void *))0)
#define SQLITE_TRANSIENT ((void (*)(void *))-1)

#define KODEX_SQL_IMPORT(n) __attribute__((__import_module__("kodex_sql"), __import_name__(n)))
KODEX_SQL_IMPORT("open") int __kodex_sql_open(const char *name);
KODEX_SQL_IMPORT("close") int __kodex_sql_close(int db);
KODEX_SQL_IMPORT("prepare") int __kodex_sql_prepare(int db, const char *sql, int *stmt, int *used);
KODEX_SQL_IMPORT("step") int __kodex_sql_step(int stmt);
KODEX_SQL_IMPORT("reset") int __kodex_sql_reset(int stmt);
KODEX_SQL_IMPORT("finalize") int __kodex_sql_finalize(int stmt);
KODEX_SQL_IMPORT("clear_bindings") int __kodex_sql_clear_bindings(int stmt);
KODEX_SQL_IMPORT("column_count") int __kodex_sql_column_count(int stmt);
KODEX_SQL_IMPORT("column_type") int __kodex_sql_column_type(int stmt, int col);
KODEX_SQL_IMPORT("column_int") int __kodex_sql_column_int(int stmt, int col);
KODEX_SQL_IMPORT("column_int64") long long __kodex_sql_column_int64(int stmt, int col);
KODEX_SQL_IMPORT("column_double") double __kodex_sql_column_double(int stmt, int col);
KODEX_SQL_IMPORT("column_bytes") int __kodex_sql_column_bytes(int stmt, int col);
KODEX_SQL_IMPORT("column_text") int __kodex_sql_column_text(int stmt, int col, char *buf, int cap);
KODEX_SQL_IMPORT("column_name") int __kodex_sql_column_name(int stmt, int col, char *buf, int cap);
KODEX_SQL_IMPORT("bind_int64") int __kodex_sql_bind_int64(int stmt, int idx, long long v);
KODEX_SQL_IMPORT("bind_double") int __kodex_sql_bind_double(int stmt, int idx, double v);
KODEX_SQL_IMPORT("bind_null") int __kodex_sql_bind_null(int stmt, int idx);
KODEX_SQL_IMPORT("bind_text") int __kodex_sql_bind_text(int stmt, int idx, const char *text, int len);
KODEX_SQL_IMPORT("bind_parameter_count") int __kodex_sql_bind_parameter_count(int stmt);
KODEX_SQL_IMPORT("errmsg") int __kodex_sql_errmsg(int db, char *buf, int cap);
KODEX_SQL_IMPORT("errcode") int __kodex_sql_errcode(int db);
KODEX_SQL_IMPORT("changes") int __kodex_sql_changes(int db);
KODEX_SQL_IMPORT("last_insert_rowid") long long __kodex_sql_last_insert_rowid(int db);

#define KODEX_DB(db) ((int)(long)(db))
#define KODEX_ST(st) ((int)(long)(st))

static inline int sqlite3_open(const char *filename, sqlite3 **db) {
    int h = __kodex_sql_open(filename ? filename : "");
    if (h < 0) { *db = 0; return SQLITE_ERROR; }
    *db = (sqlite3 *)(long)h;
    return SQLITE_OK;
}
static inline int sqlite3_open_v2(const char *filename, sqlite3 **db, int flags, const char *vfs) {
    (void)flags; (void)vfs;
    return sqlite3_open(filename, db);
}
static inline int sqlite3_close(sqlite3 *db) { return __kodex_sql_close(KODEX_DB(db)); }
static inline int sqlite3_close_v2(sqlite3 *db) { return __kodex_sql_close(KODEX_DB(db)); }
static inline int sqlite3_busy_timeout(sqlite3 *db, int ms) { (void)db; (void)ms; return SQLITE_OK; }
static inline const char *sqlite3_libversion(void) { return "SQLite (Kodex host)"; }
static inline void sqlite3_free(void *p) { free(p); }

static inline const char *sqlite3_errmsg(sqlite3 *db) {
    static char buf[512];
    __kodex_sql_errmsg(KODEX_DB(db), buf, (int)sizeof buf);
    return buf;
}
static inline int sqlite3_errcode(sqlite3 *db) { return __kodex_sql_errcode(KODEX_DB(db)); }
static inline int sqlite3_changes(sqlite3 *db) { return __kodex_sql_changes(KODEX_DB(db)); }
static inline sqlite3_int64 sqlite3_last_insert_rowid(sqlite3 *db) { return __kodex_sql_last_insert_rowid(KODEX_DB(db)); }

static inline int sqlite3_prepare_v2(sqlite3 *db, const char *sql, int nbyte, sqlite3_stmt **out, const char **tail) {
    int st = 0, used = 0;
    char *copy = 0;
    const char *src = sql;
    if (nbyte >= 0) {
        copy = (char *)malloc((size_t)nbyte + 1);
        if (!copy) { *out = 0; return SQLITE_NOMEM; }
        for (int i = 0; i < nbyte; i++) copy[i] = sql[i];
        copy[nbyte] = 0;
        src = copy;
    }
    int rc = __kodex_sql_prepare(KODEX_DB(db), src, &st, &used);
    if (copy) free(copy);
    *out = (sqlite3_stmt *)(long)st;
    if (tail) *tail = sql + used;
    return rc;
}
static inline int sqlite3_prepare(sqlite3 *db, const char *sql, int nbyte, sqlite3_stmt **out, const char **tail) {
    return sqlite3_prepare_v2(db, sql, nbyte, out, tail);
}
static inline int sqlite3_step(sqlite3_stmt *st) { return __kodex_sql_step(KODEX_ST(st)); }
static inline int sqlite3_reset(sqlite3_stmt *st) { return __kodex_sql_reset(KODEX_ST(st)); }
static inline int sqlite3_finalize(sqlite3_stmt *st) { return __kodex_sql_finalize(KODEX_ST(st)); }
static inline int sqlite3_clear_bindings(sqlite3_stmt *st) { return __kodex_sql_clear_bindings(KODEX_ST(st)); }

static inline int sqlite3_bind_int(sqlite3_stmt *st, int i, int v) { return __kodex_sql_bind_int64(KODEX_ST(st), i, (long long)v); }
static inline int sqlite3_bind_int64(sqlite3_stmt *st, int i, sqlite3_int64 v) { return __kodex_sql_bind_int64(KODEX_ST(st), i, v); }
static inline int sqlite3_bind_double(sqlite3_stmt *st, int i, double v) { return __kodex_sql_bind_double(KODEX_ST(st), i, v); }
static inline int sqlite3_bind_null(sqlite3_stmt *st, int i) { return __kodex_sql_bind_null(KODEX_ST(st), i); }
static inline int sqlite3_bind_parameter_count(sqlite3_stmt *st) { return __kodex_sql_bind_parameter_count(KODEX_ST(st)); }
static inline int sqlite3_bind_text(sqlite3_stmt *st, int i, const char *text, int n, void (*destructor)(void *)) {
    if (!text) return __kodex_sql_bind_null(KODEX_ST(st), i);
    if (n < 0) { n = 0; while (text[n]) n++; }
    int rc = __kodex_sql_bind_text(KODEX_ST(st), i, text, n);
    if (destructor && destructor != SQLITE_TRANSIENT) destructor((void *)text);
    return rc;
}

static inline int sqlite3_column_count(sqlite3_stmt *st) { return __kodex_sql_column_count(KODEX_ST(st)); }
static inline int sqlite3_data_count(sqlite3_stmt *st) { return __kodex_sql_column_count(KODEX_ST(st)); }
static inline int sqlite3_column_type(sqlite3_stmt *st, int c) { return __kodex_sql_column_type(KODEX_ST(st), c); }
static inline int sqlite3_column_int(sqlite3_stmt *st, int c) { return __kodex_sql_column_int(KODEX_ST(st), c); }
static inline sqlite3_int64 sqlite3_column_int64(sqlite3_stmt *st, int c) { return __kodex_sql_column_int64(KODEX_ST(st), c); }
static inline double sqlite3_column_double(sqlite3_stmt *st, int c) { return __kodex_sql_column_double(KODEX_ST(st), c); }
static inline int sqlite3_column_bytes(sqlite3_stmt *st, int c) { return __kodex_sql_column_bytes(KODEX_ST(st), c); }
/* Text pointers stay valid until 16 further text/name calls, like SQLite's "until next step". */
static inline const unsigned char *sqlite3_column_text(sqlite3_stmt *st, int c) {
    static char *ring[16];
    static int next;
    if (__kodex_sql_column_type(KODEX_ST(st), c) == SQLITE_NULL) return 0;
    int n = __kodex_sql_column_bytes(KODEX_ST(st), c);
    char *buf = (char *)realloc(ring[next], (size_t)n + 1);
    if (!buf) return 0;
    ring[next] = buf;
    next = (next + 1) & 15;
    __kodex_sql_column_text(KODEX_ST(st), c, buf, n + 1);
    return (const unsigned char *)buf;
}
static inline const char *sqlite3_column_name(sqlite3_stmt *st, int c) {
    static char *ring[16];
    static int next;
    char tiny[2];
    int n = __kodex_sql_column_name(KODEX_ST(st), c, tiny, 1);
    char *buf = (char *)realloc(ring[next], (size_t)n + 1);
    if (!buf) return 0;
    ring[next] = buf;
    next = (next + 1) & 15;
    __kodex_sql_column_name(KODEX_ST(st), c, buf, n + 1);
    return buf;
}

static inline char *__kodex_sql_dup(const char *s) {
    if (!s) return 0;
    size_t n = 0;
    while (s[n]) n++;
    char *d = (char *)malloc(n + 1);
    if (!d) return 0;
    for (size_t i = 0; i <= n; i++) d[i] = s[i];
    return d;
}

/* Runs every statement in `sql`; `cb` is called per result row (return non-zero to abort). */
static inline int sqlite3_exec(sqlite3 *db, const char *sql, int (*cb)(void *, int, char **, char **), void *arg, char **errmsg) {
    const char *cur = sql;
    if (errmsg) *errmsg = 0;
    while (cur && *cur) {
        sqlite3_stmt *st = 0;
        const char *tail = 0;
        int rc = sqlite3_prepare_v2(db, cur, -1, &st, &tail);
        if (rc != SQLITE_OK) {
            if (errmsg) *errmsg = __kodex_sql_dup(sqlite3_errmsg(db));
            return rc;
        }
        if (st) {
            int n = sqlite3_column_count(st);
            while ((rc = sqlite3_step(st)) == SQLITE_ROW) {
                if (!cb) continue;
                char **vals = (char **)malloc(sizeof(char *) * (size_t)(n ? n : 1));
                char **names = (char **)malloc(sizeof(char *) * (size_t)(n ? n : 1));
                for (int i = 0; i < n; i++) {
                    vals[i] = __kodex_sql_dup((const char *)sqlite3_column_text(st, i));
                    names[i] = __kodex_sql_dup(sqlite3_column_name(st, i));
                }
                int stop = cb(arg, n, vals, names);
                for (int i = 0; i < n; i++) { free(vals[i]); free(names[i]); }
                free(vals);
                free(names);
                if (stop) { sqlite3_finalize(st); return SQLITE_ABORT; }
            }
            if (rc != SQLITE_DONE) {
                if (errmsg) *errmsg = __kodex_sql_dup(sqlite3_errmsg(db));
                sqlite3_finalize(st);
                return rc;
            }
            sqlite3_finalize(st);
        }
        cur = tail;
    }
    return SQLITE_OK;
}

#ifdef __cplusplus
}
#endif
#endif
"""#
    // END-SQLITE3-HEADER
}
