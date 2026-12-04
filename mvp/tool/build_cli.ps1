param(
    [string]$OutputDirectory = (Join-Path $PSScriptRoot '../../test-output/評価版-v0.1.3-第22工程-CLI')
)

$ErrorActionPreference = 'Stop'
if ([string]::IsNullOrEmpty($env:TEMP) -or $env:TEMP.Length -gt 80 -or $env:TEMP -match '[^\x00-\x7F]') {
    $fallbackTemp = Join-Path $env:LOCALAPPDATA 'Temp'
    if (Test-Path -LiteralPath $fallbackTemp) {
        $env:TEMP = $fallbackTemp
        $env:TMP = $fallbackTemp
    }
}

$mvpRoot = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
$output = New-Item -ItemType Directory -Force -Path $OutputDirectory
$folder = Join-Path $output.FullName '創作机CLI Windows x64'
$zipPath = Join-Path $output.FullName '創作机CLI Windows x64.zip'

Push-Location $mvpRoot
try {
    $source = (git rev-parse --verify HEAD).Trim()
    if ($LASTEXITCODE -ne 0) { throw 'ソースコミットを確認できません。' }
    $dirty = (git status --porcelain)
    if ($dirty) { $source = "$source-dirty" }

    if (Test-Path -LiteralPath 'build/windows-cli') {
        Remove-Item -Recurse -Force -LiteralPath 'build/windows-cli'
    }
    dart build cli --target=bin/sousakutsukue_cli.dart -o build/windows-cli
    if ($LASTEXITCODE -ne 0) { throw 'CLIのビルドに失敗しました。' }

    $bundle = (Resolve-Path -LiteralPath 'build/windows-cli/bundle').Path
    if (Test-Path -LiteralPath $folder) { Remove-Item -Recurse -Force -LiteralPath $folder }
    Copy-Item -LiteralPath $bundle -Destination $folder -Recurse
    Rename-Item -LiteralPath (Join-Path $folder 'bin/sousakutsukue_cli.exe') -NewName '創作机CLI.exe'

    foreach ($required in @('bin/創作机CLI.exe', 'lib/sqlite3.dll')) {
        if (!(Test-Path -LiteralPath (Join-Path $folder $required))) {
            throw "必須の配布ファイルが見つかりません: $required"
        }
    }

    $source | Set-Content -LiteralPath (Join-Path $folder 'BUILD-SOURCE.txt') -Encoding ascii
    if (Test-Path -LiteralPath $zipPath) { Remove-Item -Force -LiteralPath $zipPath }
    Compress-Archive -LiteralPath $folder -DestinationPath $zipPath

    $targets = @(
        (Join-Path $folder 'bin/創作机CLI.exe'),
        (Join-Path $folder 'lib/sqlite3.dll'),
        $zipPath
    )
    $checksums = foreach ($file in $targets) {
        $hash = (Get-FileHash -Algorithm SHA256 -LiteralPath $file).Hash.ToLowerInvariant()
        $rel = $file.Substring($output.FullName.Length).TrimStart('\', '/')
        "$hash  $rel"
    }
    $checksums | Set-Content -LiteralPath (Join-Path $output.FullName 'SHA-256.txt') -Encoding UTF8
    Write-Output "SOURCE=$source"
    $checksums
} finally {
    Pop-Location
}
