# Backup & Recovery Guide / バックアップと復旧ガイド

## Where Your Data Is Stored / データの保存場所

Sousakutsukue stores all works locally on your computer with zero cloud uploads:
- **Default workspace (Windows)**: `%LOCALAPPDATA%\Novelwork-Eval013\`
- Each work is stored in its own project folder containing `project.sqlite` (manuscripts, folder structure, revision history, drafts, internal links, anchors, and AI proposal logs).
- Display language (`locale.mode`) and theme (`appearance.mode`) preferences are stored separately outside SQLite.

## Recommended Backup Practices / 推奨バックアップ方法

1. **Export Work ZIP (`作品ZIPを書き出す` / `Export Work ZIP`)**:
   - From the Project List screen, click the export icon on any project to create a self-contained `.zip` snapshot (uncompressed limit: 64 MiB).
   - Store the exported `.zip` on an external drive or your own backup medium.
2. **Rescue Current Text to TXT (`現在の本文をTXTへ退避` / `Rescue Current Text to TXT`)**:
   - If a save error or disk-full error occurs while editing, use **File & Settings → Rescue Current Text to TXT** to immediately save the live editor text to a plain `.txt` file.
3. **Database Integrity Check (`SQLiteの整合性を検査` / `Check SQLite Integrity`)**:
   - Available in **File & Settings** to run SQLite integrity verification on the active database.

## Crash & Draft Recovery / 異常終了時の下書き復旧

- Edits are continuously staged into the local `drafts` table before revision commits.
- After an unexpected crash or power loss, reopen the project and use **File & Settings → Resume from Draft (`下書きから再開`)** to inspect and recover any uncommitted draft without overwriting committed revisions.
- You can also inspect and restore any past committed version via **File & Settings → Document History (`本文の履歴`)**.

## Restoring from a Work ZIP / 作品ZIPからの復元

- From the Project List screen, click **Import Work ZIP (`作品ZIPを取り込む`)** and select your backup `.zip`.
- Existing works with conflicting UUIDs and different content are never silently overwritten.

## Unregister vs. Recoverable Delete & Restore / 登録解除・削除（復元可能）・復元

- **Unregister (`登録解除`)**: Removes a project from the main list without deleting or modifying `project.sqlite` or any files. Use **Unregistered (`登録解除済み`)** on the Project List screen to re-register it anytime.
- **Delete (Recoverable) (`削除（復元可能）`)**: Moves a project to the **Deleted (`削除済み`)** list while keeping `project.sqlite`, manuscripts, revisions, drafts, references, and AI history intact. If uncommitted drafts exist, the confirmation dialog warns you before deleting. Use **Deleted → Restore (`削除済み → 復元`)** to bring the project back with all data intact (even if another project with the same name exists).
- **No Automatic Permanent Erasure**: To protect against accidental manuscript loss, this alpha release omits permanent deletion and never auto-erases deleted projects. If you intentionally wish to free disk space, close Sousakutsukue completely and manually remove the specific project UUID folder under `%LOCALAPPDATA%\Novelwork-Eval013\` after verifying your backups.
