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
        let keyPoints: String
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

        let timestamped = segments.map { "[\(Self.timestamp($0.start))] \($0.text)" }.joined(separator: "\n")
        let systemPrompt = """
        You are an expert study assistant. Given a timestamped transcript of an educational video, produce concise markdown notes with:

        ## Key Points
        A bulleted list of the most important takeaways, each tagged with its [mm:ss] timestamp.

        ## Glossary
        A markdown list of key terms/concepts introduced, each with a one-line definition. Format: `- **term**: definition`.

        ## Code Snippets
        Any code shown in the transcript, in fenced code blocks. Omit this section if there is none.

        Keep it tight, high-signal, and skimmable. Preserve technical details exactly.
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

        return SummaryResult(keyPoints: extractKeyPoints(from: content), rawMarkdown: content)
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

    private func extractKeyPoints(from markdown: String) -> String {
        let lines = markdown.components(separatedBy: .newlines)
        var points: [String] = []
        var capturing = false
        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("## ") {
                capturing = trimmed.localizedCaseInsensitiveContains("key point")
                continue
            }
            if capturing && trimmed.hasPrefix("- ") {
                points.append(trimmed)
            }
        }
        return points.joined(separator: "\n")
    }
}
