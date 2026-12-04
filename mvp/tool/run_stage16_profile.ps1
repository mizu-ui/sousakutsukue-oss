param(
    [ValidateSet('short','medium','long','same','different','refTabs','editTabs','refRepeat','editRepeat','work','workNoMenu','soak','paragraphSame','paragraphVaried','paragraphFonts')]
    [string[]]$Scenario = @('short','medium','long','same','different','refTabs','editTabs','work'),
    [int[]]$PrivateLimitMiB = @(),
    [ValidateRange(0, 65536)]
    [int]$ScenarioMemoryLimitMiB = 0,
    [string]$BaselineMvp,
    [string]$ProfileBinary,
    [switch]$Notation
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$lab = New-Item -ItemType Directory -Path (Join-Path $root ('test-output/profile-audit-' + [Guid]::NewGuid().ToString('N')))
$originalLocal = $env:LOCALAPPDATA
$originalNotation = $env:NOVEL_STAGE18_PROFILE_NOTATION
$target = Join-Path $root 'integration_test/memory_recovery_profile_test.dart'
if ($BaselineMvp) { $root = (Resolve-Path -LiteralPath $BaselineMvp).Path }
$driver = 'test_driver/memory_recovery_profile_test.dart'
$binary = if ($ProfileBinary) {
    (Resolve-Path -LiteralPath $ProfileBinary).Path
} else {
    Join-Path $root 'build/windows/x64/runner/Profile/mvp.exe'
}
$watcher = Join-Path $PSScriptRoot 'watch_profile_memory.py'
$failed = @()

function Invoke-Scenario([string]$Name, [string]$Label, [int]$Limit) {
    $folder = New-Item -ItemType Directory -Path (Join-Path $lab.FullName $Label)
    $env:LOCALAPPDATA = (New-Item -ItemType Directory -Path (Join-Path $folder.FullName 'localappdata')).FullName
    $env:NOVEL_STAGE16_SCENARIO = $Name
    $env:NOVEL_STAGE16_OUTPUT = Join-Path $folder.FullName 'profile.jsonl'
    $gate = $null
    if ($Limit) {
        $gate = Join-Path $folder.FullName 'memory-assigned.txt'
        $env:NOVEL_STAGE16_MEMORY_GATE = $gate
    } else {
        Remove-Item Env:NOVEL_STAGE16_MEMORY_GATE -ErrorAction SilentlyContinue
    }
    $osLog = Join-Path $folder.FullName 'windows-memory.jsonl'
    $runnerLog = Join-Path $folder.FullName 'runner.log'
    $monitor = Start-Job -ArgumentList $watcher,$env:NOVEL_STAGE16_OUTPUT,$osLog,$Limit,$gate -ScriptBlock {
        param($watcher,$checkpoints,$output,$limit,$gate)
        $arguments = @($watcher,$checkpoints,$output)
        if ($limit) { $arguments += @('--limit-mib',"$limit",'--gate',$gate) }
        python @arguments
        if ($LASTEXITCODE) { throw "Windows memory watcher exited with $LASTEXITCODE" }
    }
    try {
        $previousPreference = $ErrorActionPreference
        try {
            # Windows PowerShell wraps native stderr as ErrorRecords. The
            # driver writes ordinary connection progress to that stream.
            $ErrorActionPreference = 'Continue'
            flutter drive --no-pub --profile -d windows --target $target --driver $driver --use-application-binary $binary *> $runnerLog
            $runnerExit = $LASTEXITCODE
        } finally {
            $ErrorActionPreference = $previousPreference
        }
        $monitorStatus = 'not-started'
        if (Test-Path -LiteralPath $env:NOVEL_STAGE16_OUTPUT) {
            if (Wait-Job -Job $monitor -Timeout 10) {
                $monitorStatus = 'complete'
                try { Receive-Job -Job $monitor }
                catch { $monitorStatus = 'failed'; Write-Warning $_ }
            } else {
                $monitorStatus = 'timeout'
            }
        }
        $status = [ordered]@{
            case = $Label
            scenario = $Name
            privateLimitMiB = $Limit
            exit = $runnerExit
            monitor = $monitorStatus
        }
        $status | ConvertTo-Json -Compress | Set-Content -LiteralPath (Join-Path $folder.FullName 'result.json')
        Write-Host ($status | ConvertTo-Json -Compress)
        if ($monitorStatus -ne 'complete' -and $runnerExit -eq 0) { return 1 }
        return $runnerExit
    } finally {
        Remove-Job -Job $monitor -Force
    }
}

Push-Location $root
try {
    Write-Host $lab.FullName
    $env:NOVEL_STAGE18_PROFILE_NOTATION = if ($Notation) { '1' } else { $null }
    if (!$ProfileBinary) {
        $env:LOCALAPPDATA = (New-Item -ItemType Directory -Path (Join-Path $lab.FullName 'build-localappdata')).FullName
        flutter build windows --profile --no-pub --target $target
        if ($LASTEXITCODE) { throw 'Profile runner build failed' }
    }
    $index = 0
    foreach ($case in $Scenario) {
        $index++
        $label = '{0:D2}-{1}' -f $index,$case
        $code = Invoke-Scenario $case $label $ScenarioMemoryLimitMiB
        if ($code) { $failed += $label }
    }
    foreach ($limit in $PrivateLimitMiB) {
        if ($limit -le 0) { throw 'PrivateLimitMiB must be positive' }
        $null = Invoke-Scenario 'same' "limit-$limit" $limit
    }
    if ($failed) { throw "Requested scenarios failed: $failed" }
} finally {
    $env:LOCALAPPDATA = $originalLocal
    $env:NOVEL_STAGE18_PROFILE_NOTATION = $originalNotation
    Remove-Item Env:NOVEL_STAGE16_SCENARIO,Env:NOVEL_STAGE16_OUTPUT,Env:NOVEL_STAGE16_MEMORY_GATE -ErrorAction SilentlyContinue
    Pop-Location
}
