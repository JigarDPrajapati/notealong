import Foundation

/// Summarizes a timestamped transcript through any OpenAI-compatible chat endpoint
/// (Groq, OpenAI, Ollama, Hermes Agent, etc). Fails gracefully so notes still get
/// saved with just the transcript when the LLM is unreachable.
struct Summarizer {
    enum SummarizeError: LocalizedError {
        case notConfigured
        case http(Int)
        case badResponse
        case network(String)

        var errorDescription: String? {
            switch self {
            case .notConfigured:
                return "No LLM endpoint configured. Set base URL + model in Settings to enable summarization."
            case .http(let code):
                return "Summarization failed with HTTP \(code). Check your API key and model name."
            case .badResponse:
                return "Summarization returned an unreadable response."
            case .network(let message):
                return "Summarization failed: \(message)"
            }
        }
    }

    struct SummaryResult {
        let title: String?
        let keyPoints: String
        let comprehensiveSummary: String
        let glossary: String
        let codeSnippets: String
        let exercises: String
        let readings: String
        let coveredLater: String
        let rawMarkdown: String
    }

    let baseURL: String
    let apiKey: String
    let model: String

    var isConfigured: Bool {
        !baseURL.isEmpty && !model.isEmpty
    }

    func summarize(segments: [TranscriptSegment]) async throws -> SummaryResult {
        guard isConfigured else { throw SummarizeError.notConfigured }

        let timestamped = segments
            .map { "[\(Self.timestamp($0.start))] \($0.text)" }
            .joined(separator: "\n")

        let systemPrompt = """
        You are an expert study assistant. Given a timestamped transcript of an educational video, produce structured markdown notes.

        Format your ENTIRE reply exactly like this:

        Title: <concise topic title, 4-8 words>

        ## Key Points
        - <takeaway, [mm:ss]>
        - <takeaway, [mm:ss]>

        ## Comprehensive Summary
        <2-4 paragraphs of prose that thoroughly summarize the lesson and connect the ideas>

        ## Glossary
        - **term**: one-line definition

        ## Code Snippets
        <fenced code blocks for any code shown in the video; omit this section if there is none>

        ## Exercises / Quizzes
        - <any task, question, or quiz the instructor poses, [mm:ss]>

        ## Readings
        - <any book, paper, or reading referenced, including author(s) if known>

        ## Covered Later
        - <anything the instructor says will be covered in a later lesson or video, [mm:ss]>

        Rules:
        - Always include Title, Key Points, and Comprehensive Summary. Omit any other section that has no content.
        - Tag takeaways and events with their [mm:ss] timestamps.
        - Proofread the transcript as you go: fix common speech-to-text errors such as "Random Force" -> "Random Forest", "Hilfish" -> "Hilpisch", "West McKinney" -> "Wes McKinney", "NAND" -> "NaN", "Apple Sock" -> "Apple stock". When a word is genuinely uncertain, write it as [?] instead of guessing.
        - Preserve technical details exactly.
        """

        let userPrompt = "Transcript:\n\n\(timestamped)"

        let request = try makeRequest(systemPrompt: systemPrompt, userPrompt: userPrompt)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw SummarizeError.network("Invalid response")
        }
        guard (200..<300).contains(http.statusCode) else {
            throw SummarizeError.http(http.statusCode)
        }
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = json["choices"] as? [[String: Any]],
              let first = choices.first,
              let message = first["message"] as? [String: Any],
              let content = message["content"] as? String else {
            throw SummarizeError.badResponse
        }

        return makeResult(from: content)
    }

    // MARK: - Request building

    private func makeRequest(systemPrompt: String, userPrompt: String) throws -> URLRequest {
        guard let url = endpointURL() else { throw SummarizeError.notConfigured }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 90
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !apiKey.isEmpty {
            request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        }

        let body: [String: Any] = [
            "model": model,
            "temperature": 0.2,
            "messages": [
                ["role": "system", "content": systemPrompt],
                ["role": "user", "content": userPrompt],
            ],
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        return request
    }

    private func endpointURL() -> URL? {
        var base = baseURL
        if !base.hasSuffix("/") { base += "/" }
        if !base.contains("/chat/completions") { base += "chat/completions" }
        return URL(string: base)
    }

    // MARK: - Parsing

    static func timestamp(_ seconds: Double) -> String {
        let total = Int(seconds.rounded())
        let m = total / 60
        let s = total % 60
        return String(format: "%02d:%02d", m, s)
    }

    private func makeResult(from markdown: String) -> SummaryResult {
        var title: String?
        var sections: [String: String] = [:]

        var lines = markdown.components(separatedBy: .newlines)
        if let first = lines.first?.trimmingCharacters(in: .whitespaces),
           first.lowercased().hasPrefix("title:"),
           first.count > "Title:".count {
            title = first
                .replacingOccurrences(of: "Title:", with: "", options: .caseInsensitive)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if title?.isEmpty == false {
                lines.removeFirst()
            }
        }

        var currentHeader: String?
        var buffer: [String] = []

        func flush() {
            if let header = currentHeader {
                let body = buffer.joined(separator: "\n")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if !body.isEmpty {
                    sections[header] = body
                }
            }
            buffer = []
        }

        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("## ") {
                flush()
                currentHeader = trimmed
                    .replacingOccurrences(of: "## ", with: "")
                    .trimmingCharacters(in: .whitespaces)
            } else {
                buffer.append(line)
            }
        }
        flush()

        func body(matching keywords: [String]) -> String {
            for (header, body) in sections {
                let lower = header.lowercased()
                if keywords.contains(where: { lower.localizedCaseInsensitiveContains($0) }) {
                    return body
                }
            }
            return ""
        }

        let keyPoints = body(matching: ["key point"])
        let comprehensiveSummary = body(matching: ["comprehensive summary", "summary"])
        let glossary = body(matching: ["glossary"])
        let codeSnippets = body(matching: ["code snippet", "code"])
        let exercises = body(matching: ["exercise", "quiz"])
        let readings = body(matching: ["reading"])
        let coveredLater = body(matching: ["covered later", "later"])

        // If the model didn't follow the structure at all, fall back to treating
        // the whole response as raw markdown so the note still captures it.
        if keyPoints.isEmpty && comprehensiveSummary.isEmpty && title == nil {
            return SummaryResult(
                title: nil,
                keyPoints: markdown,
                comprehensiveSummary: "",
                glossary: "",
                codeSnippets: "",
                exercises: "",
                readings: "",
                coveredLater: "",
                rawMarkdown: markdown
            )
        }

        return SummaryResult(
            title: title,
            keyPoints: keyPoints,
            comprehensiveSummary: comprehensiveSummary,
            glossary: glossary,
            codeSnippets: codeSnippets,
            exercises: exercises,
            readings: readings,
            coveredLater: coveredLater,
            rawMarkdown: markdown
        )
    }
}
