# Build & Test Guide (Windows x64) / ビルド・テスト手順

## Verified Build Environment

- **OS**: Windows 10 / 11 x64
- **Flutter**: `3.50.0` (channel `stable`, Framework revision `ab2912035e`, Engine `bf601093ad`)
- **Dart**: `3.14.0`
- **C++ Toolchain**: Visual Studio 2022 with "Desktop development with C++" workload (CMake + MSVC)

## Quick Start: Dependencies, Code Generation & Analysis

> **Windows `%TEMP%` Note**: If your Windows `%TEMP%` path contains non-ASCII characters, set `TEMP` and `TMP` to an ASCII path (such as `$env:LOCALAPPDATA\Temp`) before running tests or builds to avoid SQLite native DLL / child-process path issues.

```powershell
$env:TEMP = Join-Path $env:LOCALAPPDATA 'Temp'
$env:TMP = $env:TEMP

cd mvp
flutter pub get
flutter gen-l10n
flutter analyze --no-pub lib test integration_test tool
```

## Running the Full Automated Test Suite

```powershell
$env:TEMP = Join-Path $env:LOCALAPPDATA 'Temp'
$env:TMP = $env:TEMP

cd mvp
flutter test --no-pub --concurrency=1
```

All automated tests run strictly against isolated temporary directories and synthetic data. On Windows, 1 case-sensitivity-only filename test is explicitly skipped by design.

## Building the Standalone Windows x64 Release Package

From the repository root:

```powershell
$env:TEMP = Join-Path $env:LOCALAPPDATA 'Temp'
$env:TMP = $env:TEMP

powershell -NoProfile -ExecutionPolicy Bypass -File .\mvp\tool\build_oss_release.ps1
```

This script performs a clean Release build (`flutter build windows --release --target tool/evaluation.dart --build-name 0.1.3-alpha.1 --build-number 4`), verifies all required runtime DLLs and assets (`flutter_windows.dll`, `sqlite3.dll`, `data/app.so`, `data/flutter_assets`, `data/icudtl.dat`), bundles public documentation and synthetic sample files, records the exact Git commit SHA in `BUILD-SOURCE.txt`, creates `sousakutsukue-v0.1.3-alpha.1-windows-x64.zip`, and outputs `SHA-256.txt`.

## Reproducibility Scope

- **Guaranteed**: Functional equivalence, dependency lock parity (`mvp/pubspec.lock`), generated localization parity (`flutter gen-l10n`), and source-commit traceability (`BUILD-SOURCE.txt`).
- **Not bit-for-bit identical**: MSVC PE timestamps, Dart AOT snapshot metadata, and ZIP entry timestamps vary across build machines and timestamps; therefore, third-party rebuilds will not produce an identical SHA-256 to the official ZIP even when built from the exact same commit.
