# Changelog

All notable changes to **Sousakutsukue (創作机)** are documented in this file.

## [0.1.3-alpha.1] - Unreleased (Initial Public Alpha Candidate)

### Added
- **Multi-language UI (i18n)**: Full GUI localization for Japanese (`ja`), English (`en`), and Traditional Chinese (`zh_Hant`) using Flutter `gen-l10n`, with OS locale detection, safe fallback to Japanese for unsupported locales, and SQLite-independent persistence (`locale.mode`).
- **Author-Controlled AI Proposal Review GUI**: Diff view, hunk-level partial apply, full apply, reject, Undo/Redo, append-only confirmation history, line-numbered result preview, and deterministic change-hunk jump.
- **Local AI CLI & Proposal Schema**: Per-work SQLite schema v3/v4 supporting auditable AI change sets and author decision history without bypassing manuscript safety checks.
- **Navigation & Editing Tools**: Logical line numbers, ruby/emphasis notation parsing, in-document find, whole-work search, previewed bulk find-and-replace, document title quick palette, bookmarks, edit-position history, and workspace tab/scroll restoration.
- **Reference Pane Virtualization**: Logical-line virtualized reference pane reducing memory footprint on 120,000-character documents.
- **Standalone Project Management**: Create new projects from scratch without a legacy DB, rename projects/works safely without moving folders or mutating manuscripts, unregister/re-register projects while preserving all data, and perform recoverable deletion (with uncommitted draft warnings) and restoration.
- **Windows Native MS-IME Improvements**: Fixed direct IME replacement over a selected range on Windows (`IME-8`) and added native `WM_IME_REQUEST` reconversion (`変換` key & right-click **Reconvert**, `IME-4`).
- **Per-Work SQLite & Work ZIP Exchange**: Atomic project-based SQLite storage, lossless legacy SQLite import, and 64 MiB work ZIP export/import with SHA-256 verification.
- **OSS Public Release Documentation**: MIT `LICENSE`, verified `THIRD_PARTY_LICENSES.md`, Japanese/English `README`, build/test guide, backup/recovery guide, known issues, `CONTRIBUTING.md`, and `SECURITY.md`.

### Known Limitations
- Initial public binary targets **Windows x64** only (Android ARM real-device verification deferred).
- See [docs/KNOWN_ISSUES.md](docs/KNOWN_ISSUES.md) for complete limitations.
