param([switch]$Check, [switch]$SkipExe, [switch]$SkipApk)
$ErrorActionPreference = 'Stop'
$source = Split-Path $PSScriptRoot
$project = Split-Path $source
$missing = @()
# 旧版本把中间文件堆在 源码\build（可达 1.4 GB）。新版改到项目外，
# 这里把历史残留挪走，让项目目录保持干净；不留在项目里也不占 Git。
$legacyBuild = Join-Path $source 'build'
if (!$Check -and (Test-Path -LiteralPath $legacyBuild)) {
    $trash = Join-Path $env:TEMP ('crossdesk-pe-oldbuild-' + [guid]::NewGuid().ToString('N'))
    try {
        Move-Item -LiteralPath $legacyBuild -Destination $trash -Force
        Write-Host "已把旧的 源码\build 移出项目（$trash，系统会自动清理）。"
    }
    catch {
        Write-Host '提示：源码\build 是旧版残留，删不掉就手动删除，新版不会再用它。' -ForegroundColor Yellow
    }
}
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

$runDir = Join-Path $env:LOCALAPPDATA 'crossdesk-pe-run'
$markerPath = Join-Path $runDir ('started-' + [guid]::NewGuid().ToString('N'))
# 生成 WSL 端的小启动器：中文路径写进 UTF-8 文件，命令行只出现纯英文路径。
function Write-WslRunner([string]$keystoreWin, [string]$distWin) {
    New-Item -ItemType Directory -Force -Path $runDir | Out-Null
    $envFile = Join-Path $runDir 'env.sh'
    $runner = Join-Path $runDir 'run.sh'
    $keyLinux = ''
    if ($keystoreWin -and (Test-Path -LiteralPath $keystoreWin -PathType Leaf)) { $keyLinux = ConvertTo-WslPath $keystoreWin }
    $envText = @(
        "APK_SCRIPT='$(ConvertTo-WslPath (Join-Path $source 'apps\android\scripts\build-pe-apk.sh'))'",
        "APK_DIST='$(if ($distWin) { ConvertTo-WslPath $distWin } else { '' })'",
        "APK_KEYSTORE='$keyLinux'",
        "RUN_MARKER='$(ConvertTo-WslPath $markerPath)'",
        'export APK_SCRIPT APK_DIST APK_KEYSTORE RUN_MARKER'
    ) -join "`n"
    [IO.File]::WriteAllText($envFile, $envText + "`n", (New-Object Text.UTF8Encoding($false)))
    $runnerText = @(
        '#!/usr/bin/env bash',
        'set -e',
        ". '$(ConvertTo-WslPath $envFile)'",
        ': > "$RUN_MARKER"',
        'if [ -n "$APK_KEYSTORE" ]; then export CROSSDESK_PE_KEYSTORE="$APK_KEYSTORE"; fi',
        'exec bash "$APK_SCRIPT" "$@"'
    ) -join "`n"
    [IO.File]::WriteAllText($runner, $runnerText + "`n", (New-Object Text.UTF8Encoding($false)))
    return (ConvertTo-WslPath $runner)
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
$defaultPass = 'crossdeskpe'
$signPass = $env:CROSSDESK_PE_STORE_PASS

# 签名文件缺失不拦编译：编 APK 时会用选定口令自动生成。
function Resolve-SigningPassword {
    if ($signPass) { return $signPass }
    if ($env:CROSSDESK_PE_NONINTERACTIVE) { return $defaultPass }
    Write-Host '  APK 需要签名才能安装。口令直接回车 = 默认 crossdeskpe；也可以填你自己的口令。'
    $secure = Read-Host 'APK 签名口令（输入不回显，回车用默认值）' -AsSecureString
    $plain = ''
    if ($secure.Length -gt 0) {
        $plain = [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure))
    }
    $global:signPass = if ($plain) { $plain } else { $defaultPass }
    return $global:signPass
}

function Ensure-Keystore {
    if (Test-Path -LiteralPath $key -PathType Leaf) { return $true }
    $keytool = Get-Command keytool.exe -ErrorAction SilentlyContinue
    if (!$keytool -and $env:JAVA_HOME) {
        $cand = Join-Path $env:JAVA_HOME 'bin\keytool.exe'
        if (Test-Path -LiteralPath $cand) { $keytool = Get-Item -LiteralPath $cand }
    }
    if (!$keytool) {
        Write-Host '  找不到 keytool（JDK），无法生成签名文件：见 02 教程第 4.2 节。' -ForegroundColor Red
        return $false
    }
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $key) | Out-Null
    # keytool 把进度写到 stderr，在 Stop 策略下会被当成致命错误。
    $prevPref = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        & $keytool.Source -genkeypair -noprompt -keystore $key -alias crossdesk-pe -keyalg RSA -keysize 3072 -validity 10950 `
            -storepass $signPass -keypass $signPass -dname 'CN=CrossDesk PE, OU=PE, O=CrossDesk PE, C=CN' 2>&1 | Out-Null
    }
    finally { $ErrorActionPreference = $prevPref }
    if (!(Test-Path -LiteralPath $key -PathType Leaf)) {
        Write-Host '  签名文件生成失败：检查 JDK 是否完整（02 教程第 4.2 节）。' -ForegroundColor Red
        return $false
    }
    Write-Host ("  已生成 APK 签名文件：{0}`n  口令：{1}（请备份这个文件和口令；换掉后旧 APK 无法覆盖升级）" -f $key, $signPass) -ForegroundColor Cyan
    return $true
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
        $runnerLinux = Write-WslRunner $key (Join-Path $project 'dist')
        $runner = $runnerLinux
        $checkExit = Invoke-WslQuiet @('-d', 'Ubuntu', '--', 'bash', $runnerLinux, '--check')
        if (!(Test-Path -LiteralPath $markerPath)) {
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
    & $builder -OutputDirectory $stage -VerifyServerTls
    if ($LASTEXITCODE -or !(Publish-Artifact $exeName)) {
        $failed += 'Windows 安装包'
        Write-Host '  Windows 安装包编译失败，见上方输出。' -ForegroundColor Red
    }
}

if (!$SkipApk) {
    Write-Host '编译 Android APK ...'
    $signPass = Resolve-SigningPassword
    if (!(Ensure-Keystore)) { $failed += 'Android APK（签名文件不可用）' }
    else {
        Write-Host ("  使用签名文件：{0}" -f $key)
        $env:CROSSDESK_PE_STORE_PASS = $signPass
        if (!$env:CROSSDESK_PE_KEY_PASS) { $env:CROSSDESK_PE_KEY_PASS = $signPass }
        # 启动器在签名文件就绪后重建，确保 WSL 拿到的路径真实存在。
        $runnerLinux = Write-WslRunner $key $dist
        $env:WSLENV = (@($env:WSLENV, 'CROSSDESK_PE_KEY_ALIAS', 'CROSSDESK_PE_STORE_PASS', 'CROSSDESK_PE_KEY_PASS') | Where-Object { $_ }) -join ':'
        $previousPreference = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        try { & wsl.exe -d Ubuntu -- bash $runnerLinux $stageLinux; $apkExit = $LASTEXITCODE }
        finally { $ErrorActionPreference = $previousPreference }
        if ($apkExit -or !(Publish-Artifact $apkName)) {
            $failed += 'Android APK'
            Write-Host '  APK 编译失败，见上方输出。' -ForegroundColor Red
            if ($apkExit) { Write-Host ("  若提示口令错误：这个签名文件不是用当前口令建的，先设置 `$env:CROSSDESK_PE_STORE_PASS='正确口令' 再重跑。") -ForegroundColor Yellow }
        }
    }
}

Write-Host ''
Write-Host '==================================================================' -ForegroundColor Cyan
Write-Host ' 交付物只有下面这些，双击安装包即可安装：' -ForegroundColor Cyan
Write-Host '==================================================================' -ForegroundColor Cyan
$produced = @()
foreach ($name in @($exeName, $apkName)) {
    $path = Join-Path $dist $name
    if (Test-Path -LiteralPath $path -PathType Leaf) {
        $produced += $path
        Write-Host ("  {0}" -f $path) -ForegroundColor Green
        Write-Host ("     {0:N1} MB" -f ((Get-Item $path).Length / 1MB))
    }
}
Write-Host ''
Write-Host '  说明：源码下的 build 目录只是编译中间文件（exe/dll/lib/exp），' -ForegroundColor DarkGray
Write-Host '        不是安装包，别拿去分发。' -ForegroundColor DarkGray
if ($failed.Count) {
    Write-Host ("以下项目没有产出：{0}" -f ($failed -join '、')) -ForegroundColor Yellow
    exit 1
}
Write-Host '构建完成。' -ForegroundColor Green
# 交互运行时直接把产物文件夹弹出来，省得自己找。
if ((-not [Console]::IsInputRedirected) -and $produced.Count) {
    try { Start-Process -FilePath explorer.exe -ArgumentList $dist } catch { }
}
