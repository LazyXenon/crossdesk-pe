# CrossDesk PE

这是基于 CrossDesk 的自托管定制版，当前源码版本 `1.7.14PE`。项目提供 Windows x64 安装程序和 Android arm64 客户端，两份产物读同一张配置表、连同一台信令服务器。

## 本版特性

1. 信令地址与端口在编译期写入二进制，安装完成即可连接自建服务。
2. 编译期内置自建根证书：桌面端注入 OpenSSL 信任库，Android 端随包携带，私有证书可直接校验。
3. 界面按自托管场景收敛：关于页只呈现版本号与许可信息，界面聚焦连接与传输本身。
4. Windows「开机自启」采用登录任务，可在设置中即时开启或关闭；登录后自动启动，无需再次确认。
5. 安装器自带 VB-CABLE 虚拟声卡驱动包与连接解锁所需组件，装完即可用远端麦克风与锁屏解锁。
6. 安装与卸载前自动结束后台进程，覆盖升级更顺畅。
7. 卸载时可选同时清除本地数据，包括设备 ID、访问密码、可信设备、设置与连接记录。
8. 服务端源码快照跟随上游 `crossdesk-server v1.1.55`，管理员页面新增按控制端类型统计的连接质量；客户端基线为 `v1.7.13-4`，支持边传文件边远控、弱网连接与音视频恢复、多屏公平分配带宽、自定义按键映射、外接键盘远端选词、桌面游戏模式、Android 触控笔与全屏会话独立旋转、越南语、统一设备管理命令和动态画面调节。
9. 新版本增强弱网与高延迟恢复：按延迟和丢包调整视频重传与前向纠错，带宽恢复后逐步提升清晰度，持续丢包时采用自适应音频缓冲与丢包隐藏，多个文件传输任务按画面负载协调带宽。桌面端支持按被控设备记忆麦克风和画面偏好，在被控端连续五秒无响应时隐藏旧画面并暂停输入，同时改进 Windows 隐私屏、显示捕获恢复和触控右键体验。
10. 桌面、Android、鸿蒙版本号统一为 `1.7.14PE`。

## 上手顺序

先部署服务端拿到根证书，再填客户端配置，最后一次性产出 EXE 和 APK。

1. [01 服务端安装](教程/01-服务端安装-FinalShell.md)：按你的服务器填写 `.env` 并启动信令与 TURN；文中公网 IP 一律写作示例值 `1.2.3.4`，请替换成自己的公网 IP。服务器不能联网时走同文档第 3.5 节的离线安装，打包脚本在 [服务端离线包](服务端离线包/README.md)。
2. [02 客户端编译](教程/02-客户端编译.md)：把根证书原件放进 `源码/证书/`，填好 `服务器配置.json`；先跑一次检查看缺什么，按文档补齐 Windows 与 WSL/Android 环境，再双击 `源码/一键编译.cmd`。

产物在 `dist/`：

- `CrossDesk-<版本>-Setup-x64.exe`
- `CrossDesk-<版本>-arm64.apk`

README 不预置真实域名、服务器地址或证书，请按你自己的部署填写。

## 界面截图

以下三张取自 CrossDesk 上游文档的中文界面示例，使用演示数据。来源见 [上游截图目录](https://github.com/kunkundi/crossdesk/tree/0fb3dc9/docs/images)。

### 桌面主界面

![CrossDesk 桌面主界面](docs/images/desktop-main-zh.png)

### 网络与自托管设置

![CrossDesk 网络与自托管设置](docs/images/desktop-settings-network-zh.png)

### 文件传输

![CrossDesk 文件传输](docs/images/desktop-files-zh.png)

## 上游与授权

- 主项目 [kunkundi/crossdesk](https://github.com/kunkundi/crossdesk)，GPL-3.0-only。本项目的上游参考版本为 [`v1.7.13-4-20261221`](https://github.com/kunkundi/crossdesk/releases/tag/v1.7.13-4-20261221)（提交 [`0fb3dc9`](https://github.com/kunkundi/crossdesk/commit/0fb3dc99f1ac5d9f665a0e192d2375912cec385a)），在此基础上包含本地修改。
- MiniRTC [kunkundi/minirtc](https://github.com/kunkundi/minirtc)，LGPL-3.0-only。本版本使用的 MiniRTC 提交为 [`c211982`](https://github.com/kunkundi/minirtc/commit/c21198257bff6e130f572de8a326f3860ba0b75c)。此树包含本地 TLS 信任配置修改（编译期内置根证书）。
- 著作权归各原作者。保留 [CrossDesk 许可证](源码/LICENSE)、MiniRTC 许可及随各依赖提供的告知文件。发布二进制时，应同时公开该二进制对应的完整源码、实际修改与构建方法。

公开仓库不包含实际部署使用的根证书、服务器配置或安装包。签名文件、服务器私钥、设备身份和日志都排除在外；请用你自己的服务器配置和公开根证书在本地构建。
## 站点上线

服务端和客户端都搞定后，把成品放到网上给别人下载、并配好 HTTPS：

- [03 HTTPS 证书配置](教程/03-HTTPS证书配置.md)：从申请证书到站点生效、自动续期，线性步骤 + 截图。
