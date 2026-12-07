# CrossDesk PE

这是基于 CrossDesk 的自托管定制版，当前版本 `1.7.8pe`。项目提供 Windows x64 安装程序和 Android arm64 客户端，两份产物读同一张配置表、连同一台信令服务器。

## 上手顺序

先部署服务端拿到根证书，再填客户端配置，最后一次性产出 EXE 和 APK。

1. [01 服务端安装](教程/01-服务端安装-FinalShell.md)：按你的服务器填写 `.env` 并启动信令与 TURN；文中公网 IP 一律写作示例值 `1.2.3.4`，请替换成自己的公网 IP。服务器不能联网时走同文档第 3.5 节的离线安装，打包脚本在 [服务端离线包](服务端离线包/README.md)。
2. [02 客户端编译](教程/02-客户端编译.md)：把根证书原件放进 `源码/证书/`，填好 `服务器配置.json`；先跑一次检查看缺什么，按文档补齐 Windows 与 WSL/Android 环境，再双击 `源码/一键编译.cmd`。

编完想放到网上给设备下载，看 [04 下载站部署](教程/04-下载站部署-1Panel.md)（FinalShell + 1Panel）。

产物在 `dist/`：

- `CrossDesk-<版本>-Setup-x64.exe`
- `CrossDesk-<版本>-arm64.apk`

README 不预置真实域名、服务器地址或证书，请按你自己的部署填写。

## 界面截图

以下三张取自 CrossDesk 上游文档的中文界面示例，使用演示数据。来源见 [上游截图目录](https://github.com/kunkundi/crossdesk/tree/024b87d3decd72512bee46dec402dda8b10cbbce/docs/images)。

### 桌面主界面

![CrossDesk 桌面主界面](docs/images/desktop-main-zh.png)

### 网络与自托管设置

![CrossDesk 网络与自托管设置](docs/images/desktop-settings-network-zh.png)

### 文件传输

![CrossDesk 文件传输](docs/images/desktop-files-zh.png)

## 上游与授权

- 主项目 [kunkundi/crossdesk](https://github.com/kunkundi/crossdesk)，GPL-3.0-only。本项目的上游参考提交为 [`024b87d3`](https://github.com/kunkundi/crossdesk/commit/024b87d3decd72512bee46dec402dda8b10cbbce)，包含本地修改。
- MiniRTC [kunkundi/minirtc](https://github.com/kunkundi/minirtc)，LGPL-3.0-only。上述 CrossDesk 参考提交记录的 MiniRTC 指针为 [`52491b36`](https://github.com/kunkundi/minirtc/commit/52491b3677a87e548585c9d7a61ad03e9392ca44)。此树包含本地 TLS 信任配置修改。
- 著作权归各原作者。保留 [CrossDesk 许可证](源码/LICENSE)、MiniRTC 许可及随各依赖提供的告知文件。发布二进制时，应同时公开该二进制对应的完整源码、实际修改与构建方法。

公开仓库不包含实际部署使用的根证书、服务器配置或安装包。签名文件、服务器私钥、设备身份和日志都排除在外；请用你自己的服务器配置和公开根证书在本地构建。
## 站点上线

服务端和客户端都搞定后，把成品放到网上给别人下载、并配好 HTTPS：

- [03 HTTPS 证书配置](教程/03-HTTPS证书配置.md)：从申请证书到站点生效、自动续期，线性步骤 + 截图。
