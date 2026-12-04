param(
    [Parameter(Mandatory)][string]$Sdk,
    [Parameter(Mandatory)][string]$Jdk,
    [Parameter(Mandatory)][string]$Output
)
$ErrorActionPreference = 'Stop'
$env:JAVA_HOME = $Jdk
$platform = Join-Path $Sdk 'platforms/android-35/android.jar'
$build = Join-Path $Sdk 'build-tools/36.0.0'
$fixture = Join-Path $PSScriptRoot '../test/fixtures/android_saf_faults'
$stage = Join-Path $env:TEMP ("stage8-fault-apk-" + [Guid]::NewGuid().ToString('N'))
$classes = Join-Path $stage 'classes'
$dex = Join-Path $stage 'dex'
New-Item -ItemType Directory -Path $classes,$dex | Out-Null
try {
    $unsigned = Join-Path $stage 'raw.apk'
    $aligned = Join-Path $stage 'aligned.apk'
    & "$build/aapt2.exe" link -I $platform --manifest "$fixture/AndroidManifest.xml" -o $unsigned
    if ($LASTEXITCODE -ne 0) { throw 'aapt2 failed' }
    & "$Jdk/bin/javac.exe" -source 8 -target 8 -classpath $platform -d $classes "$fixture/FaultDocuments.java"
    if ($LASTEXITCODE -ne 0) { throw 'javac failed' }
    & "$build/d8.bat" --lib $platform --min-api 24 --output $dex "$classes/jp/novelwork/stage8/FaultDocuments.class"
    if ($LASTEXITCODE -ne 0) { throw 'd8 failed' }
    & "$Jdk/bin/jar.exe" uf $unsigned -C $dex classes.dex
    if ($LASTEXITCODE -ne 0) { throw 'jar failed' }
    & "$build/zipalign.exe" -f 4 $unsigned $aligned
    if ($LASTEXITCODE -ne 0) { throw 'zipalign failed' }
    & "$build/apksigner.bat" sign --ks "$env:USERPROFILE/.android/debug.keystore" --ks-pass pass:android --key-pass pass:android --out $Output $aligned
    if ($LASTEXITCODE -ne 0) { throw 'apksigner failed' }
} finally {
    $resolved = (Resolve-Path -LiteralPath $stage).Path
    $tempRoot = (Resolve-Path -LiteralPath $env:TEMP).Path
    if ($resolved -eq (Join-Path $tempRoot (Split-Path $stage -Leaf))) {
        Remove-Item -LiteralPath $resolved -Recurse -Force
    }
}
