# Security Policy / セキュリティポリシー

## Scope & Threat Model

Sousakutsukue (創作机) is a **100% offline local desktop application** with no network servers, user accounts, or remote telemetry. Security and safety priorities therefore focus on:
- Preventing manuscript data loss, silent corruption, or unintended overwrites
- Safe handling of untrusted imported SQLite files or work ZIP archives (path traversal, size bombs, malformed UTF-8, schema tampering)
- Preserving isolation between AI proposal staging and author-committed manuscripts

## Reporting a Vulnerability or Data-Loss Bug

If you discover a security vulnerability (such as archive path traversal or arbitrary file overwrite) or a reproducible data-loss bug:
1. **Do not** include private manuscripts or personal credentials in your report.
2. Report it via GitHub Security Advisories (Private Vulnerability Reporting) if enabled on the repository, or open a minimal Issue without sensitive data.
3. Please include reproduction steps using synthetic data, affected version, and OS details.

As a free MIT-licensed personal OSS project, fixes and response timelines are provided on a best-effort basis without SLA guarantees.
