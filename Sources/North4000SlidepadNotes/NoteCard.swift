import SwiftUI

struct NoteCard: View {
    let note: Note
    let index: Int
    let grid: Bool
    let selecting: Bool
    let isSelected: Bool
    let onToggle: () -> Void
    let onPreview: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void

    @EnvironmentObject var store: NoteStore
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage("selectedTheme") private var themeRaw = AppTheme.system.rawValue

    @State private var appeared = false
    @State private var hovering = false

    var body: some View {
        let theme = notesTheme(themeRaw, colorScheme)
        let dark = notesIsDark(themeRaw, colorScheme)

        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                if selecting {
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 14))
                        .foregroundStyle(isSelected ? theme.accent : theme.tertiaryText)
                }
                Text(note.displayTitle)
                    .appFont(13, .semibold)
                    .foregroundStyle(theme.primaryText)
                    .lineLimit(1)
                Spacer(minLength: 2)
                if note.isPinned {
                    Image(systemName: "pin.fill")
                        .font(.system(size: 9))
                        .foregroundStyle(theme.accent)
                }
            }

            // Live markdown preview, faded at the bottom edge. Taps pass through to the card.
            MarkdownWebView(markdown: String(note.body.prefix(800)), dark: dark, fontSize: 11)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
                .allowsHitTesting(false)
                .mask(LinearGradient(colors: [.black, .black, .clear], startPoint: .top, endPoint: .bottom))

            HStack(spacing: 3) {
                Text(note.updatedAt.formatted(date: .abbreviated, time: .shortened))
                    .appFont(10)
                    .foregroundStyle(theme.tertiaryText)
                Spacer(minLength: 2)
                cardButton("pin", help: note.isPinned ? "Unpin" : "Pin", color: theme.secondaryText) {
                    store.update(note.id, pinned: !note.isPinned)
                }
                cardButton("eye", help: "Preview", color: theme.secondaryText, action: onPreview)
                cardButton("pencil", help: "Edit", color: theme.secondaryText, action: onEdit)
                cardButton("trash", help: "Delete", color: theme.danger, action: onDelete)
            }
        }
        .padding(12)
        .frame(height: grid ? 180 : 140)
        .background(
            RoundedRectangle(cornerRadius: 14)
                .fill(theme.cardBackground)
                .overlay(
                    RoundedRectangle(cornerRadius: 14)
                        .stroke(hovering ? theme.accent.opacity(0.55) : theme.cardBorder, lineWidth: 1)
                )
        )
        .shadow(color: .black.opacity(dark ? 0.0 : 0.05), radius: 8, y: 2)
        .contentShape(RoundedRectangle(cornerRadius: 18))
        .onTapGesture {
            if selecting { onToggle() } else { onPreview() }
        }
        .onHover { hovering = $0 }
        .offset(x: appeared ? 0 : 30)
        .opacity(appeared ? 1 : 0)
        .onAppear {
            withAnimation(.easeOut(duration: 0.38).delay(Double(min(index, 10)) * 0.05)) {
                appeared = true
            }
        }
    }

    private func cardButton(_ icon: String, help: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(color)
                .frame(width: 24, height: 22)
                .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(0.05)))
        }
        .buttonStyle(.plain)
        .help(help)
    }
}
