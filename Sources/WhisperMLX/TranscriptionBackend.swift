import Foundation

struct TranscribeOptions: Sendable {
    var language: String = ""
    var boostAudio = false
    var noConditionPrevious = false
    var greedy = false
}

// lance python -m app.cli avec PYTHONPATH sur la racine du depot
enum TranscriptionBackend {
    private static var cachedPythonURL: URL?
    private static var cachedRepoPath: String?
    private static var cachedPythonMlxLmURL: URL?
    private static var cachedRepoPathMlxLm: String?

    private static func packageRootURL() -> URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    }

    private static func augmentedPath() -> String {
        let extra = "/opt/homebrew/bin:/usr/local/bin"
        let base = ProcessInfo.processInfo.environment["PATH"] ?? "/usr/bin:/bin:/usr/sbin:/sbin"
        return extra + ":" + base
    }

    private static func pythonCandidates(repoRoot: URL) -> [URL] {
        var list: [URL] = []
        let fm = FileManager.default
        if let e = ProcessInfo.processInfo.environment["WHISPERMLX_PYTHON"], !e.isEmpty, fm.fileExists(atPath: e) {
            list.append(URL(fileURLWithPath: e))
        }
        list.append(repoRoot.appendingPathComponent("venv/bin/python3"))
        list.append(URL(fileURLWithPath: "/opt/homebrew/bin/python3"))
        list.append(URL(fileURLWithPath: "/usr/local/bin/python3"))
        list.append(URL(fileURLWithPath: "/usr/bin/env"))
        return list
    }

    private static func runPythonImportProbe(pythonURL: URL, repoRoot: URL, module: String) -> Bool {
        let fm = FileManager.default
        if pythonURL.lastPathComponent != "env" && !fm.fileExists(atPath: pythonURL.path) { return false }
        let proc = Process()
        proc.executableURL = pythonURL
        let code = "import \(module)"
        proc.arguments = pythonURL.lastPathComponent == "env"
            ? ["python3", "-c", code]
            : ["-c", code]
        proc.currentDirectoryURL = repoRoot
        var env = ProcessInfo.processInfo.environment
        env["PATH"] = augmentedPath()
        proc.environment = env
        proc.standardOutput = Pipe()
        proc.standardError = Pipe()
        do {
            try proc.run()
            proc.waitUntilExit()
            return proc.terminationStatus == 0
        } catch {
            return false
        }
    }

    private static func runPythonProbe(pythonURL: URL, repoRoot: URL) -> Bool {
        runPythonImportProbe(pythonURL: pythonURL, repoRoot: repoRoot, module: "mlx_whisper")
    }

    private static func resolvedPythonWithMlx(repoRoot: URL) throws -> URL {
        let path = repoRoot.path
        if cachedRepoPath == path, let u = cachedPythonURL { return u }
        for py in pythonCandidates(repoRoot: repoRoot) where runPythonProbe(pythonURL: py, repoRoot: repoRoot) {
            cachedRepoPath = path
            cachedPythonURL = py
            return py
        }
        let msg = "aucun python ne peut importer mlx_whisper. installe les deps dans un venv a la racine du depot: python3 -m venv venv && ./venv/bin/pip install -r requirements.txt"
        throw NSError(domain: "WhisperMLX", code: 42, userInfo: [NSLocalizedDescriptionKey: msg])
    }

    private static func resolvedPythonWithMlxLm(repoRoot: URL) throws -> URL {
        let path = repoRoot.path
        if cachedRepoPathMlxLm == path, let u = cachedPythonMlxLmURL { return u }
        for py in pythonCandidates(repoRoot: repoRoot) where runPythonImportProbe(pythonURL: py, repoRoot: repoRoot, module: "mlx_lm") {
            cachedRepoPathMlxLm = path
            cachedPythonMlxLmURL = py
            return py
        }
        let msg = "aucun python ne peut importer mlx_lm. installe: ./venv/bin/pip install mlx-lm huggingface_hub"
        throw NSError(domain: "WhisperMLX", code: 43, userInfo: [NSLocalizedDescriptionKey: msg])
    }

    private static func repoRoot() -> URL {
        let rootFromEnv = ProcessInfo.processInfo.environment["WHISPERMLX_REPO_ROOT"].map { URL(fileURLWithPath: $0, isDirectory: true) }
        return rootFromEnv ?? packageRootURL()
    }

    private static func formatPythonStderr(status: Int32, stderr: Data) -> String {
        let raw = String(data: stderr, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if raw.isEmpty { return "echec processus python (code \(status)), pas de sortie" }
        let clipped = raw.count > 8000 ? String(raw.prefix(8000)) + "…" : raw
        return "echec python (code \(status)): \(clipped)"
    }

    /// lit stdout et stderr en parallele (stderr: trace si crash avant le json)
    static func runCliOutput(arguments: [String]) async throws -> (Data, Int32) {
        let root = repoRoot()
        let py = try resolvedPythonWithMlx(repoRoot: root)
        let proc = Process()
        proc.executableURL = py
        let tail = ["-m", "app.cli"] + arguments
        proc.arguments = py.lastPathComponent == "env" ? ["python3"] + tail : tail
        proc.currentDirectoryURL = root
        var env = ProcessInfo.processInfo.environment
        env["PYTHONPATH"] = root.path
        env["PATH"] = augmentedPath()
        env["PYTHONUNBUFFERED"] = "1"
        proc.environment = env
        let outPipe = Pipe()
        let errPipe = Pipe()
        proc.standardOutput = outPipe
        proc.standardError = errPipe
        let readHandle = outPipe.fileHandleForReading
        let errReadHandle = errPipe.fileHandleForReading
        let readTask = Task.detached {
            var data = Data()
            while true {
                let chunk = readHandle.readData(ofLength: 1024 * 1024)
                if chunk.isEmpty { break }
                data.append(chunk)
            }
            return data
        }
        let errTask = Task.detached {
            var data = Data()
            while true {
                let chunk = errReadHandle.readData(ofLength: 1024 * 1024)
                if chunk.isEmpty { break }
                data.append(chunk)
            }
            return data
        }
        try proc.run()
        proc.waitUntilExit()
        let status = proc.terminationStatus
        let outData = await readTask.value
        let errData = await errTask.value
        try? readHandle.close()
        try? errReadHandle.close()
        if status != 0, outData.isEmpty {
            throw NSError(domain: "WhisperMLX", code: Int(status), userInfo: [NSLocalizedDescriptionKey: formatPythonStderr(status: status, stderr: errData)])
        }
        return (outData, status)
    }

    /// stdin json: text, segments, target_lang, source_lang (optionnel)
    static func runCliOutputWithStdin(arguments: [String], stdinData: Data) async throws -> (Data, Int32) {
        let root = repoRoot()
        let py = try resolvedPythonWithMlxLm(repoRoot: root)
        let proc = Process()
        proc.executableURL = py
        let tail = ["-m", "app.cli"] + arguments
        proc.arguments = py.lastPathComponent == "env" ? ["python3"] + tail : tail
        proc.currentDirectoryURL = root
        var env = ProcessInfo.processInfo.environment
        env["PYTHONPATH"] = root.path
        env["PATH"] = augmentedPath()
        env["PYTHONUNBUFFERED"] = "1"
        proc.environment = env
        let inPipe = Pipe()
        proc.standardInput = inPipe
        let outPipe = Pipe()
        let errPipe = Pipe()
        proc.standardOutput = outPipe
        proc.standardError = errPipe
        let readHandle = outPipe.fileHandleForReading
        let errReadHandle = errPipe.fileHandleForReading
        let readTask = Task.detached {
            var data = Data()
            while true {
                let chunk = readHandle.readData(ofLength: 1024 * 1024)
                if chunk.isEmpty { break }
                data.append(chunk)
            }
            return data
        }
        let errTask = Task.detached {
            var data = Data()
            while true {
                let chunk = errReadHandle.readData(ofLength: 1024 * 1024)
                if chunk.isEmpty { break }
                data.append(chunk)
            }
            return data
        }
        try proc.run()
        try inPipe.fileHandleForWriting.write(contentsOf: stdinData)
        try inPipe.fileHandleForWriting.close()
        proc.waitUntilExit()
        let status = proc.terminationStatus
        let outData = await readTask.value
        let errData = await errTask.value
        try? readHandle.close()
        try? errReadHandle.close()
        if status != 0, outData.isEmpty {
            throw NSError(domain: "WhisperMLX", code: Int(status), userInfo: [NSLocalizedDescriptionKey: formatPythonStderr(status: status, stderr: errData)])
        }
        return (outData, status)
    }

    struct TranslateStdin: Encodable {
        let text: String?
        let segments: [TranscriptionResult.Segment]?
        let target_lang: String
        let source_lang: String?
    }

    static func translate(result: TranscriptionResult, targetLang: String, sourceLang: String) async throws -> TranscriptionResult {
        let req = TranslateStdin(text: result.text, segments: result.segments, target_lang: targetLang, source_lang: sourceLang.isEmpty ? nil : sourceLang)
        let stdinData = try JSONEncoder().encode(req)
        let (outData, _) = try await runCliOutputWithStdin(arguments: ["translate"], stdinData: stdinData)
        let payload = try CliJsonDecode.decode(CliPayload.self, from: outData)
        if payload.ok, let r = payload.result { return r }
        throw NSError(domain: "WhisperMLX", code: 1, userInfo: [NSLocalizedDescriptionKey: payload.error ?? "erreur traduction"])
    }

    static func transcribe(inputPath: String, model: String, options: TranscribeOptions = TranscribeOptions()) async throws -> TranscriptionResult {
        var args = ["transcribe", "--input", inputPath, "--model", model]
        if !options.language.isEmpty { args += ["--language", options.language] }
        if options.boostAudio { args.append("--boost-audio") }
        if options.noConditionPrevious { args.append("--no-condition-previous") }
        if options.greedy { args.append("--greedy") }
        let (outData, _) = try await runCliOutput(arguments: args)
        let payload = try CliJsonDecode.decode(CliPayload.self, from: outData)
        if payload.ok, let r = payload.result { return r }
        throw NSError(domain: "WhisperMLX", code: 1, userInfo: [NSLocalizedDescriptionKey: payload.error ?? "erreur inconnue"])
    }
}
