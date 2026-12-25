import Foundation
import SwiftUI
import WebKit

/// The one graphical surface shared by C, C++ and Python (Toolchain/display.html).
final class BraceDisplayModel: NSObject, ObservableObject, WKScriptMessageHandler {
    static let shared = BraceDisplayModel()

    @Published var isPresented = false
    @Published private(set) var isRunning = false
    private(set) var stop: () -> Void = {}

    private var input: InputPipe?
    private let lock = NSLock()
    private var terminal = false                 // guarded by lock
    private var frame: (Data, Int, Int)?         // latest unsent frame, guarded by lock
    private var frameScheduled = false           // guarded by lock
    private var ready = false
    private var queued: [(String, [String: Any])] = []

    private override init() {
        super.init()
        var display = BraceDisplay()
        display.open = { _, w, h, title in
            let name = title.map { String(cString: $0) } ?? ""
            BraceDisplayModel.shared.post("braceOpen(w, h, title)", ["w": Int(w), "h": Int(h), "title": name])
        }
        display.frame = { _, pixels, w, h in
            guard let pixels = pixels else { return }
            BraceDisplayModel.shared.submit(Data(bytes: pixels, count: Int(w) * Int(h) * 4), Int(w), Int(h))
        }
        display.commands = { _, json in
            guard let json = json else { return }
            BraceDisplayModel.shared.post("braceCommands(json)", ["json": String(cString: json)])
        }
        display.term_raw = { _, raw in BraceDisplayModel.shared.setRaw(raw != 0) }
        brace_host_set_display(&display)
    }

    @MainActor lazy var webView: WKWebView = {
        let configuration = WKWebViewConfiguration()
        configuration.setURLSchemeHandler(ToolchainSchemeHandler(), forURLScheme: "atharv")
        configuration.userContentController.add(self, name: "brace")
        let view = WKWebView(frame: .zero, configuration: configuration)
        if let url = URL(string: "atharv://toolchain/display.html") { view.load(URLRequest(url: url)) }
        return view
    }()

    @MainActor func begin(input: InputPipe?, console: ConsoleModel, stop: @escaping () -> Void) {
        self.input = input
        self.stop = stop
        isRunning = true
        lock.lock(); terminal = false; frame = nil; lock.unlock()
        post("braceReset()", [:])
    }

    @MainActor func end() { isRunning = false; input = nil }

    /// Any thread. Once a program uses raw mode, its output goes to the ANSI terminal until it exits.
    func takeTerminalOutput(_ text: String) -> Bool {
        lock.lock(); let active = terminal; lock.unlock()
        if active { post("braceTerminal(text)", ["text": text]) }
        return active
    }

    private func setRaw(_ raw: Bool) {
        lock.lock()
        let first = raw && !terminal
        if raw { terminal = true }
        lock.unlock()
        if first { post("braceShowTerminal()", [:]) }
        post("braceRaw(raw)", ["raw": raw])
    }

    /// Keeps only the newest frame and sends at most about 30 per second.
    private func submit(_ data: Data, _ w: Int, _ h: Int) {
        lock.lock()
        frame = (data, w, h)
        let schedule = !frameScheduled
        frameScheduled = true
        lock.unlock()
        guard schedule else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.033) {
            self.lock.lock()
            let next = self.frame
            self.frame = nil
            self.frameScheduled = false
            self.lock.unlock()
            if let (data, w, h) = next { self.post("braceFrame(data, w, h)", ["data": data.base64EncodedString(), "w": w, "h": h]) }
        }
    }

    private func post(_ script: String, _ arguments: [String: Any]) {
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                if script.hasPrefix("braceOpen") || script.hasPrefix("braceCommands") || script.hasPrefix("braceShowTerminal") {
                    self.isPresented = true
                }
                _ = self.webView
                if self.ready { self.send(script, arguments) } else { self.queued.append((script, arguments)) }
            }
        }
    }

    @MainActor private func send(_ script: String, _ arguments: [String: Any]) {
        webView.callAsyncJavaScript(script, arguments: arguments, in: nil, in: .page, completionHandler: nil)
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any], let kind = body["k"] as? String else { return }
        MainActor.assumeIsolated {
            if kind == "ready" {
                ready = true
                for (script, arguments) in queued { send(script, arguments) }
                queued = []
            } else if kind == "stdin", let text = body["data"] as? String {
                input?.send(text)
            } else if kind == "event", isRunning {
                func number(_ key: String) -> Int32 { Int32((body[key] as? NSNumber)?.intValue ?? 0) }
                brace_host_push_event(number("type"), number("code"), number("x"), number("y"), number("mod"), body["text"] as? String ?? "")
            }
        }
    }
}

struct BraceDisplayView: View {
    @ObservedObject var model = BraceDisplayModel.shared

    var body: some View {
        NavigationStack {
            WebViewHost(view: model.webView)
                .navigationTitle("Display")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Hide") { model.isPresented = false } }
                    ToolbarItem(placement: .primaryAction) {
                        if model.isRunning { Button("Stop", role: .destructive) { model.stop() } }
                    }
                }
        }
    }

    private struct WebViewHost: UIViewRepresentable {
        let view: WKWebView
        func makeUIView(context: Context) -> WKWebView { view }
        func updateUIView(_ uiView: WKWebView, context: Context) {}
    }
}
