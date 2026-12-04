# Sousakutsukue (創作机)

[日本語 README](README.md)

**Sousakutsukue** is a **free, open-source, 100% offline novel writing and creative project management editor** built with Flutter and local SQLite.

> **Development Status (Alpha / `v0.1.3-alpha.1`)**  
> This initial public release is an **Alpha** build under active development. It is not a final stable release and does not guarantee zero data loss. Always keep regular backups of your manuscripts ([Backup & Recovery Guide](docs/BACKUP_AND_RECOVERY.md)).

## Key Features

- **100% Offline**: No accounts, no cloud sync, no network server dependencies, and zero telemetry or analytics.
- **Per-Work Local SQLite Storage**: Manuscripts, folder trees, revision history, drafts, internal links, and anchors are stored locally in per-work SQLite databases.
- **Two-Pane Writing Desk**: Write in the left editor pane while keeping multiple read-only reference tabs open on the right for character sheets, outlines, or earlier chapters.
- **Search, Replace & Navigation**: In-document find, whole-work search, previewed bulk find-and-replace, document title quick-jump, bookmarks, edit-position history, and revision history restoration.
- **Internal Links, Anchors & Backlinks**: Link passages and notes across documents and jump back from backlinks.
- **Ruby / Emphasis Notation & Line Numbers**: Logical line numbers in the editor and syntax checks for Japanese ruby/emphasis notation.
- **Author-Controlled AI Proposal Review**: Review proposals submitted via local CLI with line-numbered result previews, deterministic change-hunk jump, partial or full apply, reject, Undo/Redo, and append-only decision confirmation logs.
- **Multi-Language UI**: Switch seamlessly between Japanese (`ja`), English (`en`), and Traditional Chinese (`zh_Hant`) without touching SQLite or modifying any manuscript data.

## Supported Platforms & Languages

- **Initial Public Release OS**: Windows 10 / 11 (x64)
  - While the codebase is shared with Android, ARM real-device verification has not been completed; therefore, this initial alpha release targets **Windows x64 only**.
- **Supported UI Languages**: Japanese (`ja`), English (`en`), Traditional Chinese (`zh_Hant`)
  - Unsupported OS locales (including Simplified Chinese) safely fall back to Japanese. You can explicitly select and persist your preferred display language in Settings.

## Installation (Windows x64)

1. Download `sousakutsukue-v0.1.3-alpha.1-windows-x64.zip` and `SHA-256.txt` from GitHub Releases.
2. Verify the SHA-256 checksum (PowerShell example: `Get-FileHash .\sousakutsukue-v0.1.3-alpha.1-windows-x64.zip -Algorithm SHA256`).
3. Extract the ZIP archive to any writable folder.
4. Launch `創作机.exe` inside the extracted folder (keep `flutter_windows.dll`, `sqlite3.dll`, `data/`, etc. in the same directory).

## Basic Usage

1. **Create or Import a Project**: On the Project List screen, click **Create New Project** and enter a work name to start writing from scratch—no legacy database required. You can also migrate a legacy SQLite file, import a work ZIP (`.zip`), or test with the bundled synthetic samples in `sample/`. Each project's overflow menu (`⋮`) provides **Rename**, **Unregister** (hides from the list without deleting data; re-register anytime), and **Delete (Recoverable)** (moves to the Deleted list where it can be restored anytime).
2. **Write & Save**: Select a document from the left tree. Changes are saved to drafts and committed as new revisions via the **Save** button, `Ctrl+S`, or autosave after IME composition finishes.
3. **Split Reference View**: Use the split icon in the pane header or "Open in Reference" from the document menu to view reference documents side-by-side.
4. **Display Language & Theme**: Click the globe icon (or menu **File & Settings → Display Language**) to switch between `日本語`, `English`, `繁體中文`, and `Follow System`. Use the contrast icon to toggle Light/Dark themes.
5. **Backups**: Export a work ZIP from the Project List or use **Rescue Current Text to TXT** from the editor menu.

## Data Storage & Backups

- All data is stored locally on your machine (by default in per-project `project.sqlite` files under `%LOCALAPPDATA%\Novelwork-Eval013\`).
- Manuscripts and creative works you write remain 100% yours and are **not** subject to the software's MIT License.
- See [docs/BACKUP_AND_RECOVERY.md](docs/BACKUP_AND_RECOVERY.md) for backup, restore, and crash recovery details.

## Building & Testing from Source

See [docs/BUILD_AND_TEST.md](docs/BUILD_AND_TEST.md) for full Windows x64 build requirements (Flutter 3.50.0 / Dart 3.14.0 / Visual Studio C++ Desktop workload) and test commands.

## Known Issues & Limitations

Please review [docs/KNOWN_ISSUES.md](docs/KNOWN_ISSUES.md) for current alpha limitations, including Windows native IME manual verification notes, ~2.0–2.2 GiB memory saturation on 120,000-character split views (Skia `ParagraphCache`), the 64 MiB work ZIP limit, and deferred Android release.

## License, Disclaimer & Support Policy

Sousakutsukue is released free of charge under the **MIT License**, allowing modification, redistribution, and commercial use.

This software is provided **"AS IS"**, without warranty of any kind. The author does not guarantee uninterrupted operation, zero data loss, fitness for a particular purpose, ongoing updates, or individual support—neither for official builds nor for third-party forks. See [LICENSE](LICENSE) for full terms and [THIRD_PARTY_LICENSES.md](THIRD_PARTY_LICENSES.md) for third-party component notices.

## Contributing, Security & Release Notes

- Bug reports & contributions: [CONTRIBUTING.md](CONTRIBUTING.md)
- Reporting security or data-loss issues: [SECURITY.md](SECURITY.md)
- Changelog: [CHANGELOG.md](CHANGELOG.md) / Release notes: [RELEASE_NOTES.md](RELEASE_NOTES.md)
