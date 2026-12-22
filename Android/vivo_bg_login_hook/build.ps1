# Build the MaaPVZ vivo background-login LSPosed module.
#
# Usage:
#   $env:ANDROID_HOME = 'D:\Android\sdk'
#   $env:JAVA_HOME = 'D:\Android\Android Studio\jbr'
#   ./build.ps1
#
# Needs: Android SDK platform + build-tools, JDK 17+ (javac/jar/keytool).
param(
    [string]$AndroidSdk = $env:ANDROID_HOME,
    [string]$JdkHome = $env:JAVA_HOME
)

$ErrorActionPreference = 'Stop'
if (-not $AndroidSdk) { throw 'ANDROID_HOME is not set. Pass -AndroidSdk <path>.' }
if (-not $JdkHome) { throw 'JAVA_HOME is not set. Pass -JdkHome <path>.' }

$root = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location $root

$javac = Join-Path $JdkHome 'bin\javac.exe'
$jar = Join-Path $JdkHome 'bin\jar.exe'
$keytool = Join-Path $JdkHome 'bin\keytool.exe'
$buildTools = Get-ChildItem (Join-Path $AndroidSdk 'build-tools') -Directory |
    Sort-Object { [version]$_.Name } -Descending | Select-Object -First 1
if (-not $buildTools) { throw "No build-tools under $AndroidSdk\\build-tools" }
$platform = Get-ChildItem (Join-Path $AndroidSdk 'platforms') -Directory |
    Sort-Object Name -Descending | Select-Object -First 1
if (-not $platform) { throw "No platforms under $AndroidSdk\\platforms" }
$androidJar = Join-Path $platform.FullName 'android.jar'

$aapt2 = Join-Path $buildTools.FullName 'aapt2.exe'
$d8 = Join-Path $buildTools.FullName 'd8.bat'
$zipalign = Join-Path $buildTools.FullName 'zipalign.exe'
$apksigner = Join-Path $buildTools.FullName 'apksigner.bat'
$apiJar = Join-Path $root 'libs\api-82.jar'
$keystore = Join-Path $root 'keystore\maapvz.keystore'

if (-not (Test-Path $apiJar)) {
    New-Item -ItemType Directory -Force (Join-Path $root 'libs') | Out-Null
    & curl.exe -sS -L --max-time 60 -o $apiJar 'https://api.xposed.info/de/robv/android/xposed/api/82/api-82.jar'
    if (-not (Test-Path $apiJar)) { throw 'Failed to download Xposed API jar.' }
}

$env:JAVA_HOME = $JdkHome
$env:Path = (Join-Path $JdkHome 'bin') + ';' + $env:Path

$build = Join-Path $root 'build'
if (Test-Path $build) { Remove-Item -Recurse -Force $build }
New-Item -ItemType Directory -Force (Join-Path $build 'classes'), (Join-Path $build 'dex') | Out-Null

& $javac -encoding UTF-8 -source 8 -target 8 -Xlint:-options -cp "$androidJar;$apiJar" `
    -d (Join-Path $build 'classes') (Join-Path $root 'src\com\maapvz\vivohook\Hook.java')
if ($LASTEXITCODE -ne 0) { throw 'javac failed' }

& $jar cf (Join-Path $build 'classes.jar') -C (Join-Path $build 'classes') .
if ($LASTEXITCODE -ne 0) { throw 'jar failed' }

& $d8 --lib $androidJar --min-api 26 --output (Join-Path $build 'dex') (Join-Path $build 'classes.jar')
if ($LASTEXITCODE -ne 0) { throw 'd8 failed' }

& $aapt2 link -o (Join-Path $build 'base.apk') -I $androidJar `
    --manifest (Join-Path $root 'AndroidManifest.xml') --min-sdk-version 26 --target-sdk-version 36
if ($LASTEXITCODE -ne 0) { throw 'aapt2 failed' }

Add-Type -AssemblyName System.IO.Compression.FileSystem
$zip = [System.IO.Compression.ZipFile]::Open((Join-Path $build 'base.apk'), 'Update')
try {
    [System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile(
        $zip, (Join-Path $build 'dex\classes.dex'), 'classes.dex', 'Optimal') | Out-Null
    [System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile(
        $zip, (Join-Path $root 'assets\xposed_init'), 'assets/xposed_init', 'Optimal') | Out-Null
} finally {
    $zip.Dispose()
}

& $zipalign -f 4 (Join-Path $build 'base.apk') (Join-Path $build 'aligned.apk')
if ($LASTEXITCODE -ne 0) { throw 'zipalign failed' }

New-Item -ItemType Directory -Force (Join-Path $root 'dist') | Out-Null
$out = Join-Path $root 'dist\vivo_bg_login_hook.apk'
& $apksigner sign --ks $keystore --ks-pass pass:android --key-pass pass:android --out $out (Join-Path $build 'aligned.apk')
if ($LASTEXITCODE -ne 0) { throw 'apksigner failed' }

Write-Host "Built $out"
