import Foundation

struct CliPayload: Decodable {
    let ok: Bool
    let result: TranscriptionResult?
    let error: String?
}

struct TranscriptionResult: Decodable {
    let text: String?
    let segments: [Segment]?
    struct Segment: Decodable {
        let start: Double
        let end: Double
        let text: String?
    }
}
