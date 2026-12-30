import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct ContentView: View {
    @EnvironmentObject var store: NoteStore
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage("selectedTheme") private var themeRaw = AppTheme.system.rawValue
    @AppStorage("notesViewMode") private var viewModeRaw = "list"
    @AppStorage("notesSidebarOpen") private var sidebarOpen = false

    @State private var selecting = false
    @State private var selected: Set<UUID> = []
    @State private var confirmDelete = false
    @State private var previewNoteID: UUID?
    @State private var editNoteID: UUID?
    @State private var showingSettings = false
    @State private var lastDeleted: [Note] = []
    @State private var showUndo = false
    @State private var undoTask: Task<Void, Never>?
    @State private var transferMessage: String?

    private var theme: ThemeColors { notesTheme(themeRaw, colorScheme) }
    private var dark: Bool { notesIsDark(themeRaw, colorScheme) }
    private var isGrid: Bool { viewModeRaw == "grid" }
    private let outerRadius: CGFloat = 24
    private let rim: CGFloat = 6
    private var innerShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: outerRadius - rim, style: .continuous)
    }
    /// The rail color is both the leading rail and the panel's outer frame.
    private var rail: Color { dark ? Color(white: 0.2) : Color(white: 0.72) }

    var body: some View {
        ZStack(alignment: .leading) {
            rail

            HStack(spacing: 0) {
                RailView(
                    rail: rail,
                    sidebarOpen: $sidebarOpen,
                    onSettings: { showingSettings = true }
                )

                ZStack(alignment: .leading) {
                    mainContent
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(
                            LinearGradient(colors: [theme.canvasGradientStart, theme.canvasGradientEnd],
                                         startPoint: .top, endPoint: .bottom)
                        )

                    if sidebarOpen {
                        SidebarView(theme: theme)
                            .shadow(color: .black.opacity(0.22), radius: 18, x: 6, y: 0)
                            .transition(.move(edge: .leading).combined(with: .opacity))
                            .zIndex(2)
                    }
                }
                .clipShape(innerShape)
                .overlay {
                    if previewNoteID == nil && editNoteID == nil {
                        innerShape
                            .strokeBorder(Color.black.opacity(dark ? 0.35 : 0.10), lineWidth: 1)
                            .allowsHitTesting(false)
                    }
                }
                .padding([.top, .bottom, .trailing], rim)
            }
        }
        .overlay(alignment: .bottom) { undoBar }
        .animation(.easeInOut(duration: 0.3), value: sidebarOpen)
        .animation(.easeOut(duration: 0.25), value: showUndo)
        .preferredColorScheme(AppTheme(rawValue: themeRaw)?.colorScheme)
        .sheet(isPresented: $showingSettings) {
            NotesSettingsView(
                transferMessage: $transferMessage,
                onImportFiles: chooseMarkdownFiles,
                onImportFolder: chooseMarkdownFolder,
                onExport: exportAllNotes
            )
        }
        .confirmationDialog(
            "Delete \(selected.count) selected note\(selected.count == 1 ? "" : "s")?",
            isPresented: $confirmDelete,
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) { deleteNotes(selected) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("You can undo this for a few seconds afterwards.")
        }
    }

    private func chooseMarkdownFiles() {
        let picker = NSOpenPanel()
        picker.title = "Import Markdown Files"
        picker.prompt = "Import"
        picker.allowedContentTypes = [
            UTType(filenameExtension: "md") ?? .plainText,
            UTType(filenameExtension: "markdown") ?? .plainText,
            UTType(filenameExtension: "mdown") ?? .plainText
        ]
        picker.allowsMultipleSelection = true
        picker.canChooseDirectories = false
        picker.canChooseFiles = true
        picker.begin { response in
            guard response == .OK else { return }
            importMarkdown(from: picker.urls)
        }
    }

    private func chooseMarkdownFolder() {
        let picker = NSOpenPanel()
        picker.title = "Import Markdown Folder"
        picker.prompt = "Import"
        picker.allowsMultipleSelection = true
        picker.canChooseDirectories = true
        picker.canChooseFiles = false
        picker.begin { response in
            guard response == .OK else { return }
            importMarkdown(from: picker.urls)
        }
    }

    private func importMarkdown(from locations: [URL]) {
        Task { @MainActor in
            do {
                let imported = try await Task.detached(priority: .userInitiated) {
                    try MarkdownNoteTransfer.importMarkdown(from: locations)
                }.value
                let count = store.importMarkdown(imported)
                transferMessage = "Imported \(count) Markdown notes into \(store.currentFolder?.name ?? "the current folder")."
            } catch {
                transferMessage = error.localizedDescription
            }
        }
    }

    private func exportAllNotes() {
        guard !store.notes.isEmpty else {
            transferMessage = "There are no notes to export."
            return
        }

        let folderNames = Dictionary(uniqueKeysWithValues: store.folders.map { ($0.id, $0.name) })
        let notes = store.notes.map {
            ExportedMarkdownNote(
                folderID: $0.folderID,
                folderName: folderNames[$0.folderID] ?? "Unfiled",
                title: $0.displayTitle,
                body: $0.body
            )
        }
        let saver = NSSavePanel()
        saver.title = "Export All Notes"
        saver.prompt = "Export"
        saver.nameFieldStringValue = "North4000 Notes.zip"
        saver.allowedContentTypes = [.zip]
        saver.begin { response in
            guard response == .OK, let destination = saver.url else { return }
            Task { @MainActor in
                do {
                    try await Task.detached(priority: .userInitiated) {
                        try MarkdownNoteTransfer.exportZip(notes: notes, to: destination)
                    }.value
                    transferMessage = "Exported \(notes.count) notes to \(destination.lastPathComponent)."
                } catch {
                    transferMessage = error.localizedDescription
                }
            }
        }
    }

    // MARK: Main content

    @ViewBuilder
    private var mainContent: some View {
        if let previewID = previewNoteID {
            InPanelPreview(noteID: previewID, onClose: {
                withAnimation(.easeInOut(duration: 0.25)) {
                    previewNoteID = nil
                }
            }, onEdit: {
                withAnimation(.easeInOut(duration: 0.25)) {
                    previewNoteID = nil
                    editNoteID = previewID
                }
            })
            .environmentObject(store)
        } else if let editID = editNoteID {
            InPanelEditor(noteID: editID, onClose: {
                withAnimation(.easeInOut(duration: 0.25)) {
                    editNoteID = nil
                }
            })
            .environmentObject(store)
        } else {
            mainColumn
        }
    }

    // MARK: Main column

    private var mainColumn: some View {
        VStack(alignment: .leading, spacing: 18) {
            header
            actionBar
            if store.visibleNotes.isEmpty {
                emptyState
            } else {
                notesScroll
            }
        }
        .padding(.horizontal, 22)
        .padding(.top, 22)
        .padding(.bottom, 14)
    }

    private var header: some View {
        HStack(alignment: .bottom, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text("NORTH4000 SLIDEPAD")
                    .appFont(10, .semibold)
                    .tracking(2.5)
                    .foregroundStyle(theme.accent)
                Text("Notes")
                    .appFont(30, .bold)
                    .foregroundStyle(theme.primaryText)
            }
            Spacer(minLength: 8)
            viewToggle
            folderPill
        }
    }

    /// Opens and closes the folder drawer. Shows the current folder name.
    private var folderPill: some View {
        Button {
            withAnimation(.easeInOut(duration: 0.3)) { sidebarOpen.toggle() }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "folder.fill")
                    .font(.system(size: 14))
                    .foregroundStyle(theme.accent)
                Text(store.currentFolder?.name ?? "Folder")
                    .appFont(14, .semibold)
                    .foregroundStyle(theme.primaryText)
                    .lineLimit(1)
                    .frame(maxWidth: 120, alignment: .leading)
                Image(systemName: sidebarOpen ? "chevron.left" : "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(theme.secondaryText)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(theme.cardBackground)
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(theme.cardBorder, lineWidth: 1))
            )
        }
        .buttonStyle(.plain)
        .help("Switch folder")
    }

    private var viewToggle: some View {
        HStack(spacing: 2) {
            ForEach(["list", "grid"], id: \.self) { mode in
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { viewModeRaw = mode }
                } label: {
                    Image(systemName: mode == "list" ? "list.bullet" : "square.grid.2x2")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(viewModeRaw == mode ? theme.primaryText : theme.tertiaryText)
                        .frame(width: 34, height: 28)
                        .background(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(viewModeRaw == mode ? theme.cardHover : Color.clear)
                        )
                }
                .buttonStyle(.plain)
                .help(mode == "list" ? "List view" : "Grid view (2 × 2)")
            }
        }
        .padding(3)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(theme.cardBackground))
    }

    // MARK: Action bar (create / delete flow)

    private var actionBar: some View {
        HStack(spacing: 10) {
            searchField
            Spacer(minLength: 4)
            if selecting {
                chip("All", icon: "checkmark.square") { toggleAll() }
                chip("Cancel", icon: "xmark") {
                    selecting = false
                    selected.removeAll()
                }
                chip("Delete \(selected.count)", icon: "trash.fill", tint: theme.danger) {
                    confirmDelete = true
                }
                .disabled(selected.isEmpty)
                .opacity(selected.isEmpty ? 0.45 : 1)
            } else {
                chip("Select", icon: "checkmark.circle") { selecting = true }
                Button(action: createNote) {
                    HStack(spacing: 6) {
                        Image(systemName: "plus")
                            .font(.system(size: 13, weight: .bold))
                        Text("New")
                            .appFont(13, .semibold)
                    }
                    .foregroundStyle(Color.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(
                        Capsule()
                            .fill(LinearGradient(colors: [theme.accentGradientStart, theme.accentGradientEnd],
                                                 startPoint: .topLeading, endPoint: .bottomTrailing))
                    )
                }
                .buttonStyle(.plain)
                .keyboardShortcut("n", modifiers: .command)
            }
        }
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 13))
                .foregroundStyle(theme.tertiaryText)
            TextField("Search notes", text: $store.searchText)
                .textFieldStyle(.plain)
                .appFont(14)
                .foregroundStyle(theme.primaryText)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .frame(minWidth: 90, maxWidth: 200)
        .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(theme.inputBackground))
    }

    private func chip(_ label: String, icon: String, tint: Color? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 12, weight: .semibold))
                Text(label).appFont(13, .semibold)
            }
            .foregroundStyle(tint ?? theme.primaryText)
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(theme.cardBackground)
                    .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(theme.cardBorder, lineWidth: 1))
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: Notes list / grid

    private var emptyState: some View {
        VStack(spacing: 12) {
            Spacer()
            Image(systemName: "note.text.badge.plus")
                .font(.system(size: 42))
                .foregroundStyle(theme.accent)
            Text(store.searchText.isEmpty ? "No notes in this folder yet" : "No notes match your search")
                .appFont(17, .semibold)
                .foregroundStyle(theme.primaryText)
            Text(store.searchText.isEmpty ? "Press New or ⌘N to write one." : "Try a different word.")
                .appFont(13)
                .foregroundStyle(theme.secondaryText)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    private var notesScroll: some View {
        let notes = store.visibleNotes
        return ScrollView(showsIndicators: false) {
            if isGrid {
                LazyVGrid(columns: [
                    GridItem(.flexible(), spacing: 12),
                    GridItem(.flexible(), spacing: 12)
                ], spacing: 12) {
                    cards(notes)
                }
            } else {
                LazyVStack(spacing: 14) {
                    cards(notes)
                }
            }
        }
        .padding(.bottom, 40)
    }

    @ViewBuilder
    private func cards(_ notes: [Note]) -> some View {
        ForEach(Array(notes.enumerated()), id: \.element.id) { index, note in
            NoteCard(
                note: note,
                index: index,
                grid: isGrid,
                selecting: selecting,
                isSelected: selected.contains(note.id),
                onToggle: { toggle(note.id) },
                onPreview: { withAnimation(.easeInOut(duration: 0.25)) { previewNoteID = note.id } },
                onEdit: { withAnimation(.easeInOut(duration: 0.25)) { editNoteID = note.id } },
                onDelete: { deleteNotes([note.id]) }
            )
        }
    }

    // MARK: Undo toast

    @ViewBuilder
    private var undoBar: some View {
        if showUndo {
            HStack(spacing: 12) {
                Image(systemName: "trash")
                Text("Deleted \(lastDeleted.count) note\(lastDeleted.count == 1 ? "" : "s")")
                    .appFont(13, .medium)
                Button("Undo") { undo() }
                    .buttonStyle(.plain)
                    .appFont(13, .bold)
                    .foregroundStyle(theme.accent)
            }
            .foregroundStyle(theme.primaryText)
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .background(
                Capsule()
                    .fill(theme.cardHover)
                    .overlay(Capsule().strokeBorder(theme.cardBorder, lineWidth: 1))
            )
            .shadow(color: .black.opacity(0.2), radius: 12, y: 4)
            .padding(.bottom, 18)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    // MARK: Actions

    private func createNote() {
        let note = store.addNote()
        selecting = false
        selected.removeAll()
        editNoteID = note.id
    }

    private func toggle(_ id: UUID) {
        if selected.contains(id) { selected.remove(id) } else { selected.insert(id) }
    }

    private func toggleAll() {
        let all = Set(store.visibleNotes.map(\.id))
        selected = selected == all ? [] : all
    }

    private func deleteNotes(_ ids: Set<UUID>) {
        let removed = store.delete(ids)
        guard !removed.isEmpty else { return }
        selected.subtract(ids)
        if selected.isEmpty { selecting = false }
        lastDeleted = removed
        undoTask?.cancel()
        withAnimation { showUndo = true }
        undoTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            if !Task.isCancelled {
                withAnimation { showUndo = false }
            }
        }
    }

    private func undo() {
        store.restore(lastDeleted)
        lastDeleted = []
        undoTask?.cancel()
        withAnimation { showUndo = false }
    }
}

// MARK: - Left rail

struct RailView: View {
    let rail: Color
    @Binding var sidebarOpen: Bool
    var onSettings: () -> Void
    @EnvironmentObject var panel: PanelController

    var body: some View {
        VStack(spacing: 12) {
            iconButton("chevron.right", help: "Folders", active: sidebarOpen) {
                withAnimation(.easeInOut(duration: 0.3)) { sidebarOpen.toggle() }
            }
            .rotationEffect(.degrees(sidebarOpen ? 180 : 0))

            Circle()
                .fill(Color.primary.opacity(0.45))
                .frame(width: 4, height: 4)

            ZStack(alignment: .bottomTrailing) {
                Image(systemName: "icloud.fill")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Color.primary.opacity(0.8))
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 6, weight: .semibold))
                    .foregroundStyle(Color.green)
                    .offset(x: 2, y: 1)
            }
            .frame(width: 26, height: 26)
            .help("All changes are saved")

            iconButton(panel.isPinned ? "pin.fill" : "pin", help: "Pin the panel", active: panel.isPinned) {
                panel.isPinned.toggle()
            }
            iconButton("gearshape.fill", help: "Settings") { onSettings() }
        }
        .padding(.vertical, 16)
        .frame(width: 38)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(rail)
    }

    private func iconButton(_ name: String, help: String, active: Bool = false,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: name)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Color.primary.opacity(0.8))
                .frame(width: 26, height: 26)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(active ? Color.primary.opacity(0.14) : Color.clear)
                )
        }
        .buttonStyle(.plain)
        .help(help)
    }
}

// MARK: - Folder drawer

struct SidebarView: View {
    let theme: ThemeColors
    @EnvironmentObject var store: NoteStore
    @State private var addingFolder = false
    @State private var newFolderName = ""
    @State private var folderToDelete: Folder?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("FOLDERS")
                .appFont(11, .semibold)
                .tracking(3)
                .foregroundStyle(theme.accent)

            ScrollView(showsIndicators: false) {
                VStack(spacing: 6) {
                    ForEach(store.folders) { folder in
                        folderRow(folder)
                    }
                }
            }

            if addingFolder {
                TextField("Folder name", text: $newFolderName)
                    .textFieldStyle(.plain)
                    .appFont(14)
                    .foregroundStyle(theme.primaryText)
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(theme.inputBackground))
                    .onSubmit { createFolder() }
            }

            Button {
                withAnimation { addingFolder.toggle() }
            } label: {
                Label("New folder", systemImage: "folder.badge.plus")
                    .appFont(14, .semibold)
                    .foregroundStyle(theme.accent)
            }
            .buttonStyle(.plain)
        }
        .padding(16)
        .frame(width: 240)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(theme.canvasGradientEnd)
        .overlay(alignment: .trailing) {
            Rectangle().fill(theme.cardBorder).frame(width: 1)
        }
        .confirmationDialog(
            "Delete “\(folderToDelete?.name ?? "")”?",
            isPresented: Binding(
                get: { folderToDelete != nil },
                set: { if !$0 { folderToDelete = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Delete folder", role: .destructive) {
                if let folder = folderToDelete { store.deleteFolder(folder.id) }
                folderToDelete = nil
            }
            Button("Cancel", role: .cancel) { folderToDelete = nil }
        } message: {
            Text("Its notes move to another folder.")
        }
    }

    private func folderRow(_ folder: Folder) -> some View {
        let active = store.currentFolderID == folder.id
        return Button {
            withAnimation(.easeInOut(duration: 0.25)) { store.currentFolderID = folder.id }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "folder.fill")
                    .font(.system(size: 14))
                    .foregroundStyle(theme.accent)
                Text(folder.name)
                    .appFont(14, active ? .semibold : .medium)
                    .lineLimit(1)
                Spacer()
                Text("\(store.count(in: folder.id))")
                    .appFont(12)
                    .foregroundStyle(theme.tertiaryText)
            }
            .foregroundStyle(active ? theme.primaryText : theme.secondaryText)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(active ? theme.cardHover : Color.clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button(role: .destructive) {
                folderToDelete = folder
            } label: {
                Label("Delete folder", systemImage: "trash")
            }
            .disabled(store.folders.count < 2)
        }
    }

    private func createFolder() {
        if store.addFolder(named: newFolderName) != nil {
            newFolderName = ""
            addingFolder = false
        }
    }
}
