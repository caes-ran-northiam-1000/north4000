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

            HStack(spacing: 14) {
                paneLabel("MARKDOWN", theme)
                    .frame(maxWidth: .infinity, alignment: .leading)
                paneLabel("PREVIEW", theme)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            HStack(alignment: .top, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    TextEditor(text: $text)
                        .font(.system(size: fontSize - 1, design: .monospaced))
                        .foregroundStyle(theme.primaryText)
                        .scrollContentBackground(.hidden)
                        .padding(10)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                VStack(alignment: .leading, spacing: 6) {
                    MarkdownWebView(markdown: previewText, dark: dark, fontSize: fontSize)
                        .padding(12)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(maxHeight: .infinity)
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
    @AppStorage("selectedTheme") private var themeRaw = AppTheme.system.rawValue
    @AppStorage("panelEdge") private var panelEdge = "right"
    @AppStorage("hoverToOpen") private var hoverToOpen = true
    @AppStorage("hotkeyEnabled") private var hotkeyEnabled = true

    @Binding var transferMessage: String?
    let onImportFiles: () -> Void
    let onImportFolder: () -> Void
    let onExport: () -> Void

    var body: some View {
        let theme = notesTheme(themeRaw, colorScheme)

        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Settings")
                            .appFont(30, .light)
                            .foregroundStyle(theme.primaryText)
                        Text("Customize your experience")
                            .appFont(14)
                            .foregroundStyle(theme.secondaryText)
                    }
                    Spacer()
                    Button("Done") { dismiss() }
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut(.defaultAction)
                }

                settingsCard("Appearance", theme: theme) {
                    VStack(spacing: 8) {
                        ForEach(AppTheme.allCases) { option in
                            appearanceRow(option, theme: theme)
                        }
                    }
                }

                FontSettingsSection(theme: theme)

                settingsCard("Side Panel", theme: theme) {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(spacing: 12) {
                            Text("Screen edge")
                                .appFont(13, .semibold)
                                .foregroundStyle(theme.primaryText)
                            Picker("Screen edge", selection: $panelEdge) {
                                Text("Right").tag("right")
                                Text("Left").tag("left")
                            }
                            .pickerStyle(.segmented)
                            .labelsHidden()
                        }

                        Toggle("Open when pointer touches the edge", isOn: $hoverToOpen)
                            .appFont(13, .medium)
                            .tint(theme.accent)

                        VStack(alignment: .leading, spacing: 6) {
                            Text("Width: \(Int(panelWidth)) pt")
                                .appFont(12)
                                .foregroundStyle(theme.secondaryText)
                            Slider(value: $panelWidth, in: 420...1200, step: 10)
                                .accessibilityLabel("Panel width")
                            HStack {
                                Text("420 pt")
                                Spacer()
                                Text("1200 pt")
                            }
                            .appFont(10)
                            .foregroundStyle(theme.tertiaryText)
                        }

                        Toggle("Open with shortcut (⌃⌥Space)", isOn: $hotkeyEnabled)
                            .appFont(13, .medium)
                            .tint(theme.accent)

                        Text("The menu bar icon always works. Esc or clicking another app closes the panel.")
                            .appFont(12)
                            .foregroundStyle(theme.secondaryText)
                    }
                }

                settingsCard("About", theme: theme) {
                    VStack(alignment: .leading, spacing: 10) {
                        aboutRow("App Name", value: "North4000 Slidepad Notes", theme: theme)
                        aboutRow("Version", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0", theme: theme)
                        aboutRow("Bundle ID", value: Bundle.main.bundleIdentifier ?? "com.north4000.slidepadnotes", theme: theme)

                        Divider().overlay(theme.cardBorder)

                        Text("Data")
                            .appFont(13, .semibold)
                            .foregroundStyle(theme.primaryText)
                        HStack(spacing: 10) {
                            Button(action: onExport) {
                                Label("Export notes as ZIP…", systemImage: "square.and.arrow.up")
                            }
                            .buttonStyle(.bordered)

                            Menu {
                                Button(action: onImportFiles) {
                                    Label("Import Markdown files…", systemImage: "doc.badge.plus")
                                }
                                Button(action: onImportFolder) {
                                    Label("Import Markdown folder…", systemImage: "folder.badge.plus")
                                }
                            } label: {
                                Label("Import Markdown…", systemImage: "square.and.arrow.down")
                            }
                            .menuStyle(.borderlessButton)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(theme.cardBackground)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                                            .strokeBorder(theme.cardBorder, lineWidth: 1)
                                    )
                            )
                        }
                    }
                }
            }
            .padding(22)
        }
        .frame(width: 560, height: 780)
        .background(theme.canvas)
        .preferredColorScheme(AppTheme(rawValue: themeRaw)?.colorScheme)
        .alert(
            "Markdown transfer",
            isPresented: Binding(
                get: { transferMessage != nil },
                set: { if !$0 { transferMessage = nil } }
            )
        ) {
            Button("OK", role: .cancel) { transferMessage = nil }
        } message: {
            Text(transferMessage ?? "")
        }
    }

    @ViewBuilder
    private func settingsCard<Content: View>(
        _ title: String,
        theme: ThemeColors,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .appFont(17, .medium)
                .foregroundStyle(theme.primaryText)
            content()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(theme.cardBackground)
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .strokeBorder(theme.cardBorder, lineWidth: 1)
                )
        )
    }

    private func appearanceRow(_ option: AppTheme, theme: ThemeColors) -> some View {
        let selected = themeRaw == option.rawValue
        let icon: String
        let tint: Color
        let description: String
        switch option {
        case .light:
            icon = "sun.max.fill"
            tint = .yellow
            description = "Always use light appearance"
        case .dark:
            icon = "moon.fill"
            tint = .purple
            description = "Always use dark appearance"
        case .system:
            icon = "circle.lefthalf.filled"
            tint = .blue
            description = "Follow system appearance"
        }

        return Button {
            themeRaw = option.rawValue
        } label: {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(tint)
                    .frame(width: 42, height: 42)
                    .background(tint.opacity(0.18), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(option.displayName)
                        .appFont(14, .medium)
                        .foregroundStyle(theme.primaryText)
                    Text(description)
                        .appFont(12)
                        .foregroundStyle(theme.secondaryText)
                }
                Spacer()
                if selected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 24, height: 24)
                        .background(theme.accent, in: Circle())
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(selected ? theme.cardHover : Color.clear)
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(selected ? theme.accent : theme.cardBorder,
                                          lineWidth: selected ? 2 : 1)
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func aboutRow(_ title: String, value: String, theme: ThemeColors) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .appFont(12)
                .foregroundStyle(theme.secondaryText)
            Spacer(minLength: 12)
            Text(value)
                .appFont(12)
                .foregroundStyle(theme.primaryText)
                .lineLimit(1)
                .textSelection(.enabled)
        }
    }
}
