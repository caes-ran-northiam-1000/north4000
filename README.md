# North4000 Slidepad Notes

A macOS menu bar notes app built on the Rama North Pole slide-over panel. Markdown notes with live preview, folders, a grid view, and a resizable panel up to 1200 pt.

## Features
- **Notes as cards**, each with Preview (eye), Edit (pencil), Pin and Delete buttons.
- **Full markdown rendering** (headings, lists, task lists, tables, code blocks, blockquotes, links) via marked + DOMPurify, bundled in `VendoredJS.swift`.
- **Editor** with markdown on the left and a live preview on the right. Saves automatically.
- **Folder switcher**: the folder pill at the top, or the retractable side drawer on the left rail.
- **Create / delete flow** in the top bar: New (⌘N), Select, then Delete with a confirmation and a 5-second Undo.
- **List view or 2 × 2 grid view**, toggled at the top right.
- **Markdown import/export**: from Settings, import `.md`, `.markdown`, or `.mdown` files (or recursively import a folder) into the current folder; export all notes as a ZIP with app folders preserved.
- **Settings**: appearance, font family and variant, Markdown preview size, panel width (420–1200 pt), screen edge, edge-trigger and shortcut controls, plus About and data transfer.
- **Rail**: the left rail is drawn thick on the leading edge and thin on the other sides, and holds the folder drawer toggle, sync status, pin, settings and new-note buttons.
- Cards slide in from the right with a staggered fade.

## Build (macOS 13+, Xcode command line tools)
    ./build.sh

Produces `build/North4000 Slidepad Notes.app` and a zipped copy. The app has no Dock icon: look for the note icon in the menu bar. Open it with Control+Option+Space, or by moving the pointer to the screen edge.

Data is saved as JSON at `~/Library/Application Support/com.north4000.slidepadnotes/data.json`.
