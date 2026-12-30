import Foundation
import SwiftUI

/// Theme helpers shared by every notes view.
func notesIsDark(_ raw: String, _ scheme: ColorScheme) -> Bool {
    (AppTheme(rawValue: raw)?.colorScheme ?? scheme) == .dark
}

func notesTheme(_ raw: String, _ scheme: ColorScheme) -> ThemeColors {
    ThemeColors.theme(for: notesIsDark(raw, scheme) ? ColorScheme.dark : ColorScheme.light)
}

@MainActor
final class NoteStore: ObservableObject {
    @Published private(set) var folders: [Folder] = []
    @Published private(set) var notes: [Note] = []
    @Published var currentFolderID: UUID = UUID()
    @Published var searchText: String = ""

    private let url: URL

    private struct Snapshot: Codable {
        var folders: [Folder]
        var notes: [Note]
    }

    init() {
        let base = FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("com.north4000.slidepadnotes", isDirectory: true)
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        url = base.appendingPathComponent("data.json")
        load()
        if folders.isEmpty {
            let first = Folder(name: "Personal")
            folders = [first]
            currentFolderID = first.id
            save()
        }
    }

    // MARK: Persistence

    private func load() {
        guard let data = try? Data(contentsOf: url),
              let snap = try? JSONDecoder().decode(Snapshot.self, from: data),
              !snap.folders.isEmpty else { return }
        folders = snap.folders
        notes = snap.notes
        currentFolderID = folders[0].id
    }

    func save() {
        let snap = Snapshot(folders: folders, notes: notes)
        guard let data = try? JSONEncoder().encode(snap) else { return }
        try? data.write(to: url, options: .atomic)
    }

    // MARK: Queries

    var currentFolder: Folder? { folders.first { $0.id == currentFolderID } }

    func count(in folderID: UUID) -> Int {
        notes.reduce(0) { $0 + ($1.folderID == folderID ? 1 : 0) }
    }

    func note(id: UUID) -> Note? { notes.first { $0.id == id } }

    /// Notes in the current folder, filtered by search, pinned first, then newest.
    var visibleNotes: [Note] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return notes
            .filter { note in
                guard note.folderID == currentFolderID else { return false }
                guard !q.isEmpty else { return true }
                return note.title.lowercased().contains(q) || note.body.lowercased().contains(q)
            }
            .sorted { a, b in
                if a.isPinned != b.isPinned { return a.isPinned }
                return a.updatedAt > b.updatedAt
            }
    }

    // MARK: Notes

    @discardableResult
    func addNote() -> Note {
        let note = Note(folderID: currentFolderID)
        notes.insert(note, at: 0)
        save()
        return note
    }

    /// Only writes (and bumps `updatedAt`) when something actually changed.
    func update(_ id: UUID, title: String? = nil, body: String? = nil, pinned: Bool? = nil) {
        guard let i = notes.firstIndex(where: { $0.id == id }) else { return }
        var changed = false
        if let t = title, t != notes[i].title { notes[i].title = t; changed = true }
        if let b = body, b != notes[i].body { notes[i].body = b; changed = true }
        if let p = pinned, p != notes[i].isPinned { notes[i].isPinned = p; changed = true }
        guard changed else { return }
        notes[i].updatedAt = Date()
        save()
    }

    /// Removes the notes and returns them so the caller can offer undo.
    func delete(_ ids: Set<UUID>) -> [Note] {
        let removed = notes.filter { ids.contains($0.id) }
        notes.removeAll { ids.contains($0.id) }
        save()
        return removed
    }

    func restore(_ items: [Note]) {
        let existing = Set(notes.map(\.id))
        notes.append(contentsOf: items.filter { !existing.contains($0.id) })
        save()
    }

    @discardableResult
    func importMarkdown(_ imported: [ImportedMarkdownNote]) -> Int {
        guard !imported.isEmpty else { return 0 }
        let newNotes = imported.map {
            Note(title: $0.title, body: $0.body, folderID: currentFolderID)
        }
        notes.insert(contentsOf: newNotes, at: 0)
        save()
        return newNotes.count
    }

    // MARK: Folders

    @discardableResult
    func addFolder(named name: String) -> Folder? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let folder = Folder(name: trimmed)
        folders.append(folder)
        currentFolderID = folder.id
        save()
        return folder
    }

    /// Deletes a folder. Its notes move to the first remaining folder. The last folder can't be deleted.
    func deleteFolder(_ id: UUID) {
        guard folders.count > 1 else { return }
        folders.removeAll { $0.id == id }
        let fallback = folders[0].id
        for i in notes.indices where notes[i].folderID == id {
            notes[i].folderID = fallback
        }
        if currentFolderID == id { currentFolderID = fallback }
        save()
    }
}
