$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$lab = New-Item -ItemType Directory -Path (Join-Path $root ('test-output/search-profile-' + [Guid]::NewGuid().ToString('N')))
$local = New-Item -ItemType Directory -Path (Join-Path $lab.FullName 'localappdata')
$prior = $env:LOCALAPPDATA
$priorOutput = $env:NOVEL_STAGE19_SEARCH_PROFILE
$watch = Join-Path $PSScriptRoot 'watch_profile_memory.py'
$target = 'integration_test/stage19_search_profile_test.dart'
$runner = 'build/windows/x64/runner/Profile/mvp.exe'
Push-Location $root
try {
    $env:LOCALAPPDATA = $local.FullName
    $env:NOVEL_STAGE19_SEARCH_PROFILE = Join-Path $lab.FullName 'search.jsonl'
    Write-Output $lab.FullName
    flutter build windows --profile --no-pub --target $target
    if ($LASTEXITCODE) { throw 'Search profile runner build failed' }
    $observer = Start-Job -ArgumentList $watch,$env:NOVEL_STAGE19_SEARCH_PROFILE,(Join-Path $lab.FullName 'windows-memory.jsonl') -ScriptBlock {
        param($watch,$checkpoints,$output)
        python $watch $checkpoints $output
        if ($LASTEXITCODE) { throw 'OS memory sampler failed' }
    }
    try {
        flutter drive --profile --no-pub -d windows --target $target --driver test_driver/memory_recovery_profile_test.dart --use-application-binary $runner *> (Join-Path $lab.FullName 'runner.log')
        $runExit = $LASTEXITCODE
        Get-Content -LiteralPath (Join-Path $lab.FullName 'runner.log') -Tail 10
        if ($runExit) { throw 'Search profile runner failed' }
        if (!(Wait-Job -Job $observer -Timeout 15)) { throw 'OS memory sampler timed out' }
        Receive-Job -Job $observer -ErrorAction Stop
        Get-Content -LiteralPath $env:NOVEL_STAGE19_SEARCH_PROFILE
    } finally {
        Remove-Job -Job $observer -Force
    }
} finally {
    $env:LOCALAPPDATA = $prior
    $env:NOVEL_STAGE19_SEARCH_PROFILE = $priorOutput
    Pop-Location
}
