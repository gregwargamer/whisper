import AppKit
import SwiftUI

struct ModelsPane: View {
    @State private var rows: [CachedModelRow] = []
    @State private var busy = false
    @State private var showError: String?
    @State private var prefetchLabel = "base"
    @State private var pendingDelete: CachedModelRow?

    private let labels = ["tiny", "base", "small", "medium", "large-v3"]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("cache hugging face (modeles mlx telecharges). emplacement typique: ~/.cache/huggingface/hub/")
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack {
                Button("rafraichir") { Task { await load() } }
                Button("ouvrir le dossier cache…") { openHubFolder() }
                Spacer()
            }
            Table(rows) {
                TableColumn("depot") { r in Text(r.repo_id) }
                TableColumn("taille") { r in Text(fmt(r.size_bytes)) }
                TableColumn("action") { r in
                    Button("supprimer") { pendingDelete = r }
                        .disabled(busy)
                }
            }
            .frame(minHeight: 200)
            Divider()
            HStack {
                Text("pre-telecharger:")
                Picker("", selection: $prefetchLabel) {
                    ForEach(labels, id: \.self) { Text($0).tag($0) }
                }
                .frame(width: 140)
                Button("telecharger") { Task { await prefetch() } }
                    .disabled(busy)
                Button("lfm2.5 traduction") { Task { await prefetchLfm() } }
                    .disabled(busy)
            }
            if busy { ProgressView().controlSize(.small) }
        }
        .padding(16)
        .task { await load() }
        .alert("erreur", isPresented: Binding(get: { showError != nil }, set: { if !$0 { showError = nil } })) {
            Button("ok", role: .cancel) { showError = nil }
        } message: {
            Text(showError ?? "")
        }
        .confirmationDialog(
            "supprimer ce modele du cache ?",
            isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
            titleVisibility: .visible
        ) {
            Button("supprimer", role: .destructive) {
                if let r = pendingDelete { Task { await deleteRow(r) } }
            }
            Button("annuler", role: .cancel) { pendingDelete = nil }
        } message: {
            Text(pendingDelete?.repo_id ?? "")
        }
    }

    private func fmt(_ n: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: n, countStyle: .file)
    }

    private func openHubFolder() {
        let u = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".cache/huggingface", isDirectory: true)
        NSWorkspace.shared.open(u)
    }

    private func load() async {
        busy = true
        defer { busy = false }
        do {
            let (d, _) = try await TranscriptionBackend.runCliOutput(arguments: ["models", "list"])
            let p = try CliJsonDecode.decode(ModelsListPayload.self, from: d)
            if p.ok { rows = p.models ?? [] } else { showError = p.error ?? "inconnu" }
        } catch {
            showError = error.localizedDescription
        }
    }

    private func deleteRow(_ r: CachedModelRow) async {
        pendingDelete = nil
        busy = true
        defer { busy = false }
        do {
            let (d, _) = try await TranscriptionBackend.runCliOutput(arguments: ["models", "delete", "--repo", r.repo_id])
            let p = try CliJsonDecode.decode(SimpleCliPayload.self, from: d)
            if p.ok { await load() } else { showError = p.error ?? "echec suppression" }
        } catch {
            showError = error.localizedDescription
        }
    }

    private func prefetch() async {
        busy = true
        defer { busy = false }
        do {
            let (d, _) = try await TranscriptionBackend.runCliOutput(arguments: ["models", "prefetch", "--label", prefetchLabel])
            let p = try CliJsonDecode.decode(SimpleCliPayload.self, from: d)
            if p.ok { await load() } else { showError = p.error ?? "echec telechargement" }
        } catch {
            showError = error.localizedDescription
        }
    }

    private func prefetchLfm() async {
        busy = true
        defer { busy = false }
        do {
            let (d, _) = try await TranscriptionBackend.runCliOutput(arguments: ["models", "prefetch", "--repo", "LiquidAI/LFM2.5-1.2B-Instruct-MLX-5bit"])
            let p = try CliJsonDecode.decode(SimpleCliPayload.self, from: d)
            if !p.ok { showError = p.error ?? "echec telechargement lfm" }
        } catch {
            showError = error.localizedDescription
        }
    }
}
