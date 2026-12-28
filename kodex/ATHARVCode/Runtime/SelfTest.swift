import Foundation
import UIKit

/// Executes real programs through the same engines as the Run button and records pass/fail.
/// Triggered by the launch argument `-ATHARVSelfTest` (used by CI on the iOS Simulator).
/// Results are written to Documents/ATHARV-selftest.json. Nothing here fakes output: each test
/// compiles/runs source code and checks what the program actually printed.
@MainActor
enum SelfTest {
    struct Case {
        let name: String
        let file: String
        let source: String
        var extraFiles: [String: String] = [:]
        var stdin: [String] = []
        var mustContain: [String] = []
        var mustNotContain: [String] = []
        var expectExit: Int32? = 0
        /// Seconds to wait after `stopMarker` appears in the output before pressing Stop.
        var stopAfter: TimeInterval? = nil
        var stopMarker: String = "$ Run"
    }

    static var isRequested: Bool {
        ProcessInfo.processInfo.arguments.contains("-ATHARVSelfTest")
    }

    static func runAndExit() async {
        // Give SwiftUI a moment to create the window the hidden compiler web view attaches to.
        try? await Task.sleep(nanoseconds: 2_000_000_000)
        let started = Date()
        let service = ExecutionService()
        let console = ConsoleModel(initial: "")
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("ATHARVSelfTest-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)

        var results: [[String: Any]] = []
        for testCase in cases() {
            let began = Date()
            writeProgress("RUN \(testCase.name)")
            let outcome = await run(testCase, service: service, console: console, root: root)
            results.append([
                "name": testCase.name,
                "passed": outcome.passed,
                "detail": outcome.detail,
                "seconds": (Date().timeIntervalSince(began) * 100).rounded() / 100,
            ])
            writeProgress("\(outcome.passed ? "PASS" : "FAIL") \(testCase.name)")
        }
        let failed = results.filter { ($0["passed"] as? Bool) != true }.count
        let report: [String: Any] = [
            "finished": true,
            "passed": results.count - failed,
            "failed": failed,
            "seconds": Date().timeIntervalSince(started),
            "device": UIDevice.current.model,
            "systemVersion": UIDevice.current.systemVersion,
            "pythonVersion": PythonRuntime.shared.versionString,
            "toolchainBundled": ClangToolchain.isBundled,
            "results": results,
        ]
        if let data = try? JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys]) {
            try? data.write(to: documents().appendingPathComponent("ATHARV-selftest.json"), options: .atomic)
        }
        exit(failed == 0 ? 0 : 1)
    }

    private static func documents() -> URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    private static func writeProgress(_ line: String) {
        let url = documents().appendingPathComponent("ATHARV-selftest-progress.txt")
        let existing = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
        try? (existing + line + "\n").write(to: url, atomically: true, encoding: .utf8)
    }

    private static func run(_ testCase: Case, service: ExecutionService, console: ConsoleModel,
                            root: URL) async -> (passed: Bool, detail: String) {
        let project = root.appendingPathComponent(testCase.name, isDirectory: true)
        let fm = FileManager.default
        try? fm.createDirectory(at: project, withIntermediateDirectories: true)
        var all = testCase.extraFiles
        all[testCase.file] = testCase.source
        for (path, text) in all {
            let url = project.appendingPathComponent(path)
            try? fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? text.write(to: url, atomically: true, encoding: .utf8)
        }
        _ = console.takeCapture()
        let file = project.appendingPathComponent(testCase.file)

        var stopTask: Task<Void, Never>?
        if let delay = testCase.stopAfter {
            stopTask = Task { @MainActor in
                // Wait until the program has really started (after compilation for C/C++).
                var waited = 0.0
                while !Task.isCancelled && !console.captureSnapshot().contains(testCase.stopMarker) && waited < 200 {
                    try? await Task.sleep(nanoseconds: 200_000_000)
                    waited += 0.2
                }
                guard !Task.isCancelled else { return }
                try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
                guard !Task.isCancelled else { return }
                service.stop()
            }
        }
        let watchdog = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 240_000_000_000)
            if !Task.isCancelled { service.stop() }
        }
        let code = await service.execute(file: file, projectURL: project, console: console,
                                         inputLines: testCase.stdin)
        watchdog.cancel()
        stopTask?.cancel()
        // Give cooperative cancellation a moment so a late stop() cannot touch the next test.
        try? await Task.sleep(nanoseconds: 50_000_000)
        let output = console.takeCapture()

        var problems: [String] = []
        if let expected = testCase.expectExit, expected != code { problems.append("exit code \(code), expected \(expected)") }
        for needle in testCase.mustContain where !output.contains(needle) { problems.append("missing «\(needle)»") }
        for needle in testCase.mustNotContain where output.contains(needle) { problems.append("unexpected «\(needle)»") }
        if problems.isEmpty { return (true, "ok") }
        return (false, problems.joined(separator: "; ") + "\n--- output ---\n" + String(output.suffix(1500)))
    }

    // MARK: - Test programs

    private static func cases() -> [Case] {
        var list: [Case] = []

        // ---------------- Python ----------------
        list.append(Case(name: "py-hello", file: "main.py", source: "print('hello from python', 1 + 2)\n",
                         mustContain: ["hello from python 3"]))
        list.append(Case(name: "py-input", file: "main.py",
                         source: "name = input('Name? ')\nprint('Hi,', name)\nn = int(input())\nprint(n * 2)\n",
                         stdin: ["Ada", "21"], mustContain: ["Name? ", "Hi, Ada", "42"]))
        list.append(Case(name: "py-stdlib", file: "main.py",
                         source: "import json, math, re, datetime, collections, itertools, random, decimal, fractions, hashlib, sqlite3, statistics, csv, zipfile, base64, uuid, pathlib, dataclasses, enum, heapq, bisect, textwrap\n"
                               + "db = sqlite3.connect(':memory:'); db.execute('create table t(x)'); db.execute('insert into t values (41)')\n"
                               + "print('sqlite', db.execute('select x+1 from t').fetchone()[0])\n"
                               + "print('sha', hashlib.sha256(b'abc').hexdigest()[:8])\nprint('stdlib-ok')\n",
                         mustContain: ["sqlite 42", "sha ba7816bf", "stdlib-ok"]))
        list.append(Case(name: "py-syntax-error", file: "main.py", source: "print('x'\n",
                         mustContain: ["SyntaxError"], expectExit: 1))
        list.append(Case(name: "py-runtime-error", file: "main.py", source: "def f():\n    return 1 / 0\nf()\n",
                         mustContain: ["Traceback", "ZeroDivisionError"], mustNotContain: ["atharv_runner"], expectExit: 1))
        list.append(Case(name: "py-exit-code", file: "main.py", source: "import sys\nsys.exit(3)\n", expectExit: 3))
        list.append(Case(name: "py-file-io", file: "main.py",
                         source: "open('note.txt', 'w').write('persisted')\nprint(open('note.txt').read())\n",
                         mustContain: ["persisted"]))
        list.append(Case(name: "py-stop", file: "main.py", source: "while True:\n    pass\n",
                         mustContain: ["KeyboardInterrupt"], expectExit: 130, stopAfter: 1.5))
        list.append(Case(name: "py-wheel-install", file: "main.py",
                         source: """
                         import json, os, tempfile, zipfile, importlib, atharv_runner
                         path = os.path.join(tempfile.mkdtemp(), 'st_pkg-1.0-py3-none-any.whl')
                         with zipfile.ZipFile(path, 'w') as z:
                             z.writestr('st_pkg/__init__.py', 'VALUE = 99\\n')
                             z.writestr('st_pkg-1.0.dist-info/METADATA', 'Metadata-Version: 2.1\\nName: st-pkg\\nVersion: 1.0\\n\\n')
                             z.writestr('st_pkg-1.0.dist-info/WHEEL', 'Wheel-Version: 1.0\\nRoot-Is-Purelib: true\\nTag: py3-none-any\\n')
                             z.writestr('st_pkg-1.0.dist-info/RECORD', 'st_pkg/__init__.py,,\\n')
                         result = json.loads(atharv_runner.install_wheel(json.dumps({'path': path})))
                         print('install', result['ok'])
                         importlib.invalidate_caches()
                         import st_pkg
                         print('value', st_pkg.VALUE)
                         print('remove', json.loads(atharv_runner.remove_package(json.dumps({'name': 'st-pkg'})))['ok'])
                         """,
                         mustContain: ["install True", "value 99", "remove True"]))

        list.append(Case(name: "py-version", file: "main.py", source: "import sys\nprint('version', sys.version_info[0], sys.version_info[1])\n",
                         mustContain: ["version 3 14"]))
        list.append(Case(name: "py-numpy", file: "main.py",
                         source: "import numpy as np\na = np.arange(6).reshape(2, 3)\nprint('sum', int(a.sum()))\nprint('dot', (a @ a.T).tolist())\n"
                               + "x = np.linalg.solve(np.array([[2.0, 1.0], [1.0, 3.0]]), np.array([3.0, 5.0]))\nprint('solve', np.round(x, 2).tolist())\n",
                         mustContain: ["sum 15", "dot [[5, 14], [14, 50]]", "solve [0.8, 1.4]"]))
        list.append(Case(name: "py-pandas", file: "main.py",
                         source: "import io, pandas as pd\ndf = pd.DataFrame({'team': ['a', 'b', 'a'], 'score': [1, 2, 3]})\n"
                               + "print('groups', df.groupby('team')['score'].sum().to_dict())\nprint('csv', int(pd.read_csv(io.StringIO('x,y\\n1,2\\n3,4'))['y'].sum()))\n"
                               + "print('dates', pd.to_datetime('2026-12-28').day_name())\n",
                         mustContain: ["groups {'a': 4, 'b': 2}", "csv 6", "dates Monday"]))
        list.append(Case(name: "py-numpy-second-run", file: "main.py", source: "import numpy, sys\nprint('again', int(numpy.ones(3).sum()))\n",
                         mustContain: ["again 3"]))

        list.append(Case(name: "py-3d", file: "main.py",
                         source: "import brace3d as b3\nb3.view(b3.torus(), seconds=1)\nprint('3d-ok', len(b3.torus().faces))\n",
                         mustContain: ["3d-ok 336"]))

        // ---------------- C ----------------
        list.append(Case(name: "c-hello", file: "main.c",
                         source: "#include <stdio.h>\nint main(void){ printf(\"hello from c %d\\n\", 6*7); return 0; }\n",
                         mustContain: ["hello from c 42"]))
        list.append(Case(name: "c-stdin", file: "main.c",
                         source: "#include <stdio.h>\nint main(void){ int a,b; printf(\"Enter two numbers: \"); if (scanf(\"%d %d\",&a,&b)!=2) return 2; printf(\"sum=%d\\n\",a+b); return 0; }\n",
                         stdin: ["20 22"], mustContain: ["Enter two numbers: ", "sum=42"]))
        list.append(Case(name: "c-stdlib-math", file: "main.c",
                         source: "#include <stdio.h>\n#include <stdlib.h>\n#include <string.h>\n#include <math.h>\n#include <time.h>\n"
                               + "static int cmp(const void*a,const void*b){return *(const int*)a-*(const int*)b;}\n"
                               + "int main(void){ int v[]={5,3,9,1}; qsort(v,4,sizeof(int),cmp); char*s=malloc(16); strcpy(s,\"abc\"); strcat(s,\"def\");\n"
                               + "printf(\"%d %d %s %.3f %.1f %d\\n\",v[0],v[3],s,sqrt(2.0),pow(2,10),(int)(time(NULL)>0)); free(s); return 0; }\n",
                         mustContain: ["1 9 abcdef 1.414 1024.0 1"]))
        list.append(Case(name: "c-exit-code", file: "main.c", source: "int main(void){ return 7; }\n", expectExit: 7))
        list.append(Case(name: "c-compile-error", file: "main.c",
                         source: "#include <stdio.h>\nint main(void){ printf(\"x\\n\") return 0; }\n",
                         mustContain: ["error:", "Compilation failed"], expectExit: 1))
        list.append(Case(name: "c-trap", file: "main.c", source: "#include <stdlib.h>\nint main(void){ abort(); }\n",
                         expectExit: 134))
        list.append(Case(name: "c-file-io", file: "main.c",
                         source: "#include <stdio.h>\nint main(void){ FILE*f=fopen(\"out.txt\",\"w\"); if(!f){puts(\"open failed\");return 1;} fputs(\"data\",f); fclose(f);\n"
                               + "f=fopen(\"out.txt\",\"r\"); char b[16]={0}; fgets(b,16,f); fclose(f); printf(\"read:%s\\n\",b); return 0; }\n",
                         mustContain: ["read:data"]))
        list.append(Case(name: "c-multifile", file: "main.c",
                         source: "#include <stdio.h>\n#include \"util.h\"\nint main(void){ printf(\"twice=%d\\n\", twice(21)); return 0; }\n",
                         extraFiles: ["util.h": "int twice(int x);\n", "util.c": "#include \"util.h\"\nint twice(int x){ return x*2; }\n"],
                         mustContain: ["twice=42"]))
        list.append(Case(name: "c-stop", file: "main.c", source: "int main(void){ volatile unsigned long i=0; for(;;) i++; }\n",
                         expectExit: 130, stopAfter: 1.5, stopMarker: "Running…"))

        // ---------------- C++ ----------------
        list.append(Case(name: "cpp-hello", file: "main.cpp",
                         source: "#include <iostream>\nint main(){ std::cout << \"hello from c++ \" << 6*7 << std::endl; }\n",
                         mustContain: ["hello from c++ 42"]))
        list.append(Case(name: "cpp-stl", file: "main.cpp",
                         source: "#include <algorithm>\n#include <iostream>\n#include <map>\n#include <memory>\n#include <string>\n#include <vector>\n"
                               + "template <typename T> T twice(T v){ return v + v; }\n"
                               + "struct Shape { virtual ~Shape()=default; virtual int sides() const=0; };\nstruct Tri : Shape { int sides() const override { return 3; } };\n"
                               + "int main(){ std::vector<int> v{5,2,8,1}; std::sort(v.begin(), v.end()); std::map<std::string,int> m{{\"a\",1},{\"b\",2}};\n"
                               + "auto p = std::make_unique<Tri>(); std::string s = \"abc\"; auto f=[](int x){return x*x;};\n"
                               + "std::cout << v.front() << v.back() << ' ' << m[\"b\"] << ' ' << twice(21) << ' ' << p->sides() << ' ' << s.size() << ' ' << f(7) << std::endl; }\n",
                         mustContain: ["18 2 42 3 3 49"]))
        list.append(Case(name: "cpp-cin", file: "main.cpp",
                         source: "#include <iostream>\n#include <string>\nint main(){ int a; std::string name; std::cout << \"Age? \"; std::cin >> a; std::cin >> name; std::cout << name << \" is \" << a << std::endl; }\n",
                         stdin: ["30 Ada"], mustContain: ["Age? ", "Ada is 30"]))
        list.append(Case(name: "cpp-compile-error", file: "main.cpp",
                         source: "#include <iostream>\nint main(){ std::cout << undefined_name; }\n",
                         mustContain: ["error:", "Compilation failed"], expectExit: 1))
        list.append(Case(name: "cpp-exit-code", file: "main.cpp", source: "#include <cstdlib>\nint main(){ std::exit(9); }\n", expectExit: 9))
        list.append(Case(name: "cpp-exceptions", file: "main.cpp",
                         source: "#include <cstdio>\n#include <stdexcept>\nstruct G{~G(){std::puts(\"cleanup\");}};\nint main(){ try { G g; throw std::runtime_error(\"boom\"); } catch (const std::exception& e) { std::puts(e.what()); } }\n",
                         mustContain: ["Exception-enabled C++ profile", "cleanup", "boom"]))

        // ---------------- Threading / std::async ----------------
        list.append(Case(name: "cpp-thread-join", file: "main.cpp",
                         source: "#include <thread>\n#include <iostream>\nint main(){ int x=0; std::thread t([&]{x=42;}); t.join(); std::cout<<x<<\"\\n\"; }\n",
                         mustContain: ["42"]))
        list.append(Case(name: "cpp-thread-async", file: "main.cpp",
                         source: "#include <future>\n#include <thread>\n#include <iostream>\nint main(){\nauto a=std::async(std::launch::async,[]{return 1;}); auto b=std::async([]{return 2;}); auto id=std::this_thread::get_id(); auto d=std::async(std::launch::deferred,[&]{return std::this_thread::get_id()==id;}); std::cout<<a.get()+b.get()<<(d.get()?\" deferred-same-thread\":\" other\")<<\"\\n\";\n}\n",
                         mustContain: ["3 deferred-same-thread"]))
        list.append(Case(name: "cpp-thread-many-async", file: "main.cpp",
                         source: "#include <thread>\n#include <future>\n#include <vector>\n#include <iostream>\nint main(){ long s=0; for(int round=0;round<10;round++){ std::vector<std::future<int>> v; for(int i=round*10;i<round*10+10;i++) v.push_back(std::async(std::launch::async,[i]{return i*i;})); for(auto&f:v)s+=f.get(); } std::cout<<s<<\"\\n\"; }\n",
                         mustContain: ["328350"]))
        list.append(Case(name: "cpp-thread-mutex", file: "main.cpp",
                         source: "#include <thread>\n#include <mutex>\n#include <vector>\n#include <iostream>\nint main(){ std::mutex m; std::recursive_mutex r; std::once_flag f; int n=0, once=0; std::vector<std::thread> v; for(int i=0;i<8;i++) v.emplace_back([&]{ std::call_once(f,[&]{once++;}); for(int k=0;k<1000;k++){ std::lock_guard<std::recursive_mutex> a(r); std::lock_guard<std::recursive_mutex> b(r); std::unique_lock<std::mutex> c(m); n++; }}); for(auto&t:v)t.join(); std::cout<<n<<\" \"<<once<<\"\\n\"; }\n",
                         mustContain: ["8000 1"]))
        list.append(Case(name: "cpp-thread-atomic", file: "main.cpp",
                         source: "#include <thread>\n#include <atomic>\n#include <vector>\n#include <iostream>\nint main(){ std::atomic<int> n{0}; std::vector<std::thread> v; for(int i=0;i<4;i++) v.emplace_back([&]{for(int k=0;k<10000;k++)n++;}); for(auto&t:v)t.join(); std::cout<<n<<\"\\n\"; }\n",
                         mustContain: ["40000"]))
        list.append(Case(name: "cpp-thread-condition-variable", file: "main.cpp",
                         source: "#include <thread>\n#include <mutex>\n#include <condition_variable>\n#include <iostream>\nint main(){ std::mutex m; std::condition_variable cv; int v=0; std::thread t([&]{std::unique_lock<std::mutex> l(m); cv.wait(l,[&]{return v!=0;}); std::cout<<v<<\"\\n\";}); {std::lock_guard<std::mutex> l(m); v=7;} cv.notify_one(); t.join(); }\n",
                         mustContain: ["7"]))
        list.append(Case(name: "cpp-thread-promise-future", file: "main.cpp",
                         source: "#include <thread>\n#include <future>\n#include <iostream>\nint main(){ std::promise<int> p; auto f=p.get_future(); std::thread t([&]{p.set_value(5);}); std::cout<<f.get()<<\"\\n\"; t.join(); }\n",
                         mustContain: ["5"]))
        list.append(Case(name: "cpp-thread-packaged-task", file: "main.cpp",
                         source: "#include <thread>\n#include <future>\n#include <iostream>\nint main(){ std::packaged_task<int(int)> k([](int x){return x*x;}); auto f=k.get_future(); std::thread t(std::move(k),3); std::cout<<f.get()<<\"\\n\"; t.join(); }\n",
                         mustContain: ["9"]))
        list.append(Case(name: "cpp-thread-pthread", file: "main.c",
                         source: "#include <pthread.h>\n#include <stdio.h>\nstatic void*f(void*p){*(int*)p=11;return 0;}\nint main(void){int x=0;pthread_t t;if(pthread_create(&t,0,f,&x))return 1;pthread_join(t,0);printf(\"%d\\n\",x);return 0;}\n",
                         mustContain: ["11"]))
        list.append(Case(name: "cpp-thread-stl-regression", file: "main.cpp",
                         source: "#include <thread>\n#include <vector>\n#include <algorithm>\n#include <iostream>\n#include <map>\n#include <memory>\n#include <string>\n#include <numeric>\n#include <optional>\n#include <variant>\n#include <string_view>\n#include <map>\n#include <chrono>\n#include <filesystem>\n#include <random>\n#include <any>\n#include <functional>\n#include <tuple>\nint main(){ std::vector<int> v{3,1,2}; std::stable_sort(v.begin(),v.end()); for(int x:v)std::cout<<x<<\" \"; auto s=std::make_shared<int>(4); std::weak_ptr<int> w=s; std::optional<std::string_view> o=\"hi\"; std::variant<int,char> var=5; std::map<int,int> m{{1,1},{2,2}}; std::any an=1; std::mt19937 g(1); (void)g(); auto t0=std::chrono::steady_clock::now(); std::this_thread::sleep_for(std::chrono::milliseconds(20)); if(std::chrono::steady_clock::now()-t0<std::chrono::milliseconds(20))return 2; std::cout<<std::accumulate(v.begin(),v.end(),0)<<\" \"<<*o<<\" \"<<*w.lock()<<\" \"<<std::get<int>(var)<<\" \"<<m.size()<<\"\\n\"; }\n",
                         mustContain: ["1 2 3 6 hi 4 5 2"]))
        return list
    }
}
