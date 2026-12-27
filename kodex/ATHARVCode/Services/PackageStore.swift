import CryptoKit
import Foundation

struct PackageFile: Codable { let path: String; let url: String; let sha256: String }
struct PackageVersion: Codable { let version: String; let files: [PackageFile] }
struct Package: Codable, Identifiable {
    let name, title, license, target, note: String
    let languages, include, sources, args, libs, bundle: [String]
    let versions: [PackageVersion]
    var id: String { name }
}
private struct Catalog: Codable { let runtime: String; let packages: [Package] }

struct PackagePlan {
    var files: [String: String] = [:]
    var sources: [String] = []
    var args: [String] = []
}

struct PackageError: LocalizedError {
    let errorDescription: String?
    init(_ text: String) { errorDescription = text }
}

/// Source-only C/C++ packages. Downloads are stored once per version (offline reuse); a project lists
/// what it uses in brace.json. Nothing prebuilt (.a/.so/.dylib) is ever accepted.
enum PackageStore {
    static let runtime = "wasm32-wasip1"
    private static var fm: FileManager { .default }
    private static var bundleRoot: URL? { Bundle.main.resourceURL?.appendingPathComponent("Toolchain/packages") }
    static var storeRoot: URL {
        fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("BracePackages", isDirectory: true)
    }
    static var logURL: URL { storeRoot.appendingPathComponent("install.log") }

    static func bundledText(_ path: String) -> String? {
        guard let url = bundleRoot?.appendingPathComponent(path), let data = try? Data(contentsOf: url) else { return nil }
        return String(decoding: data, as: UTF8.self)
    }

    static func catalog() -> [Package] {
        guard let url = bundleRoot?.appendingPathComponent("catalog.json"), let data = try? Data(contentsOf: url),
              let catalog = try? JSONDecoder().decode(Catalog.self, from: data), catalog.runtime == runtime else { return [] }
        return catalog.packages
    }

    static func directory(_ name: String, _ version: String) -> URL { storeRoot.appendingPathComponent(name).appendingPathComponent(version) }
    static func isStored(_ name: String, _ version: String) -> Bool { fm.fileExists(atPath: directory(name, version).appendingPathComponent(".complete").path) }

    static func log(_ line: String) {
        try? fm.createDirectory(at: storeRoot, withIntermediateDirectories: true)
        let data = Data("\(ISO8601DateFormatter().string(from: Date())) \(line)\n".utf8)
        if let handle = try? FileHandle(forWritingTo: logURL) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: data)
        } else {
            try? data.write(to: logURL)
        }
    }

    // MARK: - Project manifest (brace.json)

    static func dependencies(projectURL: URL) throws -> [String: String] {
        let url = projectURL.appendingPathComponent("brace.json")
        guard fm.fileExists(atPath: url.path) else { return [:] }
        guard let object = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any],
              let deps = object["dependencies"] as? [String: String] else {
            throw PackageError("brace.json must look like {\"dependencies\": {\"fmt\": \"11.2.0\"}}")
        }
        return deps
    }

    private static func save(_ deps: [String: String], projectURL: URL) throws {
        let data = try JSONSerialization.data(withJSONObject: ["dependencies": deps], options: [.prettyPrinted, .sortedKeys])
        try data.write(to: projectURL.appendingPathComponent("brace.json"), options: .atomic)
    }

    // MARK: - Install / uninstall

    static func install(_ package: Package, _ version: PackageVersion, projectURL: URL, progress: @escaping (Int, Int) -> Void) async throws {
        guard package.target == runtime else { throw PackageError("\(package.name) does not target \(runtime).") }
        do {
            if !isStored(package.name, version.version) {
                log("install \(package.name) \(version.version): \(version.files.count) files")
                let final = directory(package.name, version.version)
                let partial = final.appendingPathExtension("partial")
                try? fm.removeItem(at: partial)
                try fm.createDirectory(at: partial, withIntermediateDirectories: true)
                for (index, file) in version.files.enumerated() {
                    guard !file.path.split(separator: "/").contains(".."), let url = URL(string: file.url), url.scheme == "https" else {
                        throw PackageError("Unsafe catalog entry: \(file.path)")
                    }
                    let (data, response) = try await URLSession.shared.data(from: url)
                    guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw PackageError("Download failed: \(file.path)") }
                    let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
                    guard digest == file.sha256 else { throw PackageError("Checksum mismatch: \(file.path)") }
                    let target = partial.appendingPathComponent(file.path)
                    try fm.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try data.write(to: target)
                    progress(index + 1, version.files.count)
                }
                try Data().write(to: partial.appendingPathComponent(".complete"))
                try? fm.removeItem(at: final)
                try fm.moveItem(at: partial, to: final)
            }
            if package.name == "sdl2" { try ensureSDLFont(projectURL: projectURL) }
            var deps = try dependencies(projectURL: projectURL)
            deps[package.name] = version.version
            try save(deps, projectURL: projectURL)
            log("enabled \(package.name) \(version.version)")
        } catch {
            log("FAILED \(package.name) \(version.version): \(error.localizedDescription)")
            throw error
        }
    }

    /// Removes the package from the project; `deleteDownload` also frees the offline copy.
    static func uninstall(_ name: String, projectURL: URL, deleteDownload: Bool) throws {
        var deps = try dependencies(projectURL: projectURL)
        deps[name] = nil
        try save(deps, projectURL: projectURL)
        if deleteDownload { try? fm.removeItem(at: storeRoot.appendingPathComponent(name)) }
        log("removed \(name)")
    }

    /// TTF_OpenFont needs a font inside the project. Restores it if it is missing or was emptied.
    static func ensureSDLFont(projectURL: URL) throws {
        let fm = FileManager.default
        for name in ["DejaVuSans.ttf", "DejaVu-LICENSE.txt"] {
            let target = projectURL.appendingPathComponent(name)
            let size = (try? fm.attributesOfItem(atPath: target.path))?[.size] as? Int
            guard (size ?? 0) == 0, let source = bundleRoot?.appendingPathComponent("sdl2/" + name) else { continue }
            if size != nil { try fm.removeItem(at: target) }
            try fm.copyItem(at: source, to: target)
        }
    }

    // MARK: - Compile plan

    static func plan(projectURL: URL, language: NativeLanguage) throws -> PackagePlan {
        var plan = PackagePlan()
        let all = catalog()
        for (name, wanted) in try dependencies(projectURL: projectURL).sorted(by: { $0.key < $1.key }) {
            guard let package = all.first(where: { $0.name == name }),
                  let version = package.versions.first(where: { $0.version == wanted }) else {
                throw PackageError("Unknown package \(name) \(wanted) in brace.json.")
            }
            guard package.languages.contains(language == .c ? "c" : "cpp") else { continue }
            guard isStored(name, wanted) else { throw PackageError("\(name) \(wanted) is not downloaded. Install it in Settings.") }
            if name == "sdl2" { try ensureSDLFont(projectURL: projectURL) }
            let prefix = "deps/\(name)/"
            for file in version.files {
                let data = try Data(contentsOf: directory(name, wanted).appendingPathComponent(file.path))
                plan.files[prefix + file.path] = String(decoding: data, as: UTF8.self)
            }
            var sources = package.sources.filter { path in version.files.isEmpty || version.files.contains { $0.path == path } }
            for item in package.bundle {
                guard let text = bundledText(item) else { throw PackageError("Missing bundled file \(item)") }
                let relative = item.split(separator: "/").dropFirst().joined(separator: "/")
                let path = relative.isEmpty ? item : relative
                plan.files[prefix + path] = text
                if item.hasSuffix(".cc") { sources.append(path) }
            }
            for source in sources {
                var path = prefix + source
                // One driver compiles everything: in a C++ build, C package sources are built as C++.
                if language == .cpp, path.hasSuffix(".c"), let text = plan.files[path] {
                    plan.files[path] = nil
                    path += "pp"
                    plan.files[path] = text
                }
                plan.sources.append(path)
            }
            plan.args += package.include.map { "-Iwork/\(prefix)\($0)" } + package.args + package.libs
        }
        return plan
    }
}
