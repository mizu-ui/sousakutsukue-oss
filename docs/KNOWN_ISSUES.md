# Known Issues & Limitations / 既知の問題と制限事項 (`v0.1.3-alpha.1`)

This document honestly lists all known limitations in the initial public alpha release.

1. **Windows Native IME Real-Machine Verification**:
   - Automated tests verify IME composition guards (blocking premature autosave/replace/AI-apply while composing, preserving drafts, and saving cleanly after composition ends). However, physical Windows MS-IME candidate-window interaction (reconversion, long-document continuous conversion) has not yet been signed off via an exhaustive real-machine IME test matrix; please report any IME edge cases via GitHub Issues.
2. **Memory Footprint on Very Long Documents (~120,000 characters)**:
   - Reference pane virtualization reduces split-view memory significantly (~734 MiB for 120k-char dual view).
   - In Windows x64 **Profile mode direct-launch** testing (`mvp.exe` launched directly under a 3,072 MiB OS Job cap), a 30-minute / 50-cycle sustained mixed-editing run completed without crashing (1,865 s elapsed, 0 crashes, input median 149.8 ms), saturating at 2,035–2,123 MiB after cycle 20 (Job Peak Private Bytes: **2,206.3 MiB / ~2.15 GiB**).
   - Note that the separate `flutter drive` harness disconnected at cycle 4 (`0xFFFFFFFF` / VM Service disconnect), and the exploratory < 2.0 GiB target was not met due to Flutter/Skia `ParagraphCache` (128-entry LRU without byte cap) combined with single-widget `EditableText`. Furthermore, this 30-minute stress test was measured in Profile mode rather than re-measured on the Release ZIP binary. Machines with 8 GiB RAM or less may experience higher memory pressure on 100k+ character single documents; splitting manuscripts by chapter is recommended.
3. **Work ZIP Exchange Size Limit (64 MiB)**:
   - Uncompressed work ZIP export/import is capped at **64 MiB** per project. The AI review UI warns when a project approaches 56 MiB.
4. **Windows x64 Only for Initial Alpha**:
   - Android ARM real-device input, SAF storage, and APK upgrade verification are not yet complete; Android builds are excluded from `v0.1.3-alpha.1`.
5. **Local AI CLI Permission Boundary**:
   - Application-layer separation prevents the AI CLI from writing directly to author manuscripts (proposals are staged in `ai_*` tables and require explicit author action in the GUI). OS-level filesystem ACLs preventing arbitrary local processes under the same Windows user account from modifying `project.sqlite` directly are not enforced.
6. **Non-Bit-Identical Rebuilds**:
   - Third-party Windows builds from the same commit are functionally identical, but PE/AOT/ZIP timestamps differ from the official release ZIP SHA-256.
7. **Unsupported OS Locales**:
   - Supported UI languages are `ja`, `en`, and `zh_Hant`. Other OS locales (including `zh_Hans`) automatically fall back to Japanese unless the user explicitly selects a supported language in Settings.
8. **Recoverable Project Deletion Only (No Permanent Delete UI)**:
   - Deleting a project moves it into a recoverable Deleted list without erasing its `project.sqlite` files, preventing accidental manuscript loss. Deleted project data remains on disk until restored or manually removed after closing the application.
9. **Windows IME Reconversion Scope**:
   - Native Windows MS-IME reconversion (`変換` key / right-click **Reconvert**) is limited to single-line selections up to 256 UTF-16 code units to prevent unintentionally modifying unselected surrounding text.
