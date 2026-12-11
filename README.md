# CrossDesk PE

这是基于 CrossDesk 的自托管定制版，当前版本 `1.7.10PE`。项目提供 Windows x64 安装程序和 Android arm64 客户端，两份产物读同一张配置表、连同一台信令服务器。

## 本版改动

相对上游 v1.7.10-20261211，本版做了以下裁剪与定制：

1. 信令地址与端口在编译期写入二进制，客户端不需要用户手填服务器。
2. 编译期内置自建根证书（桌面端注入 OpenSSL 信任库，Android 端随 APK 打包），私有证书可直接校验。
3. 移除上游广告与赞助入口：赞助组件、赞助图标、三个赞助回调与相关多语言键全部删除。
4. 移除上游版本检查与「检查更新」入口，客户端不发任何上游版本请求。
5. 移除首次启动/升级时的「本版更新内容」弹窗，不再写入已展示版本。
6. 「关于」页只保留版本号与许可，移除官网、源码、构建页等外部链接。
7. 移除 Agent 技能插件（`plugins/`）与 MCP 面板（`apps/mcp/`），不随本版提供。
8. Windows「开机自启」改为普通用户级启动项，设置里可即时开启或关闭，无需管理员权限。
9. 安装器重写：自带 VB-CABLE 驱动包与连接解锁凭据注册，安装/卸载前自动结束后台进程，卸载可选清除本地数据。
10. 服务端跟随上游 `crossdesk-server v1.1.52`（临时密码签发、版本校验等待、登录拒绝原因记录）。

## 上手顺序

先部署服务端拿到根证书，再填客户端配置，最后一次性产出 EXE 和 APK。

1. [01 服务端安装](教程/01-服务端安装-FinalShell.md)：按你的服务器填写 `.env` 并启动信令与 TURN；文中公网 IP 一律写作示例值 `1.2.3.4`，请替换成自己的公网 IP。服务器不能联网时走同文档第 3.5 节的离线安装，打包脚本在 [服务端离线包](服务端离线包/README.md)。
2. [02 客户端编译](教程/02-客户端编译.md)：把根证书原件放进 `源码/证书/`，填好 `服务器配置.json`；先跑一次检查看缺什么，按文档补齐 Windows 与 WSL/Android 环境，再双击 `源码/一键编译.cmd`。

产物在 `dist/`：

- `CrossDesk-<版本>-Setup-x64.exe`
- `CrossDesk-<版本>-arm64.apk`

README 不预置真实域名、服务器地址或证书，请按你自己的部署填写。

## 界面截图

以下三张取自 CrossDesk 上游文档的中文界面示例，使用演示数据。来源见 [上游截图目录](https://github.com/kunkundi/crossdesk/tree/78ce34a/docs/images)。

### 桌面主界面

![CrossDesk 桌面主界面](docs/images/desktop-main-zh.png)

### 网络与自托管设置

![CrossDesk 网络与自托管设置](docs/images/desktop-settings-network-zh.png)

### 文件传输

![CrossDesk 文件传输](docs/images/desktop-files-zh.png)

## 上游与授权

- 主项目 [kunkundi/crossdesk](https://github.com/kunkundi/crossdesk)，GPL-3.0-only。本项目的上游参考版本为 [`v1.7.10-20261211`](https://github.com/kunkundi/crossdesk/releases/tag/v1.7.10-20261211)（提交 [`78ce34a`](https://github.com/kunkundi/crossdesk/commit/78ce34a)），在此基础上包含本地修改。
- MiniRTC [kunkundi/minirtc](https://github.com/kunkundi/minirtc)，LGPL-3.0-only。本版本使用的 MiniRTC 提交为 [`19446f0`](https://github.com/kunkundi/minirtc/commit/19446f00578167c5ca64c88d5d0b66790d732dae)。此树包含本地 TLS 信任配置修改（编译期内置根证书）。
- 著作权归各原作者。保留 [CrossDesk 许可证](源码/LICENSE)、MiniRTC 许可及随各依赖提供的告知文件。发布二进制时，应同时公开该二进制对应的完整源码、实际修改与构建方法。

公开仓库不包含实际部署使用的根证书、服务器配置或安装包。签名文件、服务器私钥、设备身份和日志都排除在外；请用你自己的服务器配置和公开根证书在本地构建。
## 站点上线

服务端和客户端都搞定后，把成品放到网上给别人下载、并配好 HTTPS：

- [03 HTTPS 证书配置](教程/03-HTTPS证书配置.md)：从申请证书到站点生效、自动续期，线性步骤 + 截图。
