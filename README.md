# CrossDesk PE

这是基于 CrossDesk 的自托管定制版，当前版本 `1.7.8pe`。项目提供 Windows x64 安装程序和 Android arm64 客户端，使用同一份信令服务器配置。

## 上游与授权

- 主项目 [kunkundi/crossdesk](https://github.com/kunkundi/crossdesk)，GPL-3.0-only。本项目的上游参考提交为 [`024b87d3`](https://github.com/kunkundi/crossdesk/commit/024b87d3decd72512bee46dec402dda8b10cbbce)，包含本地修改。
- MiniRTC [kunkundi/minirtc](https://github.com/kunkundi/minirtc)，LGPL-3.0-only。上述 CrossDesk 参考提交记录的 MiniRTC 指针为 [`52491b36`](https://github.com/kunkundi/minirtc/commit/52491b3677a87e548585c9d7a61ad03e9392ca44)。此树包含本地 TLS 信任配置修改。
- 著作权归各原作者。保留 [CrossDesk 许可证](源码/LICENSE)、MiniRTC 许可及随各依赖提供的告知文件。发布二进制时，应同时公开该二进制对应的完整源码、实际修改与构建方法。

## 界面截图

以下三张是 CrossDesk 上游文档中的中文界面示例，使用演示数据。来源见 [上游截图目录](https://github.com/kunkundi/crossdesk/tree/024b87d3decd72512bee46dec402dda8b10cbbce/docs/images)。

### 桌面主界面

![CrossDesk 桌面主界面](docs/images/desktop-main-zh.png)

### 网络与自托管设置

![CrossDesk 网络与自托管设置](docs/images/desktop-settings-network-zh.png)

### 文件传输

![CrossDesk 文件传输](docs/images/desktop-files-zh.png)

## 编译与维护

1. 按 [02 Windows 编译](教程/02-客户端编译-Windows.md) 和 [03 Android 编译](教程/03-安卓编译.md) 手动准备依赖。
2. 按 [01 服务端安装](教程/01-服务端安装-FinalShell.md) 把服务端导出的公开根证书原件放进 `源码/证书/`，再把 [配置示例](服务器配置.example.json) 复制为 `服务器配置.json` 并填写自己的服务器信息。
3. 双击 [一键编译.cmd](源码/一键编译.cmd)。两端构建成功后在 `dist/` 取得 Windows EXE 和签名 APK。

公开仓库不包含实际部署使用的根证书、配置或安装包。签名文件、服务器私钥、设备身份和日志都明确排除。请用你自己的服务器配置和公开根证书在本地构建。
