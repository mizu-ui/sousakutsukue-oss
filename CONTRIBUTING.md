# Contributing to Sousakutsukue / 貢献・不具合報告ガイド

Thank you for your interest in **Sousakutsukue (創作机)**.

## Bug Reports / 不具合報告

When filing an Issue, please include:
- OS version (e.g., Windows 11 x64) and Sousakutsukue version (`v0.1.3-alpha.1`)
- Display language (`ja` / `en` / `zh_Hant`)
- Clear step-by-step reproduction instructions using **non-private / synthetic text** (do not upload unpublished personal manuscripts or private databases to public Issues)
- Expected behavior vs. actual behavior

## Pull Requests & Maintainer Policy / プルリクエストと保守方針

- This project is developed and shared as free open-source software under the MIT License.
- **No commitment to response times, fixes, or adoption**: Issues and Pull Requests are welcome, but review, response, adoption, and ongoing maintenance are entirely at the maintainer's discretion.
- **Data preservation first**: Contributions must never silently normalize, truncate, or discard manuscript text, line endings (`CRLF`/`LF`/`CR`), leading BOM (`U+FEFF`), or revision history.
- **Offline-first boundary**: Official releases do not include cloud accounts, remote telemetry, or mandatory network features.
- Before submitting a PR, please run `flutter analyze --no-pub lib test integration_test tool` and `flutter test --no-pub --concurrency=1` (see [docs/BUILD_AND_TEST.md](docs/BUILD_AND_TEST.md)).
