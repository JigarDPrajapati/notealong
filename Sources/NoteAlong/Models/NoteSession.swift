import Foundation

struct NoteSession: Identifiable, Codable, Equatable {
    enum Status: String, Codable {
        case pending
        case summarizing
        case transcribed
        case summarized
        case failed
    }

    var id: UUID
    var date: Date
    var duration: TimeInterval
    var title: String
    var status: Status
    var model: String
    var audioURL: String?
    var transcriptURL: String?
    var noteURL: String?
    var errorMessage: String?

    var displayDate: String {
        date.formatted(date: .abbreviated, time: .shortened)
    }

    var displayDuration: String {
        let total = Int(duration.rounded())
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        if h > 0 { return String(format: "%d:%02d:%02d", h, m, s) }
        return String(format: "%d:%02d", m, s)
    }

    var displayTitle: String {
        title.isEmpty ? "Untitled recording" : title
    }
}
