param([switch]$Check, [string]$OutputDirectory, [switch]$VerifyServerTls)
$ErrorActionPreference = 'Stop'
$source = (Resolve-Path (Join-Path $PSScriptRoot '..\..\..\..')).Path
$project = Split-Path $source
$configPath = Join-Path $project (-join ([char[]](0x670D,0x52A1,0x5668,0x914D,0x7F6E)) + '.json')
$config = Get-Content -LiteralPath $configPath -Raw -Encoding UTF8 | ConvertFrom-Json
$hostName = [string]$config.(-join ([char[]](0x57DF,0x540D)))
$portValue = $config.(-join ([char[]](0x7AEF,0x53E3)))
$certificate = [string]$config.(-join ([char[]](0x6839,0x8BC1,0x4E66)))
$version = [string]$config.(-join ([char[]](0x7248,0x672C)))
if ($hostName.Length -gt 253 -or $hostName -notmatch '^[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?(?:\.[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?)*$') {
    throw 'Use a DNS name or IPv4 address, without https://, port or path.'
}
$port = 0
if (![int]::TryParse([string]$portValue, [ref]$port) -or $port -lt 1 -or $port -gt 65535) { throw 'Port must be an integer from 1 to 65535.' }
if ($version -notmatch '^(\d{1,5})\.(\d{1,5})\.(\d{1,5})pe$') { throw 'Version must look like 1.7.8pe.' }
$parts = @([int]$Matches[1], [int]$Matches[2], [int]$Matches[3], 0)
if ($parts | Where-Object { $_ -gt 65535 }) { throw 'Each version number must be at most 65535.' }
$numeric = $parts -join '.'
if ([string]::IsNullOrWhiteSpace($certificate)) { throw 'Select a public root CA certificate (.crt) in the configuration.' }
if (![IO.Path]::IsPathRooted($certificate)) { $certificate = Join-Path $project $certificate }
$certificate = (Resolve-Path -LiteralPath $certificate).Path
$pem = Get-Content -LiteralPath $certificate -Raw -Encoding ASCII
if ($pem -cnotmatch '\A\s*-----BEGIN CERTIFICATE-----\s+([A-Za-z0-9+/=\s]+)-----END CERTIFICATE-----\s*\z') { throw 'Expected one public PEM certificate. Do not use a private key.' }
$root = New-Object System.Security.Cryptography.X509Certificates.X509Certificate2 -ArgumentList @(,[Convert]::FromBase64String($Matches[1]))
try {
    $constraints = $root.Extensions | Where-Object { $_.Oid.Value -eq '2.5.29.19' }
    if (!$constraints -or !$constraints.CertificateAuthority -or $root.Subject -ne $root.Issuer -or (Get-Date) -lt $root.NotBefore -or (Get-Date) -gt $root.NotAfter) { throw 'Expected a currently valid root CA certificate.' }
    Write-Host "Server: ${hostName}:$port   Version: $version"
    Write-Host "Root CA: $($root.Subject)   Thumbprint: $($root.Thumbprint)"
} finally { $root.Dispose() }
if ($VerifyServerTls) {
    $openssl = Get-Command openssl.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if (!$openssl) { throw 'Add OpenSSL to PATH to use -VerifyServerTls.' }
    $identityArgs = if ($hostName -match '^(\d{1,3}\.){3}\d{1,3}$') {
        @('-verify_ip', $hostName)
    } else { @('-servername', $hostName, '-verify_hostname', $hostName) }
    $previousPreference = $ErrorActionPreference
    try {
        $ErrorActionPreference = 'Continue'
        $tlsResult = '' | & $openssl.Source s_client -brief -connect "${hostName}:$port" -verify_return_error -CAfile $certificate @identityArgs 2>&1
        $tlsExit = $LASTEXITCODE
    } finally { $ErrorActionPreference = $previousPreference }
    if ($tlsExit -ne 0) {
        throw "Server TLS check failed. Confirm the server address and use the root CA that signed the live chain.`n$($tlsResult -join "`n")"
    }
    Write-Host 'Server TLS chain and identity verified against the configured root CA.'
}
if ($Check) { return }

$xmake = Get-Command xmake.exe -ErrorAction SilentlyContinue
$xmake = if ($xmake) { $xmake.Source } else { Join-Path $env:USERPROFILE 'xmake\xmake.exe' }
if (!(Test-Path -LiteralPath $xmake -PathType Leaf)) { throw 'xmake is missing. Install Xmake-io.Xmake and reopen this script.' }
$nsis = Get-Command makensis.exe -ErrorAction SilentlyContinue
$nsis = if ($nsis) { $nsis.Source } else { Join-Path ${env:ProgramFiles(x86)} 'NSIS\makensis.exe' }
if (!(Test-Path -LiteralPath $nsis -PathType Leaf)) { throw 'NSIS is missing. Install NSIS.NSIS, then run this script again.' }
$distribution = if ($OutputDirectory) { $OutputDirectory } else { Join-Path $project 'dist' }
New-Item -ItemType Directory -Force -Path $distribution | Out-Null
$installer = Join-Path $distribution "CrossDesk-$version-Setup-x64.exe"
$stagedInstaller = Join-Path $distribution ('.pending-' + [guid]::NewGuid().ToString('N') + '.tmp')
Push-Location $source
try {
    # 中间产物放到项目外：源码下不再出现 build 目录，缓存仍可复用。
    # 想改位置就设 CROSSDESK_PE_BUILDDIR。
    $buildDir = if ($env:CROSSDESK_PE_BUILDDIR) { $env:CROSSDESK_PE_BUILDDIR } else { Join-Path $env:LOCALAPPDATA 'crossdesk-pe-buildcache\windows' }
    New-Item -ItemType Directory -Force -Path $buildDir | Out-Null
    & $xmake f -p windows -a x64 -m release "--builddir=$buildDir" --CROSSDESK_PORTABLE=false --USE_CUDA=false --CROSSDESK_BUILD_DESKTOP=true --CROSSDESK_BUILD_CLI=false "--CROSSDESK_VERSION=$version" "--CROSSDESK_PE_HOST=$hostName" "--CROSSDESK_PE_PORT=$port" "--CROSSDESK_PE_ROOT_CA=$certificate" -y
    if ($LASTEXITCODE) { throw "xmake configuration failed ($LASTEXITCODE)." }
    & $xmake b -y crossdesk
    if ($LASTEXITCODE) { throw "CrossDesk build failed ($LASTEXITCODE)." }
    $payload = Join-Path $buildDir 'windows\x64\release'
    & $nsis /INPUTCHARSET UTF8 /V2 "/DVERSION=$version" "/DNUMERIC=$numeric" "/DOUTPUT=$stagedInstaller" "/DPAYLOAD=$payload" "/DLICENSE_FILE=$(Join-Path $source 'LICENSE')" (Join-Path $PSScriptRoot 'pe-installer.nsi')
    if ($LASTEXITCODE -or !(Test-Path -LiteralPath $stagedInstaller -PathType Leaf)) { throw 'NSIS packaging failed.' }
    Move-Item -LiteralPath $stagedInstaller -Destination $installer -Force
    Write-Host "Ready: $installer"
    try {
        $sha = [System.Security.Cryptography.SHA256]::Create()
        $stream = [IO.File]::OpenRead($installer)
        try { $hash = [BitConverter]::ToString($sha.ComputeHash($stream)).Replace('-', '') }
        finally { $stream.Dispose(); $sha.Dispose() }
        Write-Host "SHA256: $hash"
    } catch {
        Write-Host "SHA256 unavailable: $($_.Exception.Message)"
    }
} finally {
    Pop-Location
}
