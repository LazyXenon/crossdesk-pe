param([switch]$Check)
$ErrorActionPreference = 'Stop'
$source = Split-Path $PSScriptRoot
$project = Split-Path $source
$missing = @()
function Find-Tool($name, $fallback) {
    $tool = Get-Command $name -ErrorAction SilentlyContinue
    if ($tool) { return $tool.Source }
    if (Test-Path -LiteralPath $fallback -PathType Leaf) { return $fallback }
}
$builder = Join-Path $source 'apps\desktop\scripts\windows\build-pe.ps1'
$xmake = Find-Tool 'xmake.exe' "$env:USERPROFILE\xmake\xmake.exe"
if (!$xmake) { $missing += 'Windows xmake: 02 教程第 2 节' }
$nsis = Find-Tool 'makensis.exe' "${env:ProgramFiles(x86)}\NSIS\makensis.exe"
if (!$nsis) { $missing += 'NSIS: 02 教程第 2 节' }
$vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
if (!(Test-Path -LiteralPath $vswhere)) { $missing += 'Visual Studio Build Tools: 02 教程第 2 节' }
else {
    $vs = & $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 Microsoft.VisualStudio.Component.VC.Llvm.Clang -property installationPath
    if (!$vs) { $missing += 'MSVC 和 Clang: 02 教程第 2 节' }
}
$kitRoot = "${env:ProgramFiles(x86)}\Windows Kits\10\Include"
$sdk = Get-ChildItem -LiteralPath $kitRoot -Directory -ErrorAction SilentlyContinue | Where-Object { Test-Path (Join-Path $_.FullName 'um\Windows.h') } | Select-Object -First 1
if (!$sdk) { $missing += 'Windows SDK: 02 教程第 2 节' }
$key = if ($env:CROSSDESK_PE_KEYSTORE) { $env:CROSSDESK_PE_KEYSTORE } else { Join-Path $env:USERPROFILE '.crossdesk-pe\crossdesk-pe.jks' }
if (!(Test-Path -LiteralPath $key -PathType Leaf)) { $missing += '项目外的 APK 签名文件: 03 教程第 4 节' }
else {
    $key = (Resolve-Path -LiteralPath $key).Path
    if ($key.StartsWith($project.TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase)) { $missing += 'APK 签名文件必须放到项目外: 03 教程第 4 节' }
}
$linuxScript = $null
if (Get-Command wsl.exe -ErrorAction SilentlyContinue) {
    $linuxScript = & wsl.exe -d Ubuntu -- wslpath -a -u ((Join-Path $source 'apps\android\scripts\build-pe-apk.sh').Replace('\','/'))
    if ($LASTEXITCODE -eq 0 -and $linuxScript) {
        & wsl.exe -d Ubuntu -- bash $linuxScript --check
        if ($LASTEXITCODE) { $missing += 'Ubuntu 构建依赖: 03 教程第 2 至 3 节' }
    } else { $missing += 'WSL Ubuntu: 03 教程第 1 节' }
} else { $missing += 'WSL Ubuntu: 03 教程第 1 节' }
try { & $builder -Check; $config = Get-Content -LiteralPath (Join-Path $project '服务器配置.json') -Raw -Encoding UTF8 | ConvertFrom-Json }
catch { $missing += "服务器配置或根证书: 02 教程第 1 节（$($_.Exception.Message)）" }
if ($missing.Count) {
    Write-Host '环境检查未通过，未开始编译。按项目的「教程」目录手动补齐：'
    foreach ($item in $missing) { Write-Host " - $item" }
    exit 1
}
Write-Host '环境检查通过。'
if ($Check) { exit 0 }
$dist = Join-Path $project 'dist'
$stage = Join-Path $project ('.pe-stage-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force -Path $stage | Out-Null
$linuxStage = & wsl.exe -d Ubuntu -- wslpath -a -u ($stage.Replace('\','/'))
if ($LASTEXITCODE -or !$linuxStage) { throw 'WSL 构建目录映射失败。' }
$keyLinux = & wsl.exe -d Ubuntu -- wslpath -a -u ($key.Replace('\','/'))
if ($LASTEXITCODE -or !$keyLinux) { throw 'WSL 签名文件路径映射失败。' }
$env:CROSSDESK_PE_KEYSTORE = $keyLinux
$env:WSLENV = (@($env:WSLENV, 'CROSSDESK_PE_KEYSTORE', 'CROSSDESK_PE_KEY_ALIAS', 'CROSSDESK_PE_STORE_PASS', 'CROSSDESK_PE_KEY_PASS') | Where-Object {$_}) -join ':'
$global:LASTEXITCODE = 0
& $builder -OutputDirectory $stage
if ($LASTEXITCODE) { throw 'EXE 编译失败。' }
& wsl.exe -d Ubuntu -- bash $linuxScript $linuxStage
if ($LASTEXITCODE) { throw 'APK 编译失败；dist 中的旧成品未被覆盖。' }
$names = @("CrossDesk-$($config.版本)-Setup-x64.exe", "CrossDesk-$($config.版本)-arm64.apk")
foreach ($name in $names) { if (!(Test-Path -LiteralPath (Join-Path $stage $name) -PathType Leaf)) { throw "缺少本轮产物 $name" } }
New-Item -ItemType Directory -Force -Path $dist | Out-Null
foreach ($name in $names) {
    Move-Item -LiteralPath (Join-Path $stage $name) -Destination (Join-Path $dist $name) -Force
    Write-Host (Join-Path $dist $name)
}
Write-Host 'EXE 与 APK 已全部构建完成。'
