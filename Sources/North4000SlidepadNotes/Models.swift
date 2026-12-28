import Foundation

struct Folder: Identifiable, Codable, Hashable {
    let id: UUID
    var name: String

    init(name: String) {
        self.id = UUID()
        self.name = name
    }
}

struct Note: Identifiable, Codable, Hashable {
    let id: UUID
    var title: String
    var body: String
    var folderID: UUID
    var isPinned: Bool
    let createdAt: Date
    var updatedAt: Date

    init(title: String = "", body: String = "", folderID: UUID) {
        self.id = UUID()
        self.title = title
        self.body = body
        self.folderID = folderID
        self.isPinned = false
        self.createdAt = Date()
        self.updatedAt = Date()
    }

    /// Explicit title, else the first line of the body, else a placeholder.
    var displayTitle: String {
        let explicit = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !explicit.isEmpty { return explicit }
        let firstLine = body.split(separator: "\n").first.map {
            $0.trimmingCharacters(in: CharacterSet(charactersIn: "# \t"))
        } ?? ""
        return firstLine.isEmpty ? "Untitled note" : firstLine
    }
}

/// Lightweight handle so SwiftUI sheets can be driven by a note id.
struct NoteRef: Identifiable {
    let id: UUID
}
