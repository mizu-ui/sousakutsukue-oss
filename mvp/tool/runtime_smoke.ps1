param([switch]$Android)
$ErrorActionPreference = 'Stop'
$project = Split-Path $PSScriptRoot -Parent
$out = Join-Path $project ('test-output/runtime-' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force -Path $out | Out-Null
$root = Split-Path $project -Parent
$dist = Join-Path $root ([string][char]0x914D + [char]0x5E03)
$versionLine = Select-String -LiteralPath (Join-Path $project 'pubspec.yaml') -Pattern '^version:\s*(\d+\.\d+\.\d+)(?:\+\d+)?\s*$'
if (!$versionLine) { throw 'Release version is missing in pubspec.yaml' }
$version = $versionLine.Matches[0].Groups[1].Value
$dist = Join-Path $dist "v$version"
$env:NOVEL_WORKSPACE_TEST_DIR = $out
$documentDb = Join-Path $out ('' + [char]0x57F7 + [char]0x7B46 + '.db')
$runner = Join-Path $dist 'Windows/mvp.exe'
$env:NOVEL_CHECK_DB = $documentDb
$ready = @"
import os, pathlib, sqlite3
p = pathlib.Path(os.environ['NOVEL_CHECK_DB'])
try:
    with sqlite3.connect(p.as_uri() + '?mode=ro', uri=True, timeout=0.2) as db:
        initialized = db.execute('PRAGMA user_version').fetchone() == (3,)
except sqlite3.OperationalError:
    initialized = False
raise SystemExit(0 if initialized else 1)
"@
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
using System.Text;

public static class NovelSmokeWindow {
    private delegate bool WindowCallback(IntPtr window, IntPtr data);

    [DllImport("user32.dll")]
    private static extern bool EnumWindows(WindowCallback callback, IntPtr data);
    [DllImport("user32.dll")]
    private static extern uint GetWindowThreadProcessId(IntPtr window, out uint process);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern int GetClassName(IntPtr window, StringBuilder name, int size);
    [DllImport("user32.dll")]
    private static extern bool PostMessage(IntPtr window, uint message, IntPtr wParam, IntPtr lParam);

    public static IntPtr Find(int processId) {
        IntPtr result = IntPtr.Zero;
        EnumWindows(delegate(IntPtr window, IntPtr data) {
            uint owner;
            GetWindowThreadProcessId(window, out owner);
            if (owner != processId) return true;
            var name = new StringBuilder(128);
            GetClassName(window, name, name.Capacity);
            if (name.ToString() != "FLUTTER_RUNNER_WIN32_WINDOW") return true;
            result = window;
            return false;
        }, IntPtr.Zero);
        return result;
    }

    public static bool Close(IntPtr window) {
        return PostMessage(window, 0x0010, IntPtr.Zero, IntPtr.Zero);
    }
}
"@
foreach ($index in 1,2) {
    $app = Start-Process -FilePath $runner -WindowStyle Hidden -PassThru
    try {
        $until = (Get-Date).AddSeconds(35)
        do {
            $app.Refresh()
            if ($app.HasExited) { throw "Windows runner exited: $($app.ExitCode)" }
            $window = [NovelSmokeWindow]::Find($app.Id)
            if ($window -ne [IntPtr]::Zero -and (Test-Path -LiteralPath "$documentDb-wal")) {
                python -c $ready
                if ($LASTEXITCODE -eq 0) { break }
            }
            if ((Get-Date) -ge $until) { throw 'Windows workspace schema was not initialized' }
            Start-Sleep -Milliseconds 250
        } while ($true)
        Write-Output "WINDOWS_START_OK run=$index pid=$($app.Id)"
        if (![NovelSmokeWindow]::Close($window) -or !$app.WaitForExit(8000)) {
            throw 'Windows test runner did not close normally'
        }
        if (Test-Path -LiteralPath "$documentDb-wal") {
            throw 'Windows test runner did not close the library'
        }
    } finally {
        if (!$app.HasExited) { Stop-Process -Id $app.Id; $null = $app.WaitForExit(8000) }
    }
}
python -c "import os, pathlib, sqlite3; p=pathlib.Path(os.environ['NOVEL_CHECK_DB']); d=sqlite3.connect(p.as_uri()+'?mode=ro',uri=True); assert d.execute('PRAGMA integrity_check').fetchone()==('ok',); assert d.execute('PRAGMA user_version').fetchone()==(3,); print('WINDOWS_DB_OK')"
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

if (!$Android) { exit 0 }
$sdk = $env:ANDROID_HOME
if (!$sdk) { $sdk = Join-Path $env:LOCALAPPDATA 'Android/sdk' }
$adb = Join-Path $sdk 'platform-tools/adb.exe'
$target = 'emulator-5580'
$name = 'jp.novelwork.mvp'
if ((& $adb devices) -match '^emulator-5580\s') { throw 'Emulator port is already in use' }
$avd = Start-Process -FilePath (Join-Path $sdk 'emulator/emulator.exe') -ArgumentList '-avd','Medium_Phone_API_37.0','-port','5580','-read-only','-no-snapshot','-no-window','-no-audio','-gpu','swiftshader_indirect' -WindowStyle Hidden -PassThru
try {
    $until = (Get-Date).AddSeconds(360)
    $nextStatus = (Get-Date).AddSeconds(30)
    do {
        if ((& $adb devices) -match '^emulator-5580\s+device\s*$') {
            $boot = & $adb -s $target shell getprop sys.boot_completed 2>$null
            if ($boot -eq '1') { break }
        }
        if ((Get-Date) -ge $until) { throw 'AVD boot timed out' }
        if ((Get-Date) -ge $nextStatus) {
            Write-Output 'ANDROID_AVD_BOOT_WAIT'
            $nextStatus = (Get-Date).AddSeconds(30)
        }
        Start-Sleep -Seconds 3
    } while ($true)
    & $adb -s $target install (Join-Path $dist "Android/mvp-v$version-debug.apk")
    if ($LASTEXITCODE -ne 0) { throw 'Debug APK install failed' }
    & $adb -s $target shell am start -W -n "$name/.MainActivity"
    if ($LASTEXITCODE -ne 0) { throw 'Debug APK startup failed' }
    $env:NOVEL_ADB = $adb
    $env:NOVEL_ANDROID_DB = Join-Path $out 'android.db'
    $env:NOVEL_ANDROID_TARGET = $target
    $androidReady = @"
import os, pathlib, sqlite3, subprocess, time
p = pathlib.Path(os.environ['NOVEL_ANDROID_DB'])
command = [os.environ['NOVEL_ADB'], '-s', os.environ['NOVEL_ANDROID_TARGET'],
           'exec-out', 'run-as', 'jp.novelwork.mvp', 'cat',
           'files/library/' + chr(0x57F7) + chr(0x7B46) + '.db']
deadline = time.monotonic() + 30
while time.monotonic() < deadline:
    result = subprocess.run(command, capture_output=True, timeout=8)
    if result.returncode == 0 and result.stdout.startswith(b'SQLite format 3'):
        p.write_bytes(result.stdout)
        try:
            with sqlite3.connect(p.as_uri() + '?mode=ro', uri=True) as db:
                if db.execute('PRAGMA user_version').fetchone() == (3,) and db.execute('PRAGMA integrity_check').fetchone() == ('ok',):
                    print('ANDROID_DB_OK')
                    raise SystemExit(0)
        except sqlite3.DatabaseError:
            pass
    time.sleep(0.5)
raise SystemExit('Android workspace schema was not initialized')
"@
    python -c $androidReady
    if ($LASTEXITCODE -ne 0) { throw 'Android SQLite verification failed' }
    & $adb -s $target shell am force-stop $name
} finally {
    & $adb -s $target emu kill
}
