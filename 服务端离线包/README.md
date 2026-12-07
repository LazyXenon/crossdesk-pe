# 服务端离线包

给**不能访问外网**的服务器准备信令服务端：在一台能联网的机器上打一次包，把 zip 拷进内网，一条命令装上。

仓库里已经带了一个可以直接下载的 [`服务端离线包.zip`](服务端离线包.zip)（约 350 KB）——它包含**服务端源码 + compose + 安装脚本**，不含 Docker 镜像。镜像有几十一百多 MB，不适合放进 Git，需要在有 Docker 的机器上跑一次打包脚本生成 `服务端离线包-完整.zip`。

## 上游版本

仓库里的 `server/` 就是上游 [kunkundi/crossdesk-server](https://github.com/kunkundi/crossdesk-server) 的 **v1.1.48** 发布版：[release v1.1.48](https://github.com/kunkundi/crossdesk-server/releases/tag/v1.1.48)。
核对方式：`server/compose.yaml`、`README.md`、`.env.example` 与 tag v1.1.48 的内容 SHA-256 逐字节一致（仅 Windows 换行差异）。机器可读信息见 [上游版本.json](上游版本.json)，该文件也打进 zip 里。

所以 `images/` 里构建出的服务端镜像也是 v1.1.48；升级到新版本时，先替换 `server/` 再重新打包。

## 两种包的区别

| 包 | 内容 | 用途 |
| --- | --- | --- |
| `服务端离线包.zip`（仓库自带） | `server/` 源码、compose、`.env.example`、安装脚本 | 源码可读、可改；镜像需另备（见下） |
| `服务端离线包-完整.zip`（脚本生成） | 上面全部 + `images/` 两个镜像 tar | 真正离线：拷进去就能 `docker load` 起服务 |

## 包里有什么

`打包离线包.sh` 生成 `服务端离线包-完整.zip`，解压后：

```
server/                 ← 服务端源码 + compose.yaml + .env.example
images/
  crossdesk-server.tar  ← 用源码构建出的服务端镜像
  coturn.tar            ← TURN 依赖镜像
  *.image               ← 上面两个镜像的完整名字，安装时用来校验
离线安装.sh             ← 在离线服务器上执行
README.md               ← 本文件
```

镜像 tar 通常几十到一百多 MB，所以仓库里只放脚本，不把 tar 提交进 Git。需要现成的 zip 就在自己机器上跑一次打包脚本。

## 一、在有网机器上打包

要求：Linux + Docker + docker compose 插件 + zip。

```bash
cd 服务端离线包
bash 打包离线包.sh
```

默认使用仓库里的 `源码/server`，也可以指定别的目录，第二个参数可改输出路径：

```bash
bash 打包离线包.sh /path/to/crossdesk-server ./服务端离线包-完整.zip
```

脚本会：构建服务端镜像 → 拉 coturn → `docker save` 两个镜像 → 连同源码和安装脚本压成 zip。

> 打包机的 CPU 架构必须和目标服务器一致（都是 x86_64 或都是 arm64），否则导入后无法运行。

## 二、拷进离线服务器并安装

用 FinalShell 或 scp 把 `服务端离线包.zip` 传到 `/root`，然后：

```bash
cd /root
unzip -o 服务端离线包.zip -d /opt/crossdesk-offline
cd /opt/crossdesk-offline
sudo bash 离线安装.sh
```

脚本会导入镜像、生成 `.env`、建好 `data` 和 `logs` 目录，然后告诉你还差什么。

## 三、填 `.env` 再启动

编辑 `/opt/crossdesk-offline/server/.env`，至少改这几项（其余保持默认）：

```ini
EXTERNAL_IP=1.2.3.4        # 公网IP（示例）：换成你自己的公网 IP
INTERNAL_IP=10.0.0.5       # 内网网卡地址（示例）：ip -br -4 address 查
CROSSDESK_SERVER_PORT=9099
COTURN_AUTH_SECRET=<openssl rand -hex 32 的输出>
COTURN_STATELESS_NONCE_SECRET=<再跑一次 openssl rand -hex 32 的输出>
```

两个密钥各生成一次、分别粘进去：

```bash
openssl rand -hex 32
openssl rand -hex 32
```

填好后启动：

```bash
cd /opt/crossdesk-offline/server
sudo docker compose up -d
sudo docker compose ps
```

也可以一开始就加 `--up`：`sudo bash 离线安装.sh --up`（会先用模板 `.env` 起服务，改完再 `docker compose up -d` 重载）。

## 四、之后怎么走

- 证书：按 [01 服务端安装](../教程/01-服务端安装-FinalShell.md) 第 6 节导出根证书，放进客户端的 `源码/证书/`。
- 客户端：按 [02 客户端编译](../教程/02-客户端编译.md) 编出 EXE 和 APK。
- 升级服务端：在能联网的机器上重新打一次包，覆盖 `images/` 与 `server/` 后重复第二步。
