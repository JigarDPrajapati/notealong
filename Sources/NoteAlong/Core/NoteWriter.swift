import Foundation

/// Writes Obsidian-friendly markdown notes into the user's vault.
struct NoteWriter {
    func write(
        session: NoteSession,
        segments: [TranscriptSegment],
        summary: Summarizer.SummaryResult?,
        into vaultURL: URL
    ) throws -> URL {
        let dir = vaultURL
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        let date = session.date
        let stamp = Self.isoStamp(date)

        var content = "# \(session.displayTitle)\n\n"
        content += "> **Date:** \(stamp)  ·  **Duration:** \(session.displayDuration)  ·  **Model:** \(session.model)\n\n"

        if let summary {
            content += "---\n\n## Key Points\n\n"
            content += summary.keyPoints.isEmpty
                ? summary.rawMarkdown + "\n\n"
                : summary.keyPoints + "\n\n"
            content += "## Full Summary\n\n\(summary.rawMarkdown)\n\n"
        }

        content += "---\n\n## Transcript\n\n"
        for seg in segments {
            content += "[\(Self.timestamp(seg.start))] \(seg.text.trimmingCharacters(in: .whitespacesAndNewlines))\n"
        }

        let filename = Self.safeFilename(for: session.date)
        let url = dir.appendingPathComponent(filename)
        try content.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    /// Filesystem-safe filename from the session date, e.g. `NoteAlong 2026-08-08 16-32-34.md`.
    static func safeFilename(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH-mm-ss"
        return "NoteAlong \(formatter.string(from: date)).md"
    }

    static func isoStamp(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter.string(from: date)
    }

    static func timestamp(_ seconds: Double) -> String {
        let total = Int(seconds.rounded())
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        if h > 0 { return String(format: "%d:%02d:%02d", h, m, s) }
        return String(format: "%02d:%02d", m, s)
    }
}
