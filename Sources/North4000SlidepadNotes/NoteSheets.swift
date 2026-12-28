import SwiftUI

// MARK: - In-Panel Preview (read-only, full markdown)

struct InPanelPreview: View {
    let noteID: UUID
    var onClose: () -> Void
    var onEdit: () -> Void

    @EnvironmentObject var store: NoteStore
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage("selectedTheme") private var themeRaw = AppTheme.system.rawValue
    @AppStorage("markdownFontSize") private var fontSize = 15.0

    var body: some View {
        let theme = notesTheme(themeRaw, colorScheme)
        let dark = notesIsDark(themeRaw, colorScheme)

        VStack(alignment: .leading, spacing: 16) {
            if let note = store.note(id: noteID) {
                HStack(alignment: .center, spacing: 12) {
                    Button(action: onClose) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(theme.primaryText)
                            .frame(width: 32, height: 32)
                            .background(
                                RoundedRectangle(cornerRadius: 8)
                                    .fill(theme.cardBackground)
                                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(theme.cardBorder, lineWidth: 1))
                            )
                    }
                    .buttonStyle(.plain)
                    .help("Back to notes")

                    VStack(alignment: .leading, spacing: 4) {
                        Text("PREVIEW")
                            .appFont(10, .semibold)
                            .tracking(2.5)
                            .foregroundStyle(theme.accent)
                        Text(note.displayTitle)
                            .appFont(22, .bold)
                            .foregroundStyle(theme.primaryText)
                            .lineLimit(1)
                    }
                    Spacer()
                    Button("Edit", action: onEdit)
                        .buttonStyle(.bordered)
                        .keyboardShortcut("e", modifiers: .command)
                }

                MarkdownWebView(markdown: note.body, dark: dark, fontSize: fontSize)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(18)
                    .background(RoundedRectangle(cornerRadius: 18).fill(theme.cardBackground))

                Text("Updated \(note.updatedAt.formatted(date: .abbreviated, time: .shortened))")
                    .appFont(11)
                    .foregroundStyle(theme.tertiaryText)
            } else {
                Text("This note no longer exists.")
                    .appFont(15)
                    .foregroundStyle(theme.secondaryText)
                Button("Close") { onClose() }
            }
        }
        .padding(22)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.canvas)
    }
}

// MARK: - In-Panel Editor (markdown on the left, live preview on the right)

struct InPanelEditor: View {
    let noteID: UUID
    var onClose: () -> Void

    @EnvironmentObject var store: NoteStore
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage("selectedTheme") private var themeRaw = AppTheme.system.rawValue
    @AppStorage("markdownFontSize") private var fontSize = 15.0

    @State private var title = ""
    @State private var text = ""
    @State private var previewText = ""
    @State private var loaded = false
    @State private var saveTask: Task<Void, Never>?

    var body: some View {
        let theme = notesTheme(themeRaw, colorScheme)
        let dark = notesIsDark(themeRaw, colorScheme)

        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Button(action: onClose) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(theme.primaryText)
                        .frame(width: 32, height: 32)
                        .background(
                            RoundedRectangle(cornerRadius: 8)
                                .fill(theme.cardBackground)
                                .overlay(RoundedRectangle(cornerRadius: 8).stroke(theme.cardBorder, lineWidth: 1))
                        )
                }
                .buttonStyle(.plain)
                .help("Back to notes")

                TextField("Title", text: $title)
                    .textFieldStyle(.plain)
                    .appFont(24, .bold)
                    .foregroundStyle(theme.primaryText)
                Spacer()
            }

            HStack(alignment: .top, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    paneLabel("MARKDOWN", theme)
                    TextEditor(text: $text)
                        .font(.system(size: fontSize - 1, design: .monospaced))
                        .foregroundStyle(theme.primaryText)
                        .scrollContentBackground(.hidden)
                        .padding(10)
                        .background(RoundedRectangle(cornerRadius: 14).fill(theme.cardBackground))
                }
                VStack(alignment: .leading, spacing: 6) {
                    paneLabel("PREVIEW", theme)
                    MarkdownWebView(markdown: previewText, dark: dark, fontSize: fontSize)
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: 14).fill(theme.cardBackground))
                }
            }
            .frame(maxHeight: .infinity)

            Text("\(wordCount) words · saved automatically")
                .appFont(11)
                .foregroundStyle(theme.tertiaryText)
        }
        .padding(22)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.canvas)
        .onAppear(perform: load)
        .onChange(of: title) { _ in scheduleSave() }
        .onChange(of: text) { _ in scheduleSave() }
        .onDisappear {
            guard loaded else { return }
            saveTask?.cancel()
            store.update(noteID, title: title, body: text)
        }
    }

    private var wordCount: Int {
        text.split { $0.isWhitespace || $0.isNewline }.count
    }

    private func paneLabel(_ label: String, _ theme: ThemeColors) -> some View {
        Text(label)
            .appFont(10, .semibold)
            .tracking(2)
            .foregroundStyle(theme.tertiaryText)
    }

    private func load() {
        guard let note = store.note(id: noteID) else { return }
        title = note.title
        text = note.body
        previewText = note.body
        loaded = true
    }

    /// Debounced: saves and re-renders the preview 350 ms after the last keystroke.
    private func scheduleSave() {
        guard loaded else { return }
        saveTask?.cancel()
        let t = title
        let b = text
        let id = noteID
        saveTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 350_000_000)
            guard !Task.isCancelled else { return }
            store.update(id, title: t, body: b)
            previewText = b
        }
    }
}

// MARK: - Preview (read-only, full markdown)

struct NotePreviewSheet: View {
    let noteID: UUID
    var onEdit: () -> Void

    @EnvironmentObject var store: NoteStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage("selectedTheme") private var themeRaw = AppTheme.system.rawValue
    @AppStorage("markdownFontSize") private var fontSize = 15.0

    var body: some View {
        let theme = notesTheme(themeRaw, colorScheme)
        let dark = notesIsDark(themeRaw, colorScheme)

        VStack(alignment: .leading, spacing: 16) {
            if let note = store.note(id: noteID) {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("PREVIEW")
                            .appFont(10, .semibold)
                            .tracking(2.5)
                            .foregroundStyle(theme.accent)
                        Text(note.displayTitle)
                            .appFont(22, .bold)
                            .foregroundStyle(theme.primaryText)
                            .lineLimit(1)
                    }
                    Spacer()
                    Button("Edit", action: onEdit)
                        .buttonStyle(.bordered)
                        .keyboardShortcut("e", modifiers: .command)
                    Button("Done") { dismiss() }
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut(.defaultAction)
                }

                MarkdownWebView(markdown: note.body, dark: dark, fontSize: fontSize)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(18)
                    .background(RoundedRectangle(cornerRadius: 18).fill(theme.cardBackground))

                Text("Updated \(note.updatedAt.formatted(date: .abbreviated, time: .shortened))")
                    .appFont(11)
                    .foregroundStyle(theme.tertiaryText)
            } else {
                Text("This note no longer exists.")
                    .appFont(15)
                    .foregroundStyle(theme.secondaryText)
                Button("Close") { dismiss() }
            }
        }
        .padding(22)
        .frame(minWidth: 560, idealWidth: 720, maxWidth: .infinity,
               minHeight: 520, idealHeight: 640, maxHeight: .infinity)
        .background(theme.canvas)
    }
}

// MARK: - Editor (markdown on the left, live preview on the right)

struct NoteEditorSheet: View {
    let noteID: UUID

    @EnvironmentObject var store: NoteStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage("selectedTheme") private var themeRaw = AppTheme.system.rawValue
    @AppStorage("markdownFontSize") private var fontSize = 15.0

    @State private var title = ""
    @State private var text = ""
    @State private var previewText = ""
    @State private var loaded = false
    @State private var saveTask: Task<Void, Never>?

    var body: some View {
        let theme = notesTheme(themeRaw, colorScheme)
        let dark = notesIsDark(themeRaw, colorScheme)

        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                TextField("Title", text: $title)
                    .textFieldStyle(.plain)
                    .appFont(24, .bold)
                    .foregroundStyle(theme.primaryText)
                Spacer()
                Button("Done") { dismiss() }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
            }

            HStack(alignment: .top, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    paneLabel("MARKDOWN", theme)
                    TextEditor(text: $text)
                        .font(.system(size: fontSize - 1, design: .monospaced))
                        .foregroundStyle(theme.primaryText)
                        .scrollContentBackground(.hidden)
                        .padding(10)
                        .background(RoundedRectangle(cornerRadius: 14).fill(theme.cardBackground))
                }
                VStack(alignment: .leading, spacing: 6) {
                    paneLabel("PREVIEW", theme)
                    MarkdownWebView(markdown: previewText, dark: dark, fontSize: fontSize)
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: 14).fill(theme.cardBackground))
                }
            }
            .frame(maxHeight: .infinity)

            Text("\(wordCount) words · saved automatically")
                .appFont(11)
                .foregroundStyle(theme.tertiaryText)
        }
        .padding(22)
        .frame(minWidth: 560, idealWidth: 920, maxWidth: .infinity,
               minHeight: 480, idealHeight: 660, maxHeight: .infinity)
        .background(theme.canvas)
        .onAppear(perform: load)
        .onChange(of: title) { _ in scheduleSave() }
        .onChange(of: text) { _ in scheduleSave() }
        .onDisappear {
            guard loaded else { return }
            saveTask?.cancel()
            store.update(noteID, title: title, body: text)
        }
    }

    private var wordCount: Int {
        text.split { $0.isWhitespace || $0.isNewline }.count
    }

    private func paneLabel(_ label: String, _ theme: ThemeColors) -> some View {
        Text(label)
            .appFont(10, .semibold)
            .tracking(2)
            .foregroundStyle(theme.tertiaryText)
    }

    private func load() {
        guard let note = store.note(id: noteID) else { return }
        title = note.title
        text = note.body
        previewText = note.body
        loaded = true
    }

    /// Debounced: saves and re-renders the preview 350 ms after the last keystroke.
    private func scheduleSave() {
        guard loaded else { return }
        saveTask?.cancel()
        let t = title
        let b = text
        let id = noteID
        saveTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 350_000_000)
            guard !Task.isCancelled else { return }
            store.update(id, title: t, body: b)
            previewText = b
        }
    }
}

// MARK: - Settings

struct NotesSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage("panelWidth") private var panelWidth: Double = 460
    @AppStorage("markdownFontSize") private var fontSize: Double = 15
    @AppStorage("selectedTheme") private var themeRaw = AppTheme.system.rawValue

    var body: some View {
        let theme = notesTheme(themeRaw, colorScheme)

        VStack(alignment: .leading, spacing: 24) {
            HStack {
                Text("Settings")
                    .appFont(24, .bold)
                    .foregroundStyle(theme.primaryText)
                Spacer()
                Button("Done") { dismiss() }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
            }

            section("Panel width", theme) {
                HStack {
                    Text("\(Int(panelWidth)) pt")
                        .appFont(15, .semibold)
                        .foregroundStyle(theme.primaryText)
                    Spacer()
                    Button("Reset") { panelWidth = 460 }
                        .buttonStyle(.bordered)
                }
                Slider(value: $panelWidth, in: 420...1200, step: 10)
                HStack {
                    Text("420 pt").appFont(11).foregroundStyle(theme.tertiaryText)
                    Spacer()
                    Text("1200 pt").appFont(11).foregroundStyle(theme.tertiaryText)
                }
            }

            section("Text size", theme) {
                HStack {
                    Text("\(Int(fontSize)) pt")
                        .appFont(15, .semibold)
                        .foregroundStyle(theme.primaryText)
                    Spacer()
                }
                Slider(value: $fontSize, in: 11...24, step: 1)
            }

            section("Theme", theme) {
                Picker("Theme", selection: $themeRaw) {
                    ForEach(AppTheme.allCases) { option in
                        Text(option.displayName).tag(option.rawValue)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }

            Spacer(minLength: 0)
        }
        .padding(24)
        .frame(width: 480, height: 480)
        .background(theme.canvas)
    }

    @ViewBuilder
    private func section<Content: View>(_ title: String, _ theme: ThemeColors,
                                        @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title.uppercased())
                .appFont(11, .semibold)
                .tracking(2)
                .foregroundStyle(theme.accent)
            content()
        }
    }
}
