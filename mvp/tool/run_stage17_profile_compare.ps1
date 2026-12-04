param(
    [Parameter(Mandatory)][string]$BaselineMvp,
    [ValidateRange(1, 10)][int]$Trials = 2,
    [ValidateSet(3, 4)][int[]]$Cases = @(3,4)
)

$ErrorActionPreference = 'Stop'
$current = Split-Path -Parent $PSScriptRoot
$baseline = (Resolve-Path -LiteralPath $BaselineMvp).Path
$oldLocal = $env:LOCALAPPDATA
$oldCase = $env:NOVEL_REFERENCE_PROFILE_CASE
$oldOutputs = $env:FLUTTER_TEST_OUTPUTS_DIR
$lab = New-Item -ItemType Directory -Path (Join-Path $current ('test-output/stage17-profile-' + [Guid]::NewGuid().ToString('N')))
$target = 'integration_test/reference_tabs_profile_test.dart'
$driver = 'test_driver/manuscript_input_profile_test.dart'
$sources = [ordered]@{ before = $baseline; after = $current }

function Invoke-InLab([string]$directory, [string]$label, [scriptblock]$action) {
    $env:LOCALAPPDATA = (New-Item -ItemType Directory -Path (Join-Path $lab.FullName $label)).FullName
    $env:FLUTTER_TEST_OUTPUTS_DIR = $env:LOCALAPPDATA
    Push-Location -LiteralPath $directory
    try {
        & $action
        if ($LASTEXITCODE) { throw "Flutter failed in $label" }
    } finally {
        Pop-Location
    }
}

try {
    Write-Output $lab.FullName
    foreach ($side in $sources.Keys) {
        Invoke-InLab $sources[$side] "$side-build" {
            flutter build windows --profile --no-pub --target $target
        }
    }
    for ($round = 1; $round -le $Trials; $round++) {
        foreach ($case in $Cases) {
            $env:NOVEL_REFERENCE_PROFILE_CASE = "$case"
            $order = if ($round % 2 -eq 1) { 'before','after' } else { 'after','before' }
            foreach ($side in $order) {
                $label = "$side-$case-$round"
                $log = Join-Path $lab.FullName "$label.log"
                Invoke-InLab $sources[$side] $label {
                    flutter drive --no-pub --profile -d windows --target $target --driver $driver --use-application-binary build/windows/x64/runner/Profile/mvp.exe *> $log
                }
                $result = Join-Path $env:FLUTTER_TEST_OUTPUTS_DIR 'integration_response_data.json'
                if (!(Test-Path -LiteralPath $result)) { throw "Missing profile result in $log" }
                Copy-Item -LiteralPath $result -Destination (Join-Path $lab.FullName "$label.json")
                Write-Output $label
            }
        }
    }
} finally {
    $env:LOCALAPPDATA = $oldLocal
    $env:NOVEL_REFERENCE_PROFILE_CASE = $oldCase
    $env:FLUTTER_TEST_OUTPUTS_DIR = $oldOutputs
}
