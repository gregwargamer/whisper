import AppKit
import SwiftUI
import UniformTypeIdentifiers

private let modelLabels = ["tiny", "base", "small", "medium", "large-v3"]

private let languageChoices: [(String, String)] = [
    ("", "auto (detection)"),
    ("fr", "francais"),
    ("en", "anglais"),
    ("ja", "japonais"),
    ("zh", "chinois"),
    ("de", "allemand"),
    ("es", "espagnol"),
    ("it", "italien"),
    ("pt", "portugais"),
    ("ko", "coreen"),
]

private let translateTargets: [(String, String)] = [
    ("en", "anglais"),
    ("fr", "francais"),
    ("ja", "japonais"),
    ("zh", "chinois"),
    ("de", "allemand"),
    ("es", "espagnol"),
    ("it", "italien"),
    ("pt", "portugais"),
    ("ko", "coreen"),
    ("ar", "arabe"),
]

struct ContentView: View {
    @State private var fileURL: URL?
    @State private var model = "base"
    @State private var language = ""
    @State private var boostAudio = false
    @State private var noConditionPrevious = false
    @State private var greedy = false
    @State private var previewFormat: ExportFormat = .txt
    @State private var lastResult: TranscriptionResult?
    @State private var translatedResult: TranscriptionResult?
    @State private var showTranslated = false
    @State private var translateTarget = "en"
    @State private var busy = false
    @State private var translateBusy = false
    @State private var showError: String?
    @State private var importPresented = false

    private var shownResult: TranscriptionResult? {
        guard let base = lastResult else { return nil }
        if showTranslated, let t = translatedResult { return t }
        return base
    }

    private var previewText: String {
        guard let r = shownResult else { return "" }
        return ExportFormatting.content(from: r, format: previewFormat)
    }

    var body: some View {
        TabView {
            transcribeTab
                .tabItem { Label("transcription", systemImage: "waveform") }
            ModelsPane()
                .tabItem { Label("modeles", systemImage: "externaldrive") }
        }
        .frame(minWidth: 560, minHeight: 480)
    }

    private var transcribeTab: some View {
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
            HStack {
                Text("langue:")
                Picker("", selection: $language) {
                    ForEach(languageChoices, id: \.0) { code, title in
                        Text(title).tag(code)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Toggle("normaliser le niveau sonore (flac calmes / dynamique forte)", isOn: $boostAudio)
            Toggle("sans contexte entre fenetres (moins de boucles / mieux sur musique)", isOn: $noConditionPrevious)
            Toggle("decodage greedy (temperature 0, plus stable)", isOn: $greedy)
            Text("astuce: sur musique ou flac bizarres, combine large-v3 + langue fixe + normalisation.")
                .font(.caption2)
                .foregroundStyle(.secondary)
            Button("transcrire") { Task { await runTranscribe() } }
                .disabled(busy || fileURL == nil)
            if busy { ProgressView().controlSize(.small).frame(maxWidth: .infinity) }
            HStack {
                Text("apercu:")
                Picker("", selection: $previewFormat) {
                    Text("texte").tag(ExportFormat.txt)
                    Text("srt").tag(ExportFormat.srt)
                    Text("vtt").tag(ExportFormat.vtt)
                }
                .labelsHidden()
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack {
                Text("traduire vers:")
                Picker("", selection: $translateTarget) {
                    ForEach(translateTargets, id: \.0) { code, title in
                        Text(title).tag(code)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Button("traduire (lfm2.5)") { Task { await runTranslate() } }
                    .disabled(lastResult == nil || busy || translateBusy)
            }
            if translatedResult != nil {
                Toggle("afficher la traduction (apercu + export)", isOn: $showTranslated)
            }
            if translateBusy { ProgressView().controlSize(.small).frame(maxWidth: .infinity) }
            ScrollView {
                Text(previewText).frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled)
            }
            .frame(minHeight: 160)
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
        busy = true; lastResult = nil; translatedResult = nil; showTranslated = false
        defer { busy = false }
        do {
            let needsAccess = fileURL?.startAccessingSecurityScopedResource() ?? false
            defer { if needsAccess { fileURL?.stopAccessingSecurityScopedResource() } }
            var opt = TranscribeOptions()
            opt.language = language
            opt.boostAudio = boostAudio
            opt.noConditionPrevious = noConditionPrevious
            opt.greedy = greedy
            let r = try await TranscriptionBackend.transcribe(inputPath: path, model: model, options: opt)
            lastResult = r
        } catch {
            showError = error.localizedDescription
        }
    }

    private func runTranslate() async {
        guard let r = lastResult else { return }
        translateBusy = true
        defer { translateBusy = false }
        do {
            let t = try await TranscriptionBackend.translate(result: r, targetLang: translateTarget, sourceLang: language)
            translatedResult = t
            showTranslated = true
        } catch {
            showError = error.localizedDescription
        }
    }

    private func export(_ format: ExportFormat) {
        guard let r = shownResult, let src = fileURL else { return }
        let base = src.deletingPathExtension().lastPathComponent
        let panel = NSSavePanel()
        panel.allowedContentTypes = [format.saveContentType]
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
