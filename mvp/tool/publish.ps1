$ErrorActionPreference = 'Stop'
$project = Split-Path $PSScriptRoot -Parent
$root = Split-Path $project -Parent
$dist = Join-Path $root ([string][char]0x914D + [char]0x5E03)
$versionLine = Select-String -LiteralPath (Join-Path $project 'pubspec.yaml') -Pattern '^version:\s*(\d+\.\d+\.\d+)(?:\+\d+)?\s*$'
if (!$versionLine) { throw 'Release version is missing in pubspec.yaml' }
$version = $versionLine.Matches[0].Groups[1].Value
$bundle = Join-Path $dist "v$version"
if (Test-Path -LiteralPath $bundle) { throw "Bundle already exists: $bundle" }
$runner = Join-Path $project 'build/windows/x64/runner/Release'
$apk = Join-Path $project 'build/app/outputs/flutter-apk/app-debug.apk'

foreach ($required in @('mvp.exe','flutter_windows.dll','sqlite3.dll','data/app.so','data/icudtl.dat','data/flutter_assets')) {
    if (!(Test-Path -LiteralPath (Join-Path $runner $required))) {
        throw "Incomplete Windows bundle: $required"
    }
}
if (!(Test-Path -LiteralPath $apk)) { throw 'Android APK missing' }

$vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio/Installer/vswhere.exe'
$visualStudio = & $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
if (!$visualStudio) { throw 'Visual Studio C++ tools are missing' }
$redist = Get-ChildItem -LiteralPath (Join-Path $visualStudio 'VC/Redist/MSVC') -Directory |
    Where-Object { $_.Name -match '^\d+(\.\d+)+$' } |
    Sort-Object { [Version]$_.Name } -Descending |
    ForEach-Object {
        $x64 = Join-Path $_.FullName 'x64'
        if (Test-Path -LiteralPath $x64) {
            Get-ChildItem -LiteralPath $x64 -Directory -Filter 'Microsoft.VC*.CRT'
        }
    } | Select-Object -First 1
if (!$redist) { throw 'Visual C++ x64 release runtime is missing' }

$dist = (New-Item -ItemType Directory -Force -Path $dist).FullName
$stage = Join-Path $dist ('.publish-' + [Guid]::NewGuid().ToString('N'))
$windows = Join-Path $stage 'Windows'
$android = Join-Path $stage 'Android'
New-Item -ItemType Directory -Path $stage | Out-Null
try {
    New-Item -ItemType Directory -Path $windows,$android | Out-Null
    Get-ChildItem -LiteralPath $runner | Where-Object {
        $_.Name -eq 'data' -or $_.Extension -in '.exe','.dll'
    } | ForEach-Object {
        Copy-Item -LiteralPath $_.FullName -Destination $windows -Recurse
    }
    foreach ($runtime in @('msvcp140.dll','vcruntime140.dll','vcruntime140_1.dll')) {
        Copy-Item -LiteralPath (Join-Path $redist.FullName $runtime) -Destination $windows
    }
    Copy-Item -LiteralPath $apk -Destination (Join-Path $android "mvp-v$version-debug.apk")
    Compress-Archive -Path (Join-Path $windows '*') -DestinationPath (Join-Path $stage "mvp-v$version-Windows-x64.zip")
    [IO.Directory]::Move($stage, $bundle)
    Write-Output "Published $bundle"
} finally {
    if (Test-Path -LiteralPath $stage) {
        $resolvedStage = (Resolve-Path -LiteralPath $stage).Path
        if ((Split-Path -Parent $resolvedStage) -ne $dist -or
            (Split-Path -Leaf $resolvedStage) -notmatch '^\.publish-[a-f0-9]{32}$') {
            throw 'Unexpected staging path'
        }
        Remove-Item -LiteralPath $resolvedStage -Recurse -Force
    }
}
