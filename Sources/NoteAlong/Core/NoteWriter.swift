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
        let filename = Self.safeFilename(for: session.date)
        let url = dir.appendingPathComponent(filename)

        let (lesson, previous, next) = Self.siblingContext(in: dir, filename: filename)

        var content = "# Lesson \(lesson) — \(session.displayTitle)\n\n"
        content += "> **Date:** \(stamp)  ·  **Duration:** \(session.displayDuration)  ·  **Model:** \(session.model)  ·  **Lesson:** \(lesson)\n"
        if let previous { content += "> **Previous:** \(Self.wikiLink(previous))\n" }
        if let next { content += "> **Next:** \(Self.wikiLink(next))\n" }
        content += "\n"

        if let summary {
            content += "---\n\n## Key Points\n\n"
            content += summary.keyPoints.isEmpty
                ? summary.rawMarkdown + "\n\n"
                : summary.keyPoints + "\n\n"

            if !summary.comprehensiveSummary.isEmpty {
                content += "## Comprehensive Summary\n\n\(summary.comprehensiveSummary)\n\n"
            }
            if !summary.glossary.isEmpty {
                content += "## Glossary\n\n\(summary.glossary)\n\n"
            }
            if !summary.codeSnippets.isEmpty {
                content += "## Code Snippets\n\n\(summary.codeSnippets)\n\n"
            }
            if !summary.exercises.isEmpty {
                content += "## Exercises / Quizzes\n\n\(summary.exercises)\n\n"
            }
            if !summary.readings.isEmpty {
                content += "## Readings\n\n\(summary.readings)\n\n"
            }
            if !summary.coveredLater.isEmpty {
                content += "## Covered Later\n\n\(summary.coveredLater)\n\n"
            }
        }

        content += "---\n\n## Transcript\n\n"
        for seg in segments {
            content += "[\(Self.timestamp(seg.start))] \(seg.text.trimmingCharacters(in: .whitespacesAndNewlines))\n"
        }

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

    /// Where this note lands among the other notes in the vault. Lesson numbers
    /// are assigned by chronological (filename) order, and Obsidian-style wiki
    /// links are produced for the previous/next note.
    static func siblingContext(in dir: URL, filename: String) -> (lesson: Int, previous: String?, next: String?) {
        var names = Set<String>()
        if let files = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) {
            for file in files {
                let name = file.lastPathComponent
                if name.hasPrefix("NoteAlong "), name.hasSuffix(".md") {
                    names.insert(name)
                }
            }
        }
        names.insert(filename)

        let sorted = names.sorted()
        guard let index = sorted.firstIndex(of: filename) else { return (1, nil, nil) }
        let lesson = index + 1
        let previous = index > 0 ? sorted[index - 1] : nil
        let next = index < sorted.count - 1 ? sorted[index + 1] : nil
        return (lesson, previous, next)
    }

    static func wikiLink(_ filename: String) -> String {
        "[[\(filename.replacingOccurrences(of: ".md", with: ""))]]"
    }
}
