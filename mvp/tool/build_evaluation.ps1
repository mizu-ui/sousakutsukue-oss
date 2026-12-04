param(
    [string]$OutputDirectory = (Join-Path $PSScriptRoot '../../test-output/評価版-v0.1.3-第15工程'),
    [switch]$WindowsOnly,
    [string]$WindowsUpdateGuide = (Join-Path $PSScriptRoot '../../第15工程・評価版更新手順.md')
)

$ErrorActionPreference = 'Stop'
$output = New-Item -ItemType Directory -Path $OutputDirectory
$label = '創作机 v0.1.3 評価版'
$windowsFolder = Join-Path $output.FullName "$label Windows"
$windowsZip = Join-Path $output.FullName "$label Windows x64.zip"
$androidApk = Join-Path $output.FullName "$label Android.apk"
$windowsFlag = $env:NOVEL_EVALUATION_WINDOWS

Push-Location (Join-Path $PSScriptRoot '..')
try {
    $source = git rev-parse --verify HEAD
    if ($LASTEXITCODE -ne 0) { throw '評価版のソースコミットを確認できません。' }
    $env:NOVEL_EVALUATION_WINDOWS = '1'
    flutter build windows --release --target tool/evaluation.dart --build-name 0.1.3
    if ($LASTEXITCODE -ne 0) { throw 'Windowsの評価版ビルドに失敗しました。' }
    $runner = (Resolve-Path -LiteralPath 'build/windows/x64/runner/Release').Path
    Copy-Item -LiteralPath $runner -Destination $windowsFolder -Recurse
    Rename-Item -LiteralPath (Join-Path $windowsFolder 'mvp.exe') -NewName "$label.exe"
    foreach ($required in @('flutter_windows.dll', 'sqlite3.dll', 'data/app.so', 'data/flutter_assets')) {
        if (!(Test-Path -LiteralPath (Join-Path $windowsFolder $required))) {
            throw "Windows評価版の配布ファイルが見つかりません。 $required"
        }
    }

    $seedFolder = Join-Path $output.FullName '合成サンプル'
    dart run test/fixtures/project_ui_worker.dart seed $seedFolder
    if ($LASTEXITCODE -ne 0) { throw '評価用の合成データを作成できませんでした。' }
    $deskSeed = '創作机旧SQLite形式・合成サンプル.db'
    $novelSeed = Join-Path $seedFolder '旧小説アプリ形式・合成サンプル.bak'
    Rename-Item -LiteralPath (Join-Path $seedFolder 'sample.db') -NewName $deskSeed
    dart run test/fixtures/direct_legacy_fixture.dart $novelSeed
    if ($LASTEXITCODE -ne 0) { throw '旧小説アプリ形式の合成データを作成できませんでした。' }
    Copy-Item -LiteralPath $seedFolder -Destination $windowsFolder -Recurse
    Copy-Item -LiteralPath $WindowsUpdateGuide -Destination $windowsFolder
    $source | Set-Content -LiteralPath (Join-Path $windowsFolder 'BUILD-SOURCE.txt') -Encoding ascii
    Compress-Archive -LiteralPath $windowsFolder -DestinationPath $windowsZip

    $artifacts = @($windowsZip)
    if (!$WindowsOnly) {
        flutter build apk --release --target tool/evaluation.dart --build-name 0.1.3 --target-platform android-arm,android-arm64,android-x64 --android-project-arg=novelEvaluation=true
        if ($LASTEXITCODE -ne 0) { throw 'Androidの評価版ビルドに失敗しました。' }
        $builtApk = 'build/app/outputs/flutter-apk/app-release.apk'
        $sdk = @($env:ANDROID_HOME, $env:ANDROID_SDK_ROOT, (Join-Path $env:LOCALAPPDATA 'Android/Sdk')) |
            Where-Object { $_ -and (Test-Path -LiteralPath (Join-Path $_ 'build-tools')) } |
            Select-Object -First 1
        if (!$sdk) { throw '評価用APKのIDを確認するためのAndroid SDKがありません。' }
        $aapt = Get-ChildItem -LiteralPath (Join-Path $sdk 'build-tools') -Directory |
            Sort-Object Name -Descending |
            ForEach-Object { Join-Path $_.FullName 'aapt.exe' } |
            Where-Object { Test-Path -LiteralPath $_ } |
            Select-Object -First 1
        if (!$aapt) { throw '評価用APKのIDを確認するためのaaptがありません。' }
        $badging = & $aapt dump badging $builtApk
        if ($LASTEXITCODE -ne 0 -or
            !($badging -match "^package: name='jp\.novelwork\.mvp\.evaluation' ") -or
            ($badging -match '^application-debuggable')) {
            throw '評価版専用のアプリIDとRelease設定を確認できません。APKは配布物に含めません。'
        }
        Copy-Item -LiteralPath $builtApk -Destination $androidApk

        $artifacts += $androidApk
    }

    $checksums = foreach ($artifact in $artifacts) {
        $actual = Get-FileHash -Algorithm SHA256 -LiteralPath $artifact
        '{0}  {1}' -f $actual.Hash.ToLowerInvariant(), (Split-Path -Leaf $artifact)
    }
    $checksums | Set-Content -LiteralPath (Join-Path $output.FullName 'SHA-256.txt') -Encoding UTF8
    $checksums
} finally {
    $env:NOVEL_EVALUATION_WINDOWS = $windowsFlag
    Pop-Location
}
