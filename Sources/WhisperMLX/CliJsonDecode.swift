import Foundation

// decode tolerant: bom, espaces, bruit avant/apres le premier objet json
enum CliJsonDecode {
    static func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        var s = String(data: data, encoding: .utf8) ?? ""
        if s.hasPrefix("\u{FEFF}") { s.removeFirst() }
        s = s.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else {
            throw NSError(domain: "WhisperMLX", code: 50, userInfo: [NSLocalizedDescriptionKey: "sortie python vide"])
        }
        guard let d0 = s.data(using: .utf8) else {
            throw NSError(domain: "WhisperMLX", code: 51, userInfo: [NSLocalizedDescriptionKey: "utf-8 invalide"])
        }
        let dec = JSONDecoder()
        do {
            return try dec.decode(T.self, from: d0)
        } catch let err {
            guard let i0 = s.firstIndex(of: "{"), let i1 = s.lastIndex(of: "}"), i1 >= i0 else {
                throw err
            }
            let sub = String(s[i0...i1])
            guard let d1 = sub.data(using: .utf8) else { throw err }
            return try dec.decode(T.self, from: d1)
        }
    }
}
