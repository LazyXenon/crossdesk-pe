# 02 Windows 一键编译

## 1. 填服务器配置

把 FinalShell 下载的公开根证书原件放进 `源码\证书\`，保留文件内容。然后用记事本打开项目根目录的 `服务器配置.json`。

```json
{
  "域名": "crossdesk.example.com",
  "端口": 9099,
  "根证书": "源码/证书/api.crossdesk.cn_root.crt",
  "版本": "1.7.8pe"
}
```

`crossdesk.example.com` 是示例，保存前换成实际信令域名。域名只填主机名，端口写数字。证书路径以项目根目录为起点，用 `/` 分隔。换服务器时更新这三个值，再重新打包。根证书是公开的 `.crt` 文件，私钥留在服务端。下载步骤见 [01 服务端教程](01-服务端安装-FinalShell.md)。

## 2. 首次手动安装 Windows 环境

打开 PowerShell，缺哪项就执行对应命令。安装结束后重新打开终端。Windows SDK 可在 Visual Studio Installer 的「单个组件」里确认或补装。

```powershell
winget install --id Microsoft.VisualStudio.2022.BuildTools -e --override '--wait --passive --add Microsoft.VisualStudio.Workload.VCTools --add Microsoft.VisualStudio.Component.VC.Llvm.Clang --includeRecommended'
winget install --id Xmake-io.Xmake -e
winget install --id NSIS.NSIS -e
```

使用 xmake 3.1.1 或以上、支持 Unicode 的 NSIS 3，以及包含 MSVC、Clang 和 Windows SDK 的 Build Tools。如果 `xmake --version` 找不到程序，把 xmake 所在目录加入用户 `Path`，再重开终端。Android 所需的 WSL、SDK、NDK、JDK 和签名文件按 [03 安卓教程](03-安卓编译.md) 手动准备。

## 3. 检查并生成两份成品

双击 `源码\一键编译.cmd`。环境缺项时，窗口会列出对应的教程章节。装齐后再次双击。如果只想先检查，在 `源码` 目录运行 `cmd /c 一键编译.cmd -Check`。

两端都构建成功后，到项目根目录的 `dist` 取以下两个文件，文件名会跟随配置表的版本。

- `CrossDesk-1.7.8pe-Setup-x64.exe`
- `CrossDesk-1.7.8pe-arm64.apk`

如果窗口提示 APK 签名口令，请在窗口里输入。已有手机安装需要覆盖升级时，继续使用原来的签名文件。不要把它和安装成品一起发出去。

## 4. 安装和验收

再次打开安装包时，已安装的电脑会显示维护页面。先从托盘退出 CrossDesk，然后选择「修复安装」或「卸载 CrossDesk PE」。也可通过 Windows「设置 → 应用」发起卸载。卸载会清理当前安装的服务、自启动和相关注册表项；保留设备 ID、个人设置、共享驱动和 Windows 使用历史。

从系统托盘退出运行中的 CrossDesk，双击成品 EXE，在 Windows 权限窗口点「是」。安装器会部署到 `Program Files\CrossDesk PE`，注册服务、创建快捷方式并打开客户端。应用程序文件放在受保护目录，因为服务以系统权限运行。接收文件的位置可在客户端的「设置 → 文件保存路径」单独选择。

启动后，底部应显示「已连接服务器」。如需排查，在 `%LOCALAPPDATA%\CrossDesk\logs\minirtc.log` 看本次启动是否有 `Loaded embedded CrossDesk root CA` 和 `Login successful`。换域名后若有证书错误，先确认新域名与服务器证书中的名称一致，再核对配置表指向的根证书。










<!-- GitHub 会折叠 Markdown 源文件中的空行；用换行标签保留可见留白。 -->
<br><br><br><br><br><br><br><br><br><br>

## 古法编译

不双击「一键编译」，改用终端逐条执行。先按上面的第 1、2 节填好配置、装齐 Windows 工具；要编 APK，再按 [03 安卓编译](03-安卓编译.md) 装齐 WSL 工具并准备签名文件。**每个编号单独复制执行，成功后再做下一条。**

### Windows：用 PowerShell 编出单 EXE

**1. 在 VS Code 打开 `源码` 文件夹，选择「终端 → 新建终端」，终端类型选 PowerShell。** 后面的命令就在这个终端逐条执行。先确认当前目录是 `源码`：

```powershell
Get-Location
```

**2. 检查服务器配置和根证书。** 如果报错，先改项目根目录的配置表。

```powershell
& '.\apps\desktop\scripts\windows\build-pe.ps1' -Check
```

**3. 编译并打包。** 先从托盘退出旧客户端，再执行下面这条。它会调用 xmake 和 NSIS，只生成 Windows EXE。

```powershell
& '.\apps\desktop\scripts\windows\build-pe.ps1'
```

看到 `Ready:` 后，到项目根目录的 `dist` 找安装包。

### Android：从终端单独编出签名 APK

Android 用项目自带的 Bash 构建脚本单独执行。它负责同步源码、编译原生库、生成隐私与许可资源，再用 Gradle 打包及签名，不会重编 Windows。

**1. 继续在 VS Code 的 PowerShell 终端操作，把脚本和签名文件的路径转换成 WSL 路径。** 如果签名文件放在别处，只改 `$key`。密钥放在项目外，口令等签名程序提示时再输入。

```powershell
$script = (Join-Path (Get-Location).Path 'apps\android\scripts\build-pe-apk.sh').Replace('\','/')
$key = Join-Path $env:USERPROFILE '.crossdesk-pe\crossdesk-pe.jks'
$linuxScript = wsl.exe -d Ubuntu -- wslpath -a -u $script
$linuxKey = wsl.exe -d Ubuntu -- wslpath -a -u ($key.Replace('\','/'))
```

**2. 检查 Android 环境。** 缺工具就按 03 教程补齐，不跳过检查。

```powershell
wsl.exe -d Ubuntu -- bash $linuxScript --check
```

**3. 编译、打包和签名。** 非默认签名别名需另传 `CROSSDESK_PE_KEY_ALIAS`；已有安装要覆盖升级时使用原签名文件。

```powershell
wsl.exe -d Ubuntu -- env "CROSSDESK_PE_KEYSTORE=$linuxKey" bash $linuxScript
```

**4. 核对两份产物。** APK 打包脚本会校验签名和对齐。最后到项目根目录的 `dist` 检查本次生成的两个文件，注意修改时间，别把以前的成品混进去。

```powershell
Get-ChildItem -LiteralPath '..\dist' -File | Select-Object Name, Length, LastWriteTime
```
