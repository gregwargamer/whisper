import Foundation

// lance python -m app.cli avec PYTHONPATH sur la racine du depot
enum TranscriptionBackend {
    private static func packageRootURL() -> URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    }

    static func transcribe(inputPath: String, model: String) async throws -> TranscriptionResult {
        let rootFromEnv = ProcessInfo.processInfo.environment["WHISPERMLX_REPO_ROOT"].map { URL(fileURLWithPath: $0, isDirectory: true) }
        let root = rootFromEnv ?? packageRootURL()
        let pythonExe = ProcessInfo.processInfo.environment["WHISPERMLX_PYTHON"] ?? "/usr/bin/python3"
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: pythonExe)
        proc.arguments = ["-m", "app.cli", "transcribe", "--input", inputPath, "--model", model]
        proc.currentDirectoryURL = root
        var env = ProcessInfo.processInfo.environment
        env["PYTHONPATH"] = root.path
        proc.environment = env
        let outPipe = Pipe(); let errPipe = Pipe()
        proc.standardOutput = outPipe
        proc.standardError = errPipe
        return try await withCheckedThrowingContinuation { cont in
            proc.terminationHandler = { p in
                let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
                let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
                if p.terminationStatus != 0 {
                    let msg = String(data: errData, encoding: .utf8) ?? String(data: outData, encoding: .utf8) ?? "echec processus python"
                    cont.resume(throwing: NSError(domain: "WhisperMLX", code: Int(p.terminationStatus), userInfo: [NSLocalizedDescriptionKey: msg.trimmingCharacters(in: .whitespacesAndNewlines)]))
                    return
                }
                do {
                    let dec = JSONDecoder()
                    let payload = try dec.decode(CliPayload.self, from: outData)
                    if payload.ok, let r = payload.result { cont.resume(returning: r) }
                    else { cont.resume(throwing: NSError(domain: "WhisperMLX", code: 1, userInfo: [NSLocalizedDescriptionKey: payload.error ?? "erreur inconnue"])) }
                } catch {
                    let snippet = String(data: outData.prefix(500), encoding: .utf8) ?? ""
                    cont.resume(throwing: NSError(domain: "WhisperMLX", code: 2, userInfo: [NSLocalizedDescriptionKey: "json invalide: \(error.localizedDescription) — \(snippet)"]))
                }
            }
            do { try proc.run() }
            catch { cont.resume(throwing: error) }
        }
    }
}
