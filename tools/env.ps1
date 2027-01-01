# Toolchain environment for the dsh-go Wear OS build.
# Everything (SDK, caches, config) lives inside the session workspace.
$Root = Split-Path -Parent $PSScriptRoot

$env:JAVA_HOME = Join-Path $Root 'env\jdk'
$env:ANDROID_HOME = Join-Path $Root 'env\android-sdk'
$env:ANDROID_SDK_ROOT = $env:ANDROID_HOME
$env:FLUTTER_STORAGE_BASE_URL = 'https://storage.flutter-io.cn'
$env:PUB_HOSTED_URL = 'https://pub.flutter-io.cn'
$env:PUB_CACHE = Join-Path $Root 'env\pub-cache'
$env:GRADLE_USER_HOME = Join-Path $Root 'env\gradle-home'

# Redirect home/config dirs so the Flutter and Gradle tools never write outside
# the workspace (the CLI sandbox denies those paths).
$env:HOME = Join-Path $Root 'env\home'
$env:USERPROFILE = $env:HOME
$env:APPDATA = Join-Path $env:HOME 'AppData\Roaming'
$env:LOCALAPPDATA = Join-Path $env:HOME 'AppData\Local'
foreach ($d in @($env:HOME, $env:APPDATA, $env:LOCALAPPDATA, $env:PUB_CACHE, $env:GRADLE_USER_HOME)) {
    if (-not (Test-Path $d)) { New-Item -ItemType Directory -Force -Path $d | Out-Null }
}

$env:Path = @(
    (Join-Path $Root 'env\flutter\bin'),
    (Join-Path $Root 'env\jdk\bin'),
    (Join-Path $Root 'env\android-sdk\platform-tools'),
    (Join-Path $Root 'env\git\cmd'),
    $env:Path
) -join ';'

$env:PYTHONIOENCODING = 'utf-8'
$env:PY = 'C:\Users\ikjyg\.dsh\dsh-runtimes\dsh-primary-runtime\dependencies\python\python.exe'
