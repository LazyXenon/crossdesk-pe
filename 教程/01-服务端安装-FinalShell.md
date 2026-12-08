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

> 本节 apt 源命令按 Ubuntu 写。如果你装的是 Debian，把下面两处 `/ubuntu/` 都替换为 `/debian/`（密钥地址和软件源地址各一处）。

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

这两个文件不用自己写。上游 `crossdesk-server` 的 **v1.1.48** 发布包里有现成的，两种拿法。本篇主线建议用来源 A（上游原包）；来源 B 仅用于你要从 PE 源码目录自己构建服务端时。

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

`env.example` 与 `.env.example` 的变量模板一致，但两份 `compose.yaml` 并不相同：上游 zip 的 compose 使用已发布镜像；PE 仓库的 compose 带 PE 项目的构建上下文、证书 healthcheck 和自动更新挂载。因此第一次部署建议整套使用**来源 A 的 compose.yaml + env.example**；不要把 PE 仓库里的 `compose.yaml` 单独拿出来传。若坚持用来源 B，必须上传完整的 `源码/server/` 目录（含 `docker/` 等构建文件），不能只传两个 YAML/env 文件。

### 3.1 官方安装器 `install-linux.py`（可选）

本篇主线使用 Docker Compose。上游还提供一个自动更新安装器，分 `compose` 与 `systemd` 两种模式；它会安装 systemd 的自动更新 worker。其 `compose` 模式要求完整的发布包内容都放在 `--deployment` 指定目录，并且证书已先放到部署目录所配置的数据目录下。不要仅上传一个 `install-linux.py` 就运行。

第一次部署先按本篇主线跑通服务。确认 compose 两个容器稳定后，再按上游包自带的 README/安装器帮助配置自动更新。

## 第 4 步：上传到 /opt/crossdesk

1. 底部点 **「文件」** 标签（下图 ①）；
2. 路径栏输入 `/opt/crossdesk` 回车（下图 ②）——目录不存在就先在上面那层新建 `crossdesk`；
3. 点右上角 **上传** 图标（下图 ④），按来源上传文件：
   - **推荐来源 A（上游 zip）**：上传 `compose.yaml` 和 `env.example`；
   - 来源 B：请上传本项目 `源码/server/` 的**整个文件夹**，含 `docker/`、`compose.yaml`、`.env.example` 等构建文件，不能只挑两个文件。
4. 传完在列表里确认文件齐全、大小不为 0。此时还是模板，还没生成真正生效的 `.env`。

![文件面板与路径](images/fs-02-filepanel.png)

> 也可以直接把文件从本地拖进文件面板，效果一样。

## 第 5 步：生成 .env 并改五项

### 5.1 复制模板（看你上一步选了哪个来源）

上游 zip 解压出来叫 `env.example`；本项目仓库那份叫 `.env.example`。真正生效的配置统一叫 `.env`。

- 推荐来源 A（上游 zip）：

```
cd /opt/crossdesk && cp env.example .env && chmod 600 .env
```

- 来源 B（已上传完整的 `源码/server/` 目录）：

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
> **两份 env 模板已核对变量列表：** 上游 `env.example` 与 PE `.env.example` 都包含 `EXTERNAL_IP`、`INTERNAL_IP`、`MIN_PORT`、`MAX_PORT` 和 `COTURN_STATELESS_NONCE_SECRET`。新手使用来源 A 时按模板原行替换值即可；不要再按旧版说明重复添加这些变量。

**内网 IP 怎么查**：命令输入条执行 `ip -br -4 address`，看公网网卡那行地址（例如 `eth0 10.1.0.17/22`），只填斜杠前部分。不要选 `lo`、`docker0`、`br-...`、`veth...` 等本机/容器虚拟接口。云主机通常用 `10.x`、`172.16–31.x` 或 `192.168.x` 作为内网地址；把它填到 `INTERNAL_IP`，公网 IP 单独填到 `EXTERNAL_IP`。

**两个密钥怎么生成**：执行 `openssl rand -hex 32`，跑两次，两次结果分别填进模板已有的 `COTURN_AUTH_SECRET` 和 `COTURN_STATELESS_NONCE_SECRET` 行。两份模板都已包含所有必需变量，不要重复添加同名行。

上游模板中的 `EXTERNAL_IP=203.0.113.10` 是文档专用示例地址，必须换成你自己的公网 IP；`INTERNAL_IP=10.0.0.5` 也是示例地址，必须换成 `ip -br -4 address` 查到的真实网卡 IP。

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

# 把 YOUR_DOMAIN 换成客户端实际连接的域名；若客户端用 IP 连接，把 IP.1 换成服务器公网 IP
YOUR_DOMAIN=crossdesk.example.com

# 1) 私有根证书（10 年）
openssl req -x509 -newkey rsa:4096 -sha256 -days 3650 -nodes \
  -keyout ca.key -out api.crossdesk.cn_root.crt \
  -subj "/CN=CrossDesk Root CA/O=CrossDesk" \
  -addext "basicConstraints=critical,CA:TRUE" \
  -addext "keyUsage=critical,keyCertSign,cRLSign"

# 2) 服务器私钥 + CSR
openssl req -newkey rsa:2048 -nodes -keyout api.crossdesk.cn.key \
  -out server.csr -subj "/CN=$YOUR_DOMAIN"

# 3) 写 SAN 扩展；TLS 现在按 SAN 校验主机名，只有 CN 不够
cat > server.ext <<EOF
[server_cert]
basicConstraints=critical,CA:FALSE
keyUsage=critical,digitalSignature,keyEncipherment
extendedKeyUsage=serverAuth
subjectAltName=@alt_names
[alt_names]
DNS.1=$YOUR_DOMAIN
IP.1=1.2.3.4
EOF

# 4) 用根证书签发服务器证书（1 年，含 SAN）
openssl x509 -req -in server.csr -CA api.crossdesk.cn_root.crt -CAkey ca.key \
  -CAcreateserial -out server.crt -days 365 -sha256 \
  -extfile server.ext -extensions server_cert

# 5) 拼成服务端要的 bundle（服务器证书 + 根证书）
cat server.crt api.crossdesk.cn_root.crt > api.crossdesk.cn_bundle.crt
chmod 600 api.crossdesk.cn.key ca.key

# 6) 确认 SAN 与有效期
openssl x509 -in server.crt -noout -subject -issuer -dates -ext subjectAltName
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
### 8.4 证书域名、有效期与客户端信任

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

# 第二部分：1Panel 面板部署

前提：这台服务器上已经装好 1Panel（本文按 v1.10.x 的界面写），浏览器能登录面板。

和第二部分的 FinalShell 相比，走 1Panel 的好处是：容器、文件、终端都在浏览器里，不用装 SSH 客户端。

## 路线 A：容器编排 + Docker 拉取镜像（推荐，全程点界面）

### A1. 进「容器 → 编排」

左侧竖排点 **「容器」**（图 ①），顶部切到 **「编排」**（图 ②）。

![1Panel 编排列表](images/panel-01-compose-list.png)

### A2. 点「创建编排」

右上角 **「创建编排」**（图 ①）会拉出右侧抽屉。

![创建编排抽屉](images/panel-02-create-empty.png)

抽屉里要知道四个位置：

| 标号 | 位置 | 作用 |
| --- | --- | --- |
| ① | 返回 / 标题 | 抽屉顶部，随时可退回列表 |
| ② | 来源：编辑 / 路径选择 / 编排模板 | 粘贴 YAML 选「编辑」；已有目录选「路径选择」 |
| ③ | 文件夹 | 编排名，同时决定保存目录 `/opt/1panel/docker/compose/<名字>/` |
| ④ | 确认 | 建好并立刻启动 |

### A3. 填文件夹名并粘贴 compose

1. **文件夹** 填 `crossdesk`；
2. 编辑器里粘贴下面这份（**变量先写成实际值**，原因见 A4）：

```yaml
services:
  crossdesk-server:
    image: "crossdesk/crossdesk-server:v1.1.48"
    container_name: crossdesk_server
    network_mode: host
    restart: unless-stopped
    environment:
      EXTERNAL_IP: "1.2.3.4"
      CROSSDESK_SERVER_PORT: "9099"
      COTURN_PORT: "3478"
      COTURN_AUTH_SECRET: "把第一串贴这里"
    volumes:
      - "/var/lib/crossdesk:/var/lib/crossdesk"
      - "/var/log/crossdesk:/var/log/crossdesk"
    healthcheck:
      test:
        - CMD-SHELL
        - test -s /var/lib/crossdesk/certs/api.crossdesk.cn.key
      interval: 5s
      timeout: 3s
      retries: 12
      start_period: 10s

  coturn:
    image: "coturn/coturn:4.17.2-r0-debian"
    container_name: crossdesk_coturn
    network_mode: host
    restart: unless-stopped
    depends_on:
      crossdesk-server:
        condition: service_healthy
    command:
      - -n
      - "--listening-port=3478"
      - "--listening-ip=10.0.0.5"
      - "--external-ip=1.2.3.4/10.0.0.5"
      - "--min-port=50000"
      - "--max-port=60000"
      - "--static-auth-secret=把第一串贴这里"
      - "--realm=crossdesk"
      - "--stateless-nonce-secret=把第二串贴这里"
      - --fingerprint
      - --use-auth-secret
      - --cert=/certs/api.crossdesk.cn_bundle.crt
      - --pkey=/certs/api.crossdesk.cn.key
```

![填好编排名与 compose](images/panel-03-create-filled.png)

两处地址别填错：

- `1.2.3.4` 是**公网 IP**；
- `10.0.0.5` 是**网卡内网 IP**（可以点「终端」执行 `ip -br -4 address` 查，也可在「概览」里看）。
- 两个密钥用 `openssl rand -hex 32` 生成，各生成一次。

### A4. 环境变量框不是用来给 `${}` 赋值的

抽屉下方有「环境变量」多行框，它的行为容易误解：

![环境变量与 1panel.env 提示](images/panel-04-env-note.png)

面板会把这些内容写进 **`1panel.env`**，并在提示里说明：要在容器里生效，还得在 compose 中手动加 `env_file`。

而 compose 里的 `${VAR}` 插值是 `docker compose` 读取**编排目录下的 `.env`** 完成的，两者不是同一套机制。

所以两条可选做法：

| 做法 | 怎么做 | 适合 |
| --- | --- | --- |
| 变量直接写进 compose（本篇用这条） | 如上，把 IP/密钥写成实际值 | 图形界面一次搞定 |
| 目录里放 `.env` | 先用「文件」把 `.env` 传到 `/opt/1panel/docker/compose/crossdesk/`，再回来用「路径选择」创建编排 | 想以后改配置不动 YAML |

### A5. 确认并看状态

点 **「确认」**，回到编排列表。`crossdesk` 这一行出现，`容器状态` 显示 **运行中 (2/2)** 就表示两个容器都起来了。

第一次会拉镜像，十几秒到几分钟，取决于网速。

### A6. 放证书（编排启动前就该放）

证书目录是 `/var/lib/crossdesk/certs/`，两种办法：

- 用 1Panel **「系统 → 文件」** 上传（下一节 A7 有截图）；
- 或在编排里先把 `crossdesk-server` 停掉，放好证书再启动（它 healthy 之后 coturn 才会起）。

文件名必须正好这两个：

```
api.crossdesk.cn.key
api.crossdesk.cn_bundle.crt
```

生成方法见本篇第 6 步（自建私有 CA），命令都是现成的，粘到「系统 → 终端」里跑即可。

### A7. 用面板上传文件（放证书、放离线包都用这一页）

左侧 **「系统」→「文件」**，路径栏可以直接输入绝对路径跳转，右上角一排按钮里点 **「上传」**。

![1Panel 文件管理](images/panel-05-files-upload.png)

上传后可以点「解压」「编辑」「更多」，不必回到 SSH。

## 路线 B：离线包部署（仓库里的 服务端离线包）

适合**服务器不能联网**的场景。仓库里 `服务端离线包/` 有现成的脚本和说明。

### B1. 上传离线包

「系统 → 文件」，进入 `/opt`，点 **上传**，把本地 `服务端离线包.zip` 传上去。

### B2. 打开终端（首次要添加本机主机）

左侧 **「系统」→「终端」**。第一次打开会弹「添加主机」，因为面板无法自动认证本机：

![终端首次添加主机](images/panel-06-terminal-host.png)

按图填：

| 字段 | 填什么 |
| --- | --- |
| ① 主机地址 | `127.0.0.1` |
| ② 用户名 | `root` |
| ③ 密码 | 服务器 root 密码 |
| ④ 端口 | `22` |

点 **「保存并连接」**（图 ⑤），之后就能直接用这个终端。

### B3. 解压并安装

在终端里逐条执行（每行单独回车）：

```bash
cd /opt
```

```bash
unzip -o 服务端离线包.zip -d crossdesk-offline
```

```bash
cd /opt/crossdesk-offline
```

```bash
ls
```

看到 `离线安装.sh`、`server/`、`images/` 就对。接着：

```bash
bash 离线安装.sh
```

这一步会做两件事：如果 `images/*.tar` 存在就 `docker load` 导入镜像；然后把 `server/.env.example` 复制成 `.env`、建好 `data` 和 `logs` 目录。

### B4. 改 .env 再启动

用「系统 → 文件」进入 `/opt/crossdesk-offline/server/`，编辑 `.env`（右键或双击打开），把 `EXTERNAL_IP`、`INTERNAL_IP`、两个密钥填成自己的值。

然后回终端：

```bash
cd /opt/crossdesk-offline
```

```bash
bash 离线安装.sh --up
```

`--up` 表示装完顺带把容器拉起来。

### B5. 验证

```bash
docker compose ps
```

```bash
ss -lntup | grep -E ':9099|:3478'
```

期望两个容器都是 `Up`，并且 9099、3478 都在听。

## 两条路线共同的三个必查项

| 检查 | 命令（在面板终端里跑） | 期望 |
| --- | --- | --- |
| 端口 | `ss -lntup \| grep -E ':9099\|:3478'` | 9099 与 3478（tcp+udp）都有监听 |
| coturn 不重启 | `docker inspect crossdesk_coturn --format "{{.State.RestartCount}}"` | 输出 `0` |
| 防火墙 | 云控制台加规则 | `TCP 9099`、`TCP/UDP 3478`、`UDP 50000-60000` |

第三条最容易被忽略：只开 9099 时，客户端能登录、能看到设备在线，但一连接就失败。

# 下半部分：终端命令版

同样的流程，纯命令。已装 Docker 的可以从第 2 节开始。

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

推荐来源 A（上游 zip）：

```bash
mkdir -p /opt/crossdesk && cd /opt/crossdesk
# 把上游 zip 里的 compose.yaml 与 env.example 上传到此目录
ls -l compose.yaml env.example
cp env.example .env && chmod 600 .env
```

来源 B（完整 PE 源码目录）：

```bash
mkdir -p /opt/crossdesk && cd /opt/crossdesk
# 上传源码/server/整个目录内容，必须含 compose.yaml、.env.example 和 docker/
ls -l compose.yaml .env.example docker/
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
YOUR_DOMAIN=crossdesk.example.com
openssl req -x509 -newkey rsa:4096 -sha256 -days 3650 -nodes \
  -keyout ca.key -out api.crossdesk.cn_root.crt \
  -subj "/CN=CrossDesk Root CA/O=CrossDesk" \
  -addext "basicConstraints=critical,CA:TRUE" \
  -addext "keyUsage=critical,keyCertSign,cRLSign"
openssl req -newkey rsa:2048 -nodes -keyout api.crossdesk.cn.key \
  -out server.csr -subj "/CN=$YOUR_DOMAIN"
cat > server.ext <<EOF
[server_cert]
basicConstraints=critical,CA:FALSE
keyUsage=critical,digitalSignature,keyEncipherment
extendedKeyUsage=serverAuth
subjectAltName=@alt_names
[alt_names]
DNS.1=$YOUR_DOMAIN
IP.1=1.2.3.4
EOF
openssl x509 -req -in server.csr -CA api.crossdesk.cn_root.crt -CAkey ca.key \
  -CAcreateserial -out server.crt -days 365 -sha256 \
  -extfile server.ext -extensions server_cert
cat server.crt api.crossdesk.cn_root.crt > api.crossdesk.cn_bundle.crt
chmod 600 api.crossdesk.cn.key ca.key
openssl x509 -in server.crt -noout -subject -issuer -dates -ext subjectAltName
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

我按本文档在**另一台全新的 Ubuntu 24.04 机器**上从零跑了一遍（不是你当前这台生产服务器），下载并解压上游 v1.1.48 `crossdesk-compose.zip`，使用独立数据目录、独立端口和临时测试证书，避免碰生产服务：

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
