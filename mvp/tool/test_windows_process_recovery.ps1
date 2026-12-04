$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$lab = New-Item -ItemType Directory -Path (Join-Path $root ('test-output/crash-audit-' + [Guid]::NewGuid().ToString('N')))
$workspace = New-Item -ItemType Directory -Path (Join-Path $lab.FullName 'localappdata')
$previous = $env:LOCALAPPDATA
$job = $null
$runner = Join-Path $root 'build/windows/x64/runner/Debug/mvp.exe'
$target = 'integration_test/windows_process_recovery_test.dart'
$driver = 'test_driver/manuscript_input_profile_test.dart'
$marker = Join-Path $lab.FullName 'native.json'
$log = Join-Path $lab.FullName 'prepare.log'

Push-Location $root
try {
    $env:LOCALAPPDATA = $workspace.FullName
    flutter build windows --debug --no-pub --target $target
    if ($LASTEXITCODE) { throw 'Native recovery test runner build failed' }

    $job = Start-Job -ArgumentList $root,$runner,$target,$driver,$marker,$log -ScriptBlock {
        param($folder,$binary,$target,$driver,$marker,$log)
        Set-Location -LiteralPath $folder
        $env:NOVEL_NATIVE_CRASH_PHASE = 'prepare'
        $env:NOVEL_NATIVE_CRASH_MARKER = $marker
        flutter drive --no-pub --debug -d windows --target $target --driver $driver --use-application-binary $binary *> $log
        $LASTEXITCODE
    }
    $deadline = (Get-Date).AddSeconds(75)
    while (!(Test-Path -LiteralPath $marker) -and $job.State -eq 'Running' -and (Get-Date) -lt $deadline) {
        Start-Sleep -Milliseconds 200
    }
    if (!(Test-Path -LiteralPath $marker)) { throw "The native marker did not appear. See $log" }

    $witness = Get-Content -LiteralPath $marker -Raw | ConvertFrom-Json
    $process = Get-Process -Id $witness.pid
    $resolved = (Resolve-Path -LiteralPath $runner).Path
    if ($process.Path -ne $resolved -or
        (Split-Path $witness.root -Leaf) -notlike 'novel-stage16-crash-*' -or
        (Get-Content -LiteralPath (Join-Path $witness.root '.novel-stage16-crash') -Raw) -cne $witness.token) {
        throw 'The marker does not identify the dedicated test process and its temporary database'
    }
    Stop-Process -Id $process.Id
    if (!$process.WaitForExit(10000)) { throw 'The dedicated native process did not stop' }
    if (!(Wait-Job -Job $job -Timeout 20)) { throw 'The prepare driver did not observe the stop' }
    $prepare = Receive-Job -Job $job
    if ($prepare -eq 0) { throw 'The prepare driver did not report the forced exit' }
    Write-Output "NATIVE_FORCED_EXIT pid=$($witness.pid)"

    $env:NOVEL_NATIVE_CRASH_PHASE = 'verify'
    $env:NOVEL_NATIVE_CRASH_MARKER = $marker
    flutter drive --no-pub --debug -d windows --target $target --driver $driver --use-application-binary $runner
    if ($LASTEXITCODE) { throw 'Native recovery verification failed' }
    Write-Output "NATIVE_REOPEN_VERIFIED"
} finally {
    if ($null -ne $job) { Remove-Job -Job $job -Force }
    $env:LOCALAPPDATA = $previous
    Remove-Item Env:NOVEL_NATIVE_CRASH_PHASE,Env:NOVEL_NATIVE_CRASH_MARKER -ErrorAction SilentlyContinue
    Pop-Location
}
