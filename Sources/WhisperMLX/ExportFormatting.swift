import Foundation
import UniformTypeIdentifiers

enum ExportFormat: String, CaseIterable, Identifiable {
    case txt, srt, vtt
    var id: String { rawValue }
    var saveContentType: UTType {
        switch self {
        case .txt: .plainText
        case .srt: UTType(filenameExtension: "srt") ?? .plainText
        case .vtt: UTType(filenameExtension: "vtt") ?? .plainText
        }
    }
}

enum ExportFormatting {
    private static func secToSrtTime(_ t: Double) -> String {
        let tt = max(0, t)
        var ms = Int((tt * 1000).rounded())
        let h = ms / 3_600_000; ms %= 3_600_000
        let m = ms / 60_000; ms %= 60_000
        let s = ms / 1000; ms %= 1000
        return String(format: "%02d:%02d:%02d,%03d", h, m, s, ms)
    }

    private static func secToVttTime(_ t: Double) -> String {
        let tt = max(0, t)
        var ms = Int((tt * 1000).rounded())
        let h = ms / 3_600_000; ms %= 3_600_000
        let m = ms / 60_000; ms %= 60_000
        let s = ms / 1000; ms %= 1000
        return String(format: "%02d:%02d:%02d.%03d", h, m, s, ms)
    }

    private static func segmentsList(_ r: TranscriptionResult) -> [TranscriptionResult.Segment] {
        r.segments ?? []
    }

    static func plainText(from r: TranscriptionResult) -> String {
        if let t = r.text?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty { return t }
        let parts = segmentsList(r).compactMap { $0.text?.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        return parts.joined(separator: "\n")
    }

    static func toSrt(from r: TranscriptionResult) -> String {
        let segs = segmentsList(r)
        if segs.isEmpty {
            let txt = plainText(from: r)
            guard !txt.isEmpty else { return "" }
            return "1\n\(secToSrtTime(0)) --> \(secToSrtTime(10))\n\(txt)\n"
        }
        var lines: [String] = []
        for (i, seg) in segs.enumerated() {
            var end = seg.end; let start = seg.start
            if end <= start { end = start + 0.02 }
            let text = (seg.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            lines.append("\(i + 1)")
            lines.append("\(secToSrtTime(start)) --> \(secToSrtTime(end))")
            lines.append(text)
            lines.append("")
        }
        return lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines) + "\n"
    }

    static func toVtt(from r: TranscriptionResult) -> String {
        let segs = segmentsList(r)
        if segs.isEmpty {
            let txt = plainText(from: r)
            if txt.isEmpty { return "WEBVTT\n\n" }
            return "WEBVTT\n\n\(secToVttTime(0)) --> \(secToVttTime(10))\n\(txt)\n"
        }
        var lines = ["WEBVTT", ""]
        for seg in segs {
            var end = seg.end; let start = seg.start
            if end <= start { end = start + 0.02 }
            let text = (seg.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            lines.append("\(secToVttTime(start)) --> \(secToVttTime(end))")
            lines.append(text)
            lines.append("")
        }
        return lines.joined(separator: "\n")
    }

    static func content(from r: TranscriptionResult, format: ExportFormat) -> String {
        switch format {
        case .txt: plainText(from: r)
        case .srt: toSrt(from: r)
        case .vtt: toVtt(from: r)
        }
    }
}
