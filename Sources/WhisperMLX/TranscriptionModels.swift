import Foundation

struct CliPayload: Decodable {
    let ok: Bool
    let result: TranscriptionResult?
    let error: String?
}

struct ModelsListPayload: Decodable {
    let ok: Bool
    let models: [CachedModelRow]?
    let error: String?
}

struct CachedModelRow: Codable, Identifiable {
    var id: String { repo_id }
    let repo_id: String
    let path: String
    let size_bytes: Int64
}

struct SimpleCliPayload: Decodable {
    let ok: Bool
    let error: String?
    let deleted: String?
    let path: String?
}

struct TranscriptionResult: Codable {
    let text: String?
    let segments: [Segment]?
    struct Segment: Codable {
        let start: Double
        let end: Double
        let text: String?
    }
}
