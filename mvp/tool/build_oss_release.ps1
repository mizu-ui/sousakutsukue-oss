param(
    [string]$Version = '0.1.3-alpha.1',
    [int]$BuildNumber = 4,
    [string]$OutputDirectory = ''
)

$ErrorActionPreference = 'Stop'

$repoRoot = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '../..')).Path
$privatePublicDocs = Join-Path $repoRoot 'oss-public'
$isPrivateLayout = Test-Path -LiteralPath (Join-Path $privatePublicDocs 'LICENSE')

if (-not $isPrivateLayout -and -not (Test-Path -LiteralPath (Join-Path $repoRoot 'LICENSE'))) {
    throw "Could not locate public OSS documentation at '$privatePublicDocs' or '$repoRoot'."
}

if ([string]::IsNullOrWhiteSpace($OutputDirectory)) {
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $OutputDirectory = Join-Path $repoRoot "test-output/oss-release-v$Version-$stamp"
}

# Critical safety check: never delete or overwrite an existing non-empty directory.
if (Test-Path -LiteralPath $OutputDirectory) {
    $existingItems = @(Get-ChildItem -LiteralPath $OutputDirectory -Force -ErrorAction SilentlyContinue)
    if ($existingItems.Count -gt 0) {
        throw "Refusing to overwrite non-empty OutputDirectory '$OutputDirectory'. Specify a new or empty directory."
    }
}
$output = New-Item -ItemType Directory -Path $OutputDirectory -Force

# Verify Git repository is clean for build inputs so binary and source commit match strictly.
$sourceCommit = (git -C $repoRoot rev-parse --verify HEAD).Trim()
if ($LASTEXITCODE -ne 0) { throw 'Failed to resolve Git HEAD commit.' }

$checkPaths = if ($isPrivateLayout) { @('mvp', 'oss-public') } else { @('mvp', 'LICENSE', 'THIRD_PARTY_LICENSES.md', 'README.md', 'README.en.md', 'CHANGELOG.md', 'RELEASE_NOTES.md', 'CONTRIBUTING.md', 'SECURITY.md', 'docs') }
$dirty = @(git -C $repoRoot status --porcelain -- @checkPaths)
if ($LASTEXITCODE -ne 0) { throw 'Failed to check Git working tree status.' }
if ($dirty.Count -gt 0) {
    throw ("Refusing to build from dirty working tree. Commit changes first:`n" + ($dirty -join "`n"))
}

$bundleName = "sousakutsukue-v$Version-windows-x64"
$bundleDir = Join-Path $output.FullName $bundleName
$zipPath = Join-Path $output.FullName "$bundleName.zip"

# Build from a clean git archive of HEAD in a username-free ASCII staging directory
# so Dart AOT (app.so) never embeds the builder's personal Windows profile name.
$publicBase = 'C:\Users\Public'
$stagingParent = if (Test-Path -LiteralPath $publicBase) { $publicBase } else { [System.IO.Path]::GetTempPath() }
$stageRoot = Join-Path $stagingParent ('sousakutsukue-build-' + [guid]::NewGuid().ToString('N').Substring(0, 10))
$stageTmp = Join-Path $stageRoot 'tmp'
New-Item -ItemType Directory -Path $stageRoot, $stageTmp -Force | Out-Null

$prevWindowsFlag = $env:NOVEL_EVALUATION_WINDOWS
$prevTemp = $env:TEMP
$prevTmp = $env:TMP
try {
    $env:TEMP = $stageTmp
    $env:TMP = $stageTmp

    $archiveZip = Join-Path $stageRoot 'source-head.zip'
    if ($isPrivateLayout) {
        git -C $repoRoot archive --format=zip -o $archiveZip HEAD mvp oss-public
    } else {
        git -C $repoRoot archive --format=zip -o $archiveZip HEAD
    }
    if ($LASTEXITCODE -ne 0) { throw 'git archive HEAD failed.' }

    $stageSrc = Join-Path $stageRoot 'src'
    Expand-Archive -LiteralPath $archiveZip -DestinationPath $stageSrc -Force
    Remove-Item -LiteralPath $archiveZip -Force

    $stageMvp = Join-Path $stageSrc 'mvp'
    $stageDocs = if ($isPrivateLayout) { Join-Path $stageSrc 'oss-public' } else { $stageSrc }

    Push-Location $stageMvp
    try {
        flutter pub get --offline
        if ($LASTEXITCODE -ne 0) {
            flutter pub get
            if ($LASTEXITCODE -ne 0) { throw 'flutter pub get failed.' }
        }

        flutter gen-l10n
        if ($LASTEXITCODE -ne 0) { throw 'flutter gen-l10n failed.' }

        $env:NOVEL_EVALUATION_WINDOWS = '1'
        flutter build windows --release --target tool/evaluation.dart --build-name $Version --build-number $BuildNumber
        if ($LASTEXITCODE -ne 0) { throw 'flutter build windows --release failed.' }

        $runner = (Resolve-Path -LiteralPath 'build/windows/x64/runner/Release').Path
        Copy-Item -LiteralPath $runner -Destination $bundleDir -Recurse
        Rename-Item -LiteralPath (Join-Path $bundleDir 'mvp.exe') -NewName '創作机.exe'

        foreach ($required in @('創作机.exe', 'flutter_windows.dll', 'sqlite3.dll', 'data/app.so', 'data/flutter_assets', 'data/icudtl.dat')) {
            if (!(Test-Path -LiteralPath (Join-Path $bundleDir $required))) {
                throw "Required runtime file missing from release bundle: $required"
            }
        }

        # Include all public OSS docs inside the Windows ZIP so every README link resolves.
        foreach ($doc in @('LICENSE', 'THIRD_PARTY_LICENSES.md', 'README.md', 'README.en.md', 'CHANGELOG.md', 'RELEASE_NOTES.md', 'CONTRIBUTING.md', 'SECURITY.md')) {
            Copy-Item -LiteralPath (Join-Path $stageDocs $doc) -Destination (Join-Path $bundleDir $doc)
        }
        $bundleDocsDir = New-Item -ItemType Directory -Path (Join-Path $bundleDir 'docs') -Force
        foreach ($subDoc in @('BUILD_AND_TEST.md', 'BACKUP_AND_RECOVERY.md', 'KNOWN_ISSUES.md')) {
            Copy-Item -LiteralPath (Join-Path $stageDocs "docs/$subDoc") -Destination (Join-Path $bundleDocsDir.FullName $subDoc)
        }

        # Generate clean synthetic sample files from staged HEAD fixtures.
        $sampleDir = New-Item -ItemType Directory -Path (Join-Path $bundleDir 'sample') -Force
        dart run test/fixtures/project_ui_worker.dart seed $sampleDir.FullName
        if ($LASTEXITCODE -ne 0) { throw 'Failed to seed synthetic sample DB.' }
        Rename-Item -LiteralPath (Join-Path $sampleDir.FullName 'sample.db') -NewName '創作机旧SQLite形式・合成サンプル.db'
        dart run test/fixtures/direct_legacy_fixture.dart (Join-Path $sampleDir.FullName '旧小説アプリ形式・合成サンプル.bak')
        if ($LASTEXITCODE -ne 0) { throw 'Failed to generate synthetic legacy sample.' }

        @(
            "version=$Version+$BuildNumber"
            "commit=$sourceCommit"
            "target=tool/evaluation.dart"
            "platform=windows-x64"
            "mode=release"
        ) | Set-Content -LiteralPath (Join-Path $bundleDir 'BUILD-SOURCE.txt') -Encoding ascii

        Compress-Archive -LiteralPath $bundleDir -DestinationPath $zipPath -CompressionLevel Optimal
    } finally {
        Pop-Location
    }

    # Export clean Public Repository Snapshot when running from the private development layout.
    $publicRepoDir = ''
    if ($isPrivateLayout) {
        $publicRepoDir = Join-Path $output.FullName 'public-repo-snapshot'
        New-Item -ItemType Directory -Path $publicRepoDir -Force | Out-Null
        Get-ChildItem -LiteralPath $stageDocs -Force | ForEach-Object {
            Copy-Item -LiteralPath $_.FullName -Destination (Join-Path $publicRepoDir $_.Name) -Recurse -Force
        }
        $mvpCleanArchive = Join-Path $stageRoot 'mvp-clean.zip'
        git -C $repoRoot archive --format=zip -o $mvpCleanArchive HEAD mvp
        if ($LASTEXITCODE -ne 0) { throw 'git archive HEAD mvp failed.' }
        Expand-Archive -LiteralPath $mvpCleanArchive -DestinationPath $publicRepoDir -Force
    }

    $zipHash = (Get-FileHash -Algorithm SHA256 -LiteralPath $zipPath).Hash.ToLowerInvariant()
    $exeHash = (Get-FileHash -Algorithm SHA256 -LiteralPath (Join-Path $bundleDir '創作机.exe')).Hash.ToLowerInvariant()
    $appSoHash = (Get-FileHash -Algorithm SHA256 -LiteralPath (Join-Path $bundleDir 'data/app.so')).Hash.ToLowerInvariant()
    @("$zipHash  $bundleName.zip") | Set-Content -LiteralPath (Join-Path $output.FullName 'SHA-256.txt') -Encoding utf8

    Write-Output "BUILD_COMMIT=$sourceCommit"
    Write-Output "ZIP_PATH=$zipPath"
    Write-Output "ZIP_SHA256=$zipHash"
    Write-Output "EXE_SHA256=$exeHash"
    Write-Output "APPSO_SHA256=$appSoHash"
    if ($publicRepoDir) { Write-Output "PUBLIC_REPO_SNAPSHOT=$publicRepoDir" }
} finally {
    $env:NOVEL_EVALUATION_WINDOWS = $prevWindowsFlag
    $env:TEMP = $prevTemp
    $env:TMP = $prevTmp
    if (Test-Path -LiteralPath $stageRoot) {
        Remove-Item -LiteralPath $stageRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
}
