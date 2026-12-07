param([switch]$Check, [switch]$SkipExe, [switch]$SkipApk)
$ErrorActionPreference = 'Stop'
$source = Split-Path $PSScriptRoot
$project = Split-Path $source
$missing = @()
function Find-Tool($name, $fallback) {
    $tool = Get-Command $name -ErrorAction SilentlyContinue
    if ($tool) { return $tool.Source }
    if (Test-Path -LiteralPath $fallback -PathType Leaf) { return $fallback }
}

# Windows 盘符路径 -> WSL 路径。只用于写入 UTF-8 文件，不经过命令行参数，
# 以免中文目录名在 wsl.exe 的参数编码转换中变成乱码。
function ConvertTo-WslPath([string]$path) {
    $full = [IO.Path]::GetFullPath($path)
    if ($full -match '^([A-Za-z]):\\(.*)$') {
        $drive = $Matches[1].ToLowerInvariant()
        $rest = $Matches[2] -replace '\\', '/'
        return "/mnt/$drive/$rest"
    }
    throw "无法把路径转换为 WSL 路径：$path"
}

# wsl.exe 会向 stderr 打印代理/网络提示；在 Stop 策略下会被当成致命错误。
# 这两处探测只关心退出码，因此单独放宽策略并丢弃提示文本。
function Invoke-WslQuiet([string[]]$wslArgs) {
    $previous = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        & wsl.exe @wslArgs 2>&1 | Out-Null
        return $LASTEXITCODE
    }
    finally { $ErrorActionPreference = $previous }
}

$builder = Join-Path $source 'apps\desktop\scripts\windows\build-pe.ps1'
if (!$SkipExe) {
    $xmake = Find-Tool 'xmake.exe' "$env:USERPROFILE\xmake\xmake.exe"
    if (!$xmake) { $missing += 'Windows xmake：02 教程第 3 节' }
    $nsis = Find-Tool 'makensis.exe' "${env:ProgramFiles(x86)}\NSIS\makensis.exe"
    if (!$nsis) { $missing += 'NSIS：02 教程第 3 节' }
    $vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
    if (!(Test-Path -LiteralPath $vswhere)) { $missing += 'Visual Studio Build Tools：02 教程第 3 节' }
    else {
        $vs = & $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 Microsoft.VisualStudio.Component.VC.Llvm.Clang -property installationPath
        if (!$vs) { $missing += 'MSVC 和 Clang：02 教程第 3 节' }
    }
    $kitRoot = "${env:ProgramFiles(x86)}\Windows Kits\10\Include"
    $sdk = Get-ChildItem -LiteralPath $kitRoot -Directory -ErrorAction SilentlyContinue | Where-Object { Test-Path (Join-Path $_.FullName 'um\Windows.h') } | Select-Object -First 1
    if (!$sdk) { $missing += 'Windows SDK：02 教程第 3 节' }
}

$key = if ($env:CROSSDESK_PE_KEYSTORE) { $env:CROSSDESK_PE_KEYSTORE } else { Join-Path $env:USERPROFILE '.crossdesk-pe\crossdesk-pe.jks' }
$signPass = if ($env:CROSSDESK_PE_STORE_PASS) { $env:CROSSDESK_PE_STORE_PASS } else { 'crossdeskpe' }
if (!(Test-Path -LiteralPath $key -PathType Leaf)) {
    # 没有签名文件时用默认口令自动生成一把，免去第一次还要手敲密码。
    $keytool = Get-Command keytool.exe -ErrorAction SilentlyContinue
    if (!$keytool -and $env:JAVA_HOME) { $cand = Join-Path $env:JAVA_HOME 'bin\keytool.exe'; if (Test-Path -LiteralPath $cand) { $keytool = Get-Item -LiteralPath $cand } }
    if (!$keytool) { $missing += 'JDK（keytool 用来生成签名文件）：02 教程第 4.2 节' }
    else {
        New-Item -ItemType Directory -Force -Path (Split-Path -Parent $key) | Out-Null
        # keytool 把进度写到 stderr，在 Stop 策略下会被当成致命错误。
        $prevPref = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        try {
            & $keytool.Source -genkeypair -noprompt -keystore $key -alias crossdesk-pe -keyalg RSA -keysize 3072 -validity 10950 `
                -storepass $signPass -keypass $signPass -dname 'CN=CrossDesk PE, OU=PE, O=CrossDesk PE, C=CN' 2>&1 | Out-Null
        }
        finally { $ErrorActionPreference = $prevPref }
        if (!(Test-Path -LiteralPath $key -PathType Leaf)) { $missing += 'APK 签名文件生成失败：检查 JDK 是否完整（02 教程第 4.2 节）' }
        else { Write-Host ("  已生成 APK 签名文件：{0}`n  口令：{1}（请备份这个文件和口令，换掉后旧 APK 无法覆盖升级）" -f $key, $signPass) -ForegroundColor Cyan }
    }
}
if (Test-Path -LiteralPath $key -PathType Leaf) {
    $key = (Resolve-Path -LiteralPath $key).Path
    if ($key.StartsWith($project.TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase)) { $missing += 'APK 签名文件必须放到项目外：02 教程第 5 节' }
}

$configPath = Join-Path $project '服务器配置.json'
$examplePath = Join-Path $project '服务器配置.example.json'
$config = $null
if (!(Test-Path -LiteralPath $configPath)) {
    $hint = if (Test-Path -LiteralPath $examplePath) { '把 服务器配置.example.json 复制为 服务器配置.json，再按 02 教程第 1 节填写' } else { '按 02 教程第 1 节创建 服务器配置.json' }
    $missing += "服务器配置.json 不存在：$hint"
}
else {
    try {
        $config = Get-Content -LiteralPath $configPath -Raw -Encoding UTF8 | ConvertFrom-Json
        $rel = [string]$config.根证书
        $cert = if ([IO.Path]::IsPathRooted($rel)) { $rel } else { Join-Path $project $rel }
        if (!(Test-Path -LiteralPath $cert -PathType Leaf)) { $missing += "根证书不存在：$cert（02 教程第 1 节）" }
    }
    catch { $missing += "服务器配置.json 格式有误：$($_.Exception.Message)（02 教程第 1 节）" }
}

$runner = $null
if (Get-Command wsl.exe -ErrorAction SilentlyContinue) {
    if ((Invoke-WslQuiet @('-d', 'Ubuntu', '--', 'true')) -eq 0) {
        $runDir = Join-Path $env:LOCALAPPDATA 'crossdesk-pe-run'
        New-Item -ItemType Directory -Force -Path $runDir | Out-Null
        $marker = Join-Path $runDir ('started-' + [guid]::NewGuid().ToString('N'))
        $envFile = Join-Path $runDir 'env.sh'
        $runner = Join-Path $runDir 'run.sh'
        $envText = @(
            "APK_SCRIPT='$(ConvertTo-WslPath (Join-Path $source 'apps\android\scripts\build-pe-apk.sh'))'",
            "APK_DIST='$(if ($config) { ConvertTo-WslPath (Join-Path $project 'dist') } else { '' })'",
            "APK_KEYSTORE='$(if ($key -and (Test-Path -LiteralPath $key -PathType Leaf)) { ConvertTo-WslPath $key } else { '' })'",
            "RUN_MARKER='$(ConvertTo-WslPath $marker)'",
            'export APK_SCRIPT APK_DIST APK_KEYSTORE RUN_MARKER'
        ) -join "`n"
        [IO.File]::WriteAllText($envFile, $envText + "`n", (New-Object Text.UTF8Encoding($false)))
        $runnerText = @(
            '#!/usr/bin/env bash',
            "set -e",
            ". '$(ConvertTo-WslPath $envFile)'",
            ': > "$RUN_MARKER"',
            'if [ -n "$APK_KEYSTORE" ]; then export CROSSDESK_PE_KEYSTORE="$APK_KEYSTORE"; fi',
            'exec bash "$APK_SCRIPT" "$@"'
        ) -join "`n"
        [IO.File]::WriteAllText($runner, $runnerText + "`n", (New-Object Text.UTF8Encoding($false)))
        $runnerLinux = ConvertTo-WslPath $runner
        $checkExit = Invoke-WslQuiet @('-d', 'Ubuntu', '--', 'bash', $runnerLinux, '--check')
        if (!(Test-Path -LiteralPath $marker)) {
            $missing += 'WSL 调用失败：确认 `wsl -d Ubuntu` 能进入 Ubuntu（02 教程第 4.1 节）'
        }
        elseif ($checkExit -ne 0) {
            $missing += 'Ubuntu 构建依赖不齐（cmake/ninja/meson/gawk/JDK/SDK/NDK）：02 教程第 4 节'
        }
    }
    else { $missing += 'WSL Ubuntu 不可用：02 教程第 4.1 节' }
}
else { $missing += 'WSL 未安装：02 教程第 4.1 节' }

if ($missing.Count) {
    Write-Host '环境检查未通过，未开始编译。按项目的「教程」目录手动补齐：'
    foreach ($item in $missing) { Write-Host " - $item" }
    exit 1
}
Write-Host '环境检查通过。'
if ($Check) { exit 0 }

$dist = Join-Path $project 'dist'
New-Item -ItemType Directory -Force -Path $dist | Out-Null
# 固定暂存目录，避免每轮在项目根留下 .pe-stage-* 文件夹。
$stage = Join-Path $dist '.stage'
New-Item -ItemType Directory -Force -Path $stage | Out-Null
$stageLinux = ConvertTo-WslPath $stage
$exeName = "CrossDesk-$($config.版本)-Setup-x64.exe"
$apkName = "CrossDesk-$($config.版本)-arm64.apk"
$failed = @()

# 每个产物编译成功就立刻放进 dist，后面一步失败也不影响已经可用的安装包。
function Publish-Artifact([string]$name) {
    $from = Join-Path $stage $name
    if (!(Test-Path -LiteralPath $from -PathType Leaf)) { return $false }
    Move-Item -LiteralPath $from -Destination (Join-Path $dist $name) -Force
    Write-Host ("  -> {0}" -f (Join-Path $dist $name)) -ForegroundColor Green
    return $true
}

if (!$SkipExe) {
    Write-Host '编译 Windows 安装包 ...'
    $global:LASTEXITCODE = 0
    & $builder -OutputDirectory $stage
    if ($LASTEXITCODE -or !(Publish-Artifact $exeName)) {
        $failed += 'Windows 安装包'
        Write-Host '  Windows 安装包编译失败，见上方输出。' -ForegroundColor Red
    }
}

if (!$SkipApk) {
    Write-Host '编译 Android APK ...'
    # 口令已由上一步确定（默认 crossdeskpe，或你设的 CROSSDESK_PE_STORE_PASS），不再打断询问。
    $env:CROSSDESK_PE_STORE_PASS = $signPass
    if (!$env:CROSSDESK_PE_KEY_PASS) { $env:CROSSDESK_PE_KEY_PASS = $signPass }
    $env:CROSSDESK_PE_KEYSTORE = $key
    $env:WSLENV = (@($env:WSLENV, 'CROSSDESK_PE_KEYSTORE', 'CROSSDESK_PE_KEY_ALIAS', 'CROSSDESK_PE_STORE_PASS', 'CROSSDESK_PE_KEY_PASS') | Where-Object { $_ }) -join ':'
    $previousPreference = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try { & wsl.exe -d Ubuntu -- bash $runnerLinux $stageLinux; $apkExit = $LASTEXITCODE }
    finally { $ErrorActionPreference = $previousPreference }
    if ($apkExit -or !(Publish-Artifact $apkName)) {
        $failed += 'Android APK'
        Write-Host '  APK 编译失败，见上方输出。' -ForegroundColor Red
        if ($apkExit) { Write-Host ("  若提示口令错误：你的签名文件不是用默认口令建的，先设置 `$env:CROSSDESK_PE_STORE_PASS='你的口令' 再重跑。") -ForegroundColor Yellow }
    }
}

Write-Host ''
foreach ($name in @($exeName, $apkName)) {
    $path = Join-Path $dist $name
    if (Test-Path -LiteralPath $path -PathType Leaf) {
        Write-Host ("可用产物：{0}  {1:N1} MB" -f $path, ((Get-Item $path).Length / 1MB))
    }
}
if ($failed.Count) {
    Write-Host ("以下项目没有产出：{0}" -f ($failed -join '、')) -ForegroundColor Yellow
    exit 1
}
Write-Host '构建完成：安装包和 APK 都在 dist。' -ForegroundColor Green
