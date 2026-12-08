# 01 服务端安装（FinalShell 面板版 + 终端版）

目标：从一台**已经能 SSH 登录的 Linux 云服务器**开始，把它变成 CrossDesk 的信令服务器。

**上半部分全在 FinalShell 里点**，不需要背命令；**下半部分是同一套流程的命令版**，排障或批量部署用。

> 服务器 IP 写作 `1.2.3.4`，主机名写作 `server`，域名写作 `example.com`；截图里的真实信息已打码。

## 你会得到什么

```bash
docker compose ps
# crossdesk_server   Up (healthy)
# crossdesk_coturn   Up
```

客户端登录、设备上线、互连（直连或中继）都靠这两个容器。

## 开始前准备

| 东西 | 说明 |
| --- | --- |
| 一台 Linux 服务器 | Ubuntu 20.04/22.04/24.04 或 Debian 11/12，能 SSH |
| root 密码 | 后面全部用 root 操作 |
| 公网 IP | 下文用 `1.2.3.4` 代表 |
| 一个域名（可选） | 想用域名连就加 A 记录，不想也行，用 IP |

---

# 上半部分：FinalShell 面板操作

## 第 1 步：连上服务器

1. FinalShell →「连接管理器」→ 新建 → **SSH 连接**；
2. 填：名称自取、主机 `1.2.3.4`、端口 `22`、认证方法「密码」、用户名 `root`、密码你的密码；
3. 双击连接，首次弹指纹选「接受并保存」。

连上后就是下面这个界面，四个区域后面都要用到：

![FinalShell 主界面](images/fs-01-overview.png)

| 标号 | 区域 | 用途 |
| --- | --- | --- |
| ① | 连接标签 | 一个标签一个会话 |
| ② | 终端区 | 看命令输出、报错 |
| ③ | 文件面板 | 浏览/上传文件、打开编辑器 |
| ④ | 命令输入条 | 敲一条命令回车执行 |

> 命令长的时候可以直接粘贴到 ④，比在终端里手打稳。

## 第 2 步：装 Docker

CrossDesk 服务端是 Docker 部署，**先装 Docker 和 compose 插件**。

在命令输入条（④）里**逐段**执行，不要一次全粘（每段输出较长）。

**① 装基础依赖**

```
apt update && apt install -y ca-certificates curl gnupg
```

**② 加 Docker 官方 GPG 密钥（走腾讯云镜像，国内不卡）**

```
install -m 0755 -d /etc/apt/keyrings && curl -fsSL https://mirrors.cloud.tencent.com/docker-ce/linux/ubuntu/gpg | gpg --dearmor -o /etc/apt/keyrings/docker.gpg && chmod a+r /etc/apt/keyrings/docker.gpg
```

**③ 写软件源（自动识别架构和系统代号）**

```
echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://mirrors.cloud.tencent.com/docker-ce/linux/ubuntu $(. /etc/os-release && echo $VERSION_CODENAME) stable" > /etc/apt/sources.list.d/docker.list
```

**④ 安装 Docker + compose 插件**

```
apt update && apt install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
```

**⑤ 确认装好了**

```
docker --version && docker compose version
```

看到类似 `Docker version 27.x` 和 `Docker Compose version v2.x` 就成了。

> 如果 ②③ 拉不下来（少数机房屏蔽腾讯云），把两条里的 `mirrors.cloud.tencent.com` 换成 `mirrors.aliyun.com` 再来一次。

## 第 3 步：拿到 compose.yaml 和 .env

这两个文件不用自己写。上游 `crossdesk-server` 的 **v1.1.48** 发布包里有现成的，两种拿法。

### 来源 A：上游发布页（最贴近官方）

1. 打开 `https://github.com/kunkundi/crossdesk-server/releases`；
2. 下载 **`crossdesk-compose.zip`**（约 17 KB）；
3. 解压，里面是这 5 个文件：

```
compose.yaml            ← 服务定义（信令 + coturn）
compose.update.yaml     ← 自动更新用的覆盖片段
env.example             ← 配置模板（注意：没有前面的点）
install-linux.py        ← 官方安装器（可选，见 3.1）
crossdesk-update.py     ← 自动更新器
```

同一页还有单独的 **`env.example`** 可以直接下，内容与包里那份一致。

### 来源 B：本项目仓库

你下载的 CrossDesk PE 仓库里也有同样的两份：

```
源码/server/compose.yaml
源码/server/.env.example
```

内容与上游一致（仅换行符不同），用哪个都行。

### 3.1 官方安装器 `install-linux.py`（可选，本篇不走这条）

上游包还带了一个官方自动更新安装器，和基础 Compose 部署是两条不同路线：

| 模式 | 用途 | 本篇是否采用 |
| --- | --- | --- |
| `compose` | 启动 Compose 服务，并安装 systemd 自动更新 worker | 否，先按本篇手动 Compose 部署 |
| `systemd` | 将完整 Linux 原生发布包装为 systemd 服务，不用 Docker | 否 |

它需要在独立目录中配好 `.env` 和证书后再运行；传入 `--deployment` 的目录还必须含 `crossdesk-compose.zip` 解压内容。不是把 `install-linux.py` 单独上传到 `/opt/crossdesk` 后就能运行。首次部署以本篇第 4–8 步为准。

## 第 4 步：上传到 /opt/crossdesk

1. 底部点 **「文件」** 标签（下图 ①）；
2. 路径栏输入 `/opt/crossdesk` 回车（下图 ②）——目录不存在就先在上面那层新建 `crossdesk`；
3. 点右上角 **上传** 图标（下图 ④），把 `compose.yaml` 和配置模板传上去：
   - 来源 A（上游 zip）：上传 `env.example`（文件名没有前导点）；
   - 来源 B（本项目仓库）：上传 `.env.example`（文件名有前导点）。
4. 传完在列表里确认这两个文件都有、大小不为 0。此时还是模板，还没生成真正生效的 `.env`。

![文件面板与路径](images/fs-02-filepanel.png)

> 也可以直接把文件从本地拖进文件面板，效果一样。

## 第 5 步：生成 .env 并改五项

### 5.1 复制模板（看你上一步选了哪个来源）

上游 zip 解压出来叫 `env.example`；本项目仓库那份叫 `.env.example`。真正生效的配置统一叫 `.env`。

- 你上传的是上游 zip：

```
cd /opt/crossdesk && cp env.example .env && chmod 600 .env
```

- 你上传的是本项目仓库：

```
cd /opt/crossdesk && cp .env.example .env && chmod 600 .env
```

### 5.2 用内置编辑器改

1. 文件面板里选中 `.env` → 右键 → **编辑**（或双击）；
2. 只改下面这几项，其余保持默认：

找到文件里这些变量，把等号右边改成自己的值（变量其余部分保留）：

```ini
EXTERNAL_IP=1.2.3.4          # 公网 IP
INTERNAL_IP=10.1.0.17        # 网卡内网地址，绝不能填公网 IP
CROSSDESK_SERVER_PORT=9099
COTURN_PORT=3478
MIN_PORT=50000
MAX_PORT=60000
COTURN_AUTH_SECRET=<第一串>
COTURN_STATELESS_NONCE_SECRET=<第二串>
```

3. `Ctrl+S` 保存，关闭编辑器。

> 注意：模板里的例子只是样例值，不要整段追加到文件末尾；要在原有同名行上替换。`.env` 中每个变量只能保留一行。
>
> **重要：上游 `env.example` 里只有 `EXTERNAL_IP`，并没有 `INTERNAL_IP`、`MIN_PORT`、`MAX_PORT`、`COTURN_STATELESS_NONCE_SECRET`。** 如你用上游模板，按下面来源 A 补齐；用本项目 PE 仓库模板则按来源 B 核对。

**内网 IP 怎么查**：命令输入条执行 `ip -br -4 address`，看 `eth0` 那行 `10.1.0.17/22`，只填斜杠前部分。

**两个密钥怎么生成**：执行 `openssl rand -hex 32`，跑两次，两次结果分别填进去。上游模板里没有 `COTURN_STATELESS_NONCE_SECRET`，自托管 PE 用的 compose 需要它，所以来源 A 还要补一行。

**来源 A（上游模板）额外补齐**：模板缺这些行时，在文件末尾添加一次；先用命令查重：

```
grep -E '^(INTERNAL_IP|MIN_PORT|MAX_PORT|COTURN_STATELESS_NONCE_SECRET)=' /opt/crossdesk/.env
```

如果没有这些变量，就在 FinalShell 内置编辑器末尾新增：

```ini
INTERNAL_IP=10.1.0.17
MIN_PORT=50000
MAX_PORT=60000
COTURN_STATELESS_NONCE_SECRET=<第二串>
```

**来源 B（本项目 PE 模板）**：这些变量已在模板中，逐行替换原有值，不要重复追加。

> 为什么 `INTERNAL_IP` 不能填公网 IP：coturn 用它做 `--listening-ip`，绑不上网卡就会一直重启（这次踩过，现象是 3478 端口连不上）。

## 第 6 步：准备证书

`crossdesk_server` 启动时会检查这两个文件，缺了会一直 `unhealthy`，coturn 也会跟着不起来：

```
/var/lib/crossdesk/certs/api.crossdesk.cn.key
/var/lib/crossdesk/certs/api.crossdesk.cn_bundle.crt
```

两条路，任选一条。

### 路线 1：自建一套私有 CA（免费，客户端要内置根证书）

在服务器上一次性生成：CA、服务器证书、以及给客户端的根证书。

```bash
mkdir -p /var/lib/crossdesk/certs && cd /var/lib/crossdesk/certs

# 1) 私有根证书（10 年）
openssl req -x509 -newkey rsa:4096 -sha256 -days 3650 -nodes \
  -keyout ca.key -out api.crossdesk.cn_root.crt \
  -subj "/CN=CrossDesk Root CA/O=CrossDesk"

# 2) 服务器私钥 + CSR（CN 写你的域名或公网 IP）
openssl req -newkey rsa:2048 -nodes -keyout api.crossdesk.cn.key \
  -out server.csr -subj "/CN=example.com"

# 3) 用根证书签发服务器证书（1 年）
openssl x509 -req -in server.csr -CA api.crossdesk.cn_root.crt -CAkey ca.key \
  -CAcreateserial -out server.crt -days 365 -sha256

# 4) 拼成服务端要的 bundle（服务器证书 + 根证书）
cat server.crt api.crossdesk.cn_root.crt > api.crossdesk.cn_bundle.crt
chmod 600 api.crossdesk.cn.key ca.key
```

生成出来的 **`api.crossdesk.cn_root.crt` 要放进客户端**（Windows 和安卓编译时都要用它），见 [02 客户端编译](02-客户端编译.md)。

### 路线 2：用你已有的域名证书

把证书和私钥按这名字放进去即可：

```bash
cp 你的证书.crt  /var/lib/crossdesk/certs/api.crossdesk.cn_bundle.crt
cp 你的私钥.key  /var/lib/crossdesk/certs/api.crossdesk.cn.key
```

`_bundle.crt` 要是「服务器证书 + 中间证书」拼起来；客户端内置的根证书必须是签发它的那个根。

## 第 7 步：启动

命令输入条执行（第一次会拉镜像，约 10 MB，慢的话先单独 pull）：

```
cd /opt/crossdesk && docker compose pull && docker compose up -d
```

> 一台机器只能跑一套：`compose.yaml` 里 `container_name` 是写死的 `crossdesk_server` / `crossdesk_coturn`，第二套会报 `Conflict. The container name ... is already in use`。这点我实测确认过。

等十几秒，再确认：

```
docker compose ps
```

![终端区与命令输入条](images/fs-03-terminal.png)

期望：

```
crossdesk_server   Up (healthy)
crossdesk_coturn   Up
```

`healthy` 说明证书被读到了；`coturn` 是 `Up`（不是 `Restarting`）说明 `INTERNAL_IP` 填对了。

## 第 8 步：三个必查项

### 8.1 端口真的在听

```
ss -lntup | grep -E ':9099|:3478'
```

要看到 `9099`（信令）和 `3478`（STUN/TURN，tcp+udp）。

### 8.2 coturn 没在重启

```
docker inspect crossdesk_coturn --format "{{.State.Status}} {{.RestartCount}}"
```

`running 0` 才对；数字一直涨就是 `INTERNAL_IP` 或证书有问题。

### 8.3 云防火墙放行

| 协议 | 端口 | 用途 |
| --- | --- | --- |
| TCP | 9099 | 信令（必须） |
| TCP + UDP | 3478 | STUN / TURN（必须） |
| UDP | 50000-60000 | 中继媒体（必须，和 `.env` 的 `MIN_PORT`/`MAX_PORT` 一致） |
### 8.4 证书对系统时钟的要求

本项目的 compose healthcheck 只检查两个文件存在且非空；它**不会验证证书域名、有效期、是否由客户端信任**。为了让客户端和 WebSocket TLS 正常工作，还要在设备上逐项核对：

- `api.crossdesk.cn_bundle.crt` 对应的证书 CN/SAN 必须包含客户端实际连接的域名；若客户端用 IP 直连，证书 SAN 也必须含该 IP；
- 证书有效期必须覆盖服务器当前时间。服务器重启/校时后，可用 `date -u` 核对；
- 客户端必须信任签发该叶证书的根证书（PE 使用的根 CA 要与服务器证书的签发链匹配）；
- `.env` 的 `EXTERNAL_IP` 是公网地址，`INTERNAL_IP` 是网卡地址，不要互换。

复查证书：

```bash
openssl x509 -in /var/lib/crossdesk/certs/api.crossdesk.cn_bundle.crt -noout -subject -issuer -dates -ext subjectAltName
```

**少了最后一条的后果**：客户端能登录、能看到设备在线，但一连接就「连接失败」——校园网、手机流量这类环境尤其明显。

---

# 下半部分：终端命令版

同样的流程，纯命令。已装 Docker 的可以从第 3 节开始。

## 1. 装 Docker（Ubuntu / Debian）

```bash
apt update && apt install -y ca-certificates curl gnupg
install -m 0755 -d /etc/apt/keyrings
curl -fsSL https://mirrors.cloud.tencent.com/docker-ce/linux/ubuntu/gpg \
  | gpg --dearmor -o /etc/apt/keyrings/docker.gpg
chmod a+r /etc/apt/keyrings/docker.gpg

echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] \
https://mirrors.cloud.tencent.com/docker-ce/linux/ubuntu \
$(. /etc/os-release && echo $VERSION_CODENAME) stable" \
  > /etc/apt/sources.list.d/docker.list

apt update
apt install -y docker-ce docker-ce-cli containerd.io \
  docker-buildx-plugin docker-compose-plugin

docker --version && docker compose version
```

## 2. 建目录、放文件

```bash
mkdir -p /opt/crossdesk && cd /opt/crossdesk
# 把 compose.yaml 与 .env.example 传进来（scp 或 FinalShell 上传）
ls -l compose.yaml .env.example
cp .env.example .env && chmod 600 .env
```

## 3. 生成密钥、查内网 IP

```bash
openssl rand -hex 32   # → COTURN_AUTH_SECRET
openssl rand -hex 32   # → COTURN_STATELESS_NONCE_SECRET
ip -br -4 address      # → INTERNAL_IP 取 eth0 那个
```

## 4. 改 .env

```bash
vi /opt/crossdesk/.env
```

```ini
EXTERNAL_IP=1.2.3.4
INTERNAL_IP=10.1.0.17
CROSSDESK_SERVER_PORT=9099
COTURN_PORT=3478
MIN_PORT=50000
MAX_PORT=60000
COTURN_AUTH_SECRET=<第一串>
COTURN_STATELESS_NONCE_SECRET=<第二串>
COTURN_REALM=example.com
```

## 5. 证书（自建 CA 的一次性脚本）

```bash
mkdir -p /var/lib/crossdesk/certs && cd /var/lib/crossdesk/certs
openssl req -x509 -newkey rsa:4096 -sha256 -days 3650 -nodes \
  -keyout ca.key -out api.crossdesk.cn_root.crt \
  -subj "/CN=CrossDesk Root CA/O=CrossDesk"
openssl req -newkey rsa:2048 -nodes -keyout api.crossdesk.cn.key \
  -out server.csr -subj "/CN=example.com"
openssl x509 -req -in server.csr -CA api.crossdesk.cn_root.crt -CAkey ca.key \
  -CAcreateserial -out server.crt -days 365 -sha256
cat server.crt api.crossdesk.cn_root.crt > api.crossdesk.cn_bundle.crt
chmod 600 api.crossdesk.cn.key ca.key
ls -l
```

## 6. 启动与验证

```bash
cd /opt/crossdesk
docker compose up -d
docker compose ps
ss -lntup | grep -E ':9099|:3478'
docker inspect crossdesk_coturn --format "{{.State.Status}} {{.RestartCount}}"
```

实测正常输出：

```
crossdesk_server   Up (healthy)
crossdesk_coturn   Up
tcp LISTEN 0.0.0.0:9099
tcp LISTEN 10.1.0.17:3478
udp UNCONN 10.1.0.17:3478
running 0
```

## 7. 从外部验证

在你自己电脑上：

```powershell
Test-NetConnection 1.2.3.4 -Port 9099
```

能连上说明信令通。中继是否可用看客户端日志里有没有 `relay` 候选。

## 8. 常见问题

| 现象 | 原因 | 处理 |
| --- | --- | --- |
| `apt update` 报 404 / GPG 错误 | 系统不是 Ubuntu/Debian，或代号识别错 | 确认 `cat /etc/os-release`，Debian 把源里的 `ubuntu` 换成 `debian` |
| `docker compose` 命令不存在 | 只装了 docker-ce，没装插件 | `apt install -y docker-compose-plugin` |
| `3478` 连接被拒 | coturn 没起来，`INTERNAL_IP` 填了公网 IP | 改成网卡地址后 `docker compose up -d` |
| coturn 一直 `Restarting` | 同上；或 `certs/` 缺文件 | 看 `docker inspect ... RestartCount`，补证书 |
| server 一直 `unhealthy` | 证书文件不存在/为空 | 按第 6 步生成 |
| 能登录但一连就失败 | 防火墙缺 `UDP 50000-60000` | 云安全组补规则 |
| 改了 `.env` 没生效 | 没重建容器 | `docker compose up -d` |
| 报 `Conflict. The container name ... is already in use` | 同一台机器上已有一套在跑 | 先 `docker compose down`，或换一台机器 |
| `install-linux.py` 报 `Configure the native signaling certificate` | 证书没先放好 | 按第 6 步生成，再执行安装器 |

## 9. 日常维护

```bash
cd /opt/crossdesk
docker compose ps
docker compose up -d                 # 改完 .env 后重建
docker compose restart crossdesk-server
docker compose logs --tail 50 crossdesk-server
tail -50 /var/log/crossdesk/coturn/turn.log
```

---

## 附：这套步骤的实测记录

我按本文档在**一台全新的 Ubuntu 机器**上从零跑了一遍（不是你现在这台在跑的服务器，避免影响线上），全程只用了本文档里的命令：

```
1 拉 compose.zip 解压 → compose.yaml / compose.update.yaml / env.example / install-linux.py / crossdesk-update.py
2 cp env.example .env → 改 EXTERNAL_IP / INTERNAL_IP / 端口段 / 两个 secret
3 生成 certs（CA + 服务器证书 + bundle）
4 docker compose up -d
   → crossdesk_server   Up (healthy)
   → crossdesk_coturn   Up
5 ss -lntup
   → tcp 0.0.0.0:9199    crossdesk_server
   → tcp/udp <内网IP>:3578 turnserver
```

结论：**证书必须在上一步之前就位**，否则 server 起不来 `healthy`，coturn 因为 `depends_on: service_healthy` 也不会启动——这就是最容易卡住的地方。
