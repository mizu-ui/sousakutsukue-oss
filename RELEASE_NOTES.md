# Release Notes — Sousakutsukue `v0.1.3-alpha.1`

## 日本語

**創作机 `v0.1.3-alpha.1`** は、小説・設定資料の執筆と作品管理を完全オフラインで行う OSS エディタ「創作机」の **初回公開 α 版** です。

### 主な収録内容
- Windows x64 向けスタンドアロン配布物（`sousakutsukue-v0.1.3-alpha.1-windows-x64.zip`）
- 日本語（`ja`）・英語（`en`）・繁体字中国語（`zh_Hant`）の 3 言語 UI 対応
- 左編集・右複数タブ参照、文書内／作品横断検索、プレビュー付き一括置換、しおり、編集位置履歴、本文履歴復元、内部リンク・アンカー・バックリンク、ルビ・傍点記法、行番号表示
- AI 変更案の作者専用レビュー画面（行番号付き完成本文プレビュー・変更箇所ジャンプ・部分採用・Undo/Redo・確定記録）
- 作品別 SQLite 保存、ゼロからの新規プロジェクト作成・名称変更・登録解除／再登録・復元可能な削除／復元、作品 ZIP（最大 64 MiB）書き出し・取り込み、旧 SQLite 移行、合成サンプルデータ同梱
- Windows ネイティブ MS-IME での範囲選択後直接入力置換および確定済み語句の再変換（「変換」キー／右クリック「再変換」）対応

### 注意事項
- 本版は **α 版** であり、無保証（MIT ライセンス・現状有姿）で提供されます。大切な原稿は必ず作品 ZIP 書き出しや TXT 退避でバックアップしてください。
- 既知の制約（Windows 実機 IME の継続確認、12 万字超長文でのメモリ使用量特性、Android 未配布等）は [docs/KNOWN_ISSUES.md](docs/KNOWN_ISSUES.md) をご確認ください。

---

## English

**Sousakutsukue `v0.1.3-alpha.1`** is the **initial public alpha release** of Sousakutsukue, a 100% offline open-source editor for novel writing and creative project management.

### Highlights
- Standalone Windows x64 package (`sousakutsukue-v0.1.3-alpha.1-windows-x64.zip`)
- Multi-language UI: Japanese (`ja`), English (`en`), and Traditional Chinese (`zh_Hant`)
- Two-pane writing & multi-tab reference view, in-document & whole-work search, previewed bulk replace, bookmarks, edit history, revision restore, internal links/anchors/backlinks, ruby/emphasis notation, and line numbers
- Author-controlled AI proposal review GUI with line-numbered result preview, deterministic change jump, partial apply, Undo/Redo, and append-only confirmation log
- Per-work local SQLite storage, standalone new project creation, safe rename, unregister/re-register, recoverable delete/restore, 64 MiB work ZIP exchange, legacy SQLite migration, and bundled synthetic sample data
- Windows native MS-IME direct replacement over selections and phrase reconversion (`変換` key & right-click **Reconvert**)

### Important Notes
- This is an **alpha** build provided **AS IS** under the MIT License without warranty. Always keep backups of important manuscripts via Work ZIP export or TXT rescue.
- See [docs/KNOWN_ISSUES.md](docs/KNOWN_ISSUES.md) for known limitations.
