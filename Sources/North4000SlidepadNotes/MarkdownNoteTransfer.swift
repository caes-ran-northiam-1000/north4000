import Foundation

struct ImportedMarkdownNote: Sendable {
    let title: String
    let body: String
}

struct ExportedMarkdownNote: Sendable {
    let folderID: UUID
    let folderName: String
    let title: String
    let body: String
}

enum MarkdownNoteTransferError: LocalizedError {
    case noNotesToExport
    case noMarkdownFiles
    case unsupportedFile(URL)
    case archiveFailed(String)

    var errorDescription: String? {
        switch self {
        case .noNotesToExport:
            return "There are no notes to export."
        case .noMarkdownFiles:
            return "No Markdown files were found in the selected location."
        case .unsupportedFile(let url):
            return "\(url.lastPathComponent) is not a Markdown file."
        case .archiveFailed(let message):
            return "Could not create the ZIP archive: \(message)"
        }
    }
}

enum MarkdownNoteTransfer {
    static func importMarkdown(from locations: [URL]) throws -> [ImportedMarkdownNote] {
        var imported: [ImportedMarkdownNote] = []
        var seenPaths = Set<String>()

        for location in locations {
            let files = try withSecurityScope(for: location) {
                try markdownFiles(at: location)
            }

            for file in files {
                guard seenPaths.insert(file.standardizedFileURL.path).inserted else { continue }
                let body = try withSecurityScope(for: location) {
                    try String(contentsOf: file, encoding: .utf8)
                }
                imported.append(ImportedMarkdownNote(
                    title: file.deletingPathExtension().lastPathComponent,
                    body: body
                ))
            }
        }

        guard !imported.isEmpty else { throw MarkdownNoteTransferError.noMarkdownFiles }
        return imported
    }

    static func exportZip(notes: [ExportedMarkdownNote], to destination: URL) throws {
        guard !notes.isEmpty else { throw MarkdownNoteTransferError.noNotesToExport }

        let fileManager = FileManager.default
        let temporaryRoot = fileManager.temporaryDirectory
            .appendingPathComponent("north4000-markdown-\(UUID().uuidString)", isDirectory: true)
        let contentRoot = temporaryRoot.appendingPathComponent("notes", isDirectory: true)
        let archiveURL = temporaryRoot.appendingPathComponent("notes.zip")

        try fileManager.createDirectory(at: contentRoot, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: temporaryRoot) }

        let groupedNotes = Dictionary(grouping: notes, by: \.folderID)
        var usedFolderNames = Set<String>()

        for folderID in groupedNotes.keys.sorted(by: { $0.uuidString < $1.uuidString }) {
            guard let folderNotes = groupedNotes[folderID],
                  let folderName = folderNotes.first?.folderName else { continue }
            let directoryName = uniqueComponent(folderName, used: &usedFolderNames)
            let folderURL = contentRoot.appendingPathComponent(directoryName, isDirectory: true)
            try fileManager.createDirectory(at: folderURL, withIntermediateDirectories: true)

            var usedFileNames = Set<String>()
            for note in folderNotes.sorted(by: { $0.title.localizedStandardCompare($1.title) == .orderedAscending }) {
                let fileName = uniqueComponent(note.title, used: &usedFileNames)
                let fileURL = folderURL.appendingPathComponent(fileName).appendingPathExtension("md")
                try note.body.write(to: fileURL, atomically: true, encoding: .utf8)
            }
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
        process.arguments = ["-q", "-r", archiveURL.path, "."]
        process.currentDirectoryURL = contentRoot
        process.standardOutput = FileHandle.nullDevice
        let errorPipe = Pipe()
        process.standardError = errorPipe

        try process.run()
        let errorData = errorPipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            let message = String(data: errorData, encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let reason = message.flatMap { $0.isEmpty ? nil : $0 }
                ?? "zip exited with status \(process.terminationStatus)"
            throw MarkdownNoteTransferError.archiveFailed(reason)
        }

        let archiveData = try Data(contentsOf: archiveURL)
        try archiveData.write(to: destination, options: .atomic)
    }

    private static func markdownFiles(at location: URL) throws -> [URL] {
        let values = try location.resourceValues(forKeys: [.isDirectoryKey])
        if values.isDirectory == true {
            guard let enumerator = FileManager.default.enumerator(
                at: location,
                includingPropertiesForKeys: [.isRegularFileKey],
                options: [.skipsHiddenFiles, .skipsPackageDescendants]
            ) else {
                throw CocoaError(.fileReadUnknown, userInfo: [NSFilePathErrorKey: location.path])
            }
            var files: [URL] = []
            for case let url as URL in enumerator where isMarkdown(url) {
                if try url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true {
                    files.append(url)
                }
            }
            return files.sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
        }

        guard isMarkdown(location) else { throw MarkdownNoteTransferError.unsupportedFile(location) }
        return [location]
    }

    private static func isMarkdown(_ url: URL) -> Bool {
        ["md", "markdown", "mdown"].contains(url.pathExtension.lowercased())
    }

    private static func uniqueComponent(_ value: String, used: inout Set<String>) -> String {
        let separators = CharacterSet(charactersIn: "/\\:").union(.controlCharacters)
        let cleaned = value.components(separatedBy: separators)
            .joined(separator: "-")
            .trimmingCharacters(in: CharacterSet(charactersIn: ". "))
        let base = String((cleaned.isEmpty ? "Untitled" : cleaned).prefix(100))

        var candidate = base
        var suffix = 2
        while !used.insert(candidate.lowercased()).inserted {
            candidate = "\(base) (\(suffix))"
            suffix += 1
        }
        return candidate
    }

    private static func withSecurityScope<T>(for url: URL, operation: () throws -> T) rethrows -> T {
        let accessGranted = url.startAccessingSecurityScopedResource()
        defer {
            if accessGranted { url.stopAccessingSecurityScopedResource() }
        }
        return try operation()
    }
}
