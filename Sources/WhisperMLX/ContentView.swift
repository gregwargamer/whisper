import AppKit
import SwiftUI
import UniformTypeIdentifiers

private let modelLabels = ["tiny", "base", "small", "medium", "large-v3"]

struct ContentView: View {
    @State private var fileURL: URL?
    @State private var model = "base"
    @State private var plainOutput = ""
    @State private var lastResult: TranscriptionResult?
    @State private var busy = false
    @State private var showError: String?
    @State private var importPresented = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("fichier:")
                TextField("", text: Binding(get: { fileURL?.path ?? "" }, set: { _ in }))
                    .textFieldStyle(.roundedBorder)
                    .disabled(true)
                Button("parcourir…") { importPresented = true }
            }
            HStack {
                Text("modele:")
                Picker("", selection: $model) {
                    ForEach(modelLabels, id: \.self) { Text($0).tag($0) }
                }
                .labelsHidden()
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Button("transcrire") { Task { await runTranscribe() } }
                .disabled(busy || fileURL == nil)
            if busy { ProgressView().controlSize(.small).frame(maxWidth: .infinity) }
            Text("transcription:")
            ScrollView {
                Text(plainOutput).frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled)
            }
            .frame(minHeight: 180)
            .padding(4)
            .background(Color(nsColor: .textBackgroundColor))
            .cornerRadius(6)
            HStack {
                exportButton(.txt)
                exportButton(.srt)
                exportButton(.vtt)
            }
        }
        .padding(16)
        .frame(minWidth: 520, minHeight: 420)
        .fileImporter(isPresented: $importPresented, allowedContentTypes: [.audio, .movie, .mp3, .mpeg4Movie, .quickTimeMovie], allowsMultipleSelection: false) { result in
            if case .success(let urls) = result, let u = urls.first { fileURL = u }
        }
        .alert("erreur", isPresented: Binding(get: { showError != nil }, set: { if !$0 { showError = nil } })) {
            Button("ok", role: .cancel) { showError = nil }
        } message: {
            Text(showError ?? "")
        }
    }

    @ViewBuilder
    private func exportButton(_ format: ExportFormat) -> some View {
        Button("exporter .\(format.rawValue)") { export(format) }
            .disabled(lastResult == nil || busy)
    }

    private func runTranscribe() async {
        guard let path = fileURL?.path else { return }
        busy = true; lastResult = nil; plainOutput = ""
        defer { busy = false }
        do {
            let needsAccess = fileURL?.startAccessingSecurityScopedResource() ?? false
            defer { if needsAccess { fileURL?.stopAccessingSecurityScopedResource() } }
            let r = try await TranscriptionBackend.transcribe(inputPath: path, model: model)
            lastResult = r
            plainOutput = ExportFormatting.plainText(from: r)
        } catch {
            showError = error.localizedDescription
        }
    }

    private func export(_ format: ExportFormat) {
        guard let r = lastResult, let src = fileURL else { return }
        let base = src.deletingPathExtension().lastPathComponent
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.plainText]
        panel.nameFieldStringValue = base + ".\(format.rawValue)"
        guard panel.runModal() == .OK, let dest = panel.url else { return }
        let body = ExportFormatting.content(from: r, format: format)
        do {
            try body.write(to: dest, atomically: true, encoding: .utf8)
        } catch {
            showError = error.localizedDescription
        }
    }
}
