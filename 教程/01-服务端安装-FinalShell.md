# 01 · 服务端安装（用 FinalShell 操作）

目标：在 Ubuntu 服务器上把 CrossDesk 信令 + TURN 跑起来，并拿到根证书。

全文使用示例地址。执行前，把 `1.2.3.4`、`10.0.0.5` 和 `crossdesk.example.com` 分别换成实际公网 IP、内网 IP 和域名。

---

## 1. FinalShell 建连接

1. 打开 FinalShell → 左上「文件夹」图标 → 「新建连接」→ **SSH 连接**
2. 按下表填：

| 项 | 填什么 |
| --- | --- |
| 名称 | 随便写，如 `crossdesk` |
| 主机 | 你的公网 IP（例：`1.2.3.4`） |
| 端口 | `22` |
| 认证方法 | 密码 或 私钥 |
| 用户名 | `root`（只有普通账号就填那个账号，后面命令加 `sudo`） |

3. 点「确定」→ 双击刚建的连接，弹出终端
4. **编码设成 UTF-8**：右键连接 →「编辑」→ 终端 → 字符编码选 `UTF-8`，否则中文日志乱码
5. 连上后界面：**左边是文件树（SFTP，默认在 /root）**，下面是终端

---

## 2. 云控制台放通端口（不在 FinalShell 里做）

云服务商控制台 → 安全组 → 放通入站：

| 端口 | 协议 | 用途 |
| --- | --- | --- |
| 9099 | TCP | WSS 信令 / HTTPS 状态接口 |
| 3478 | TCP + UDP | STUN / TURN |
| 50000–60000 | UDP | TURN 中继媒体（NAT 需保留端口号） |

---

## 3. 装 Docker（腾讯云镜像源，逐行执行）

```bash
# 刷新索引并装下载工具
apt-get update -y
apt-get install -y ca-certificates curl

# 建 apt 公钥目录
install -m 0755 -d /etc/apt/keyrings

# 下载腾讯云镜像站的 Docker 官方公钥
curl -fsSL https://mirrors.cloud.tencent.com/docker-ce/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc

# 让 apt 能读这个公钥
chmod a+r /etc/apt/keyrings/docker.asc

# 读系统代号（jammy=22.04，noble=24.04）与架构（amd64/arm64）
. /etc/os-release
CODENAME=$VERSION_CODENAME
ARCH=$(dpkg --print-architecture)

# 写入 apt 源（腾讯云）
echo "deb [arch=$ARCH signed-by=/etc/apt/keyrings/docker.asc] https://mirrors.cloud.tencent.com/docker-ce/linux/ubuntu $CODENAME stable" > /etc/apt/sources.list.d/docker.list

# 核对：必须是 deb [arch=amd64 ...] https://... jammy|noble stable
cat /etc/apt/sources.list.d/docker.list

# 刷新索引
apt-get update

# 查候选版本，出现 Candidate: 才继续
apt-cache policy docker-ce

# 安装 Docker 与 compose 插件
apt-get install -y docker-ce docker-ce-cli containerd.io docker-compose-plugin

# 开机自启并立即启动
systemctl enable --now docker

# 验收：v2.x / v5.x 都正常
docker compose version
```

> 报 `Malformed entry 1 ... ([option] no value)`：说明 `arch=` 是空的，重跑上面 `ARCH=`/`CODENAME=` 那几行后再写一遍源文件。

---

## 3.5 离线安装（服务器不能联网时）

服务器访问不了外网、或 Docker Hub 拉不动镜像时，用离线包：在能联网的机器上打一次包，传进内网解压即用。

仓库里直接带了 [服务端离线包.zip](../服务端离线包/服务端离线包.zip)（约 355 KB，对应上游 **v1.1.48** 源码，不含镜像）。要能真正离线起服务，还需要在联网机器上跑一次打包脚本，得到带镜像的 `服务端离线包-完整.zip`。

**第 1 步：在有网的同架构 Linux 机器上打包。** 要求 Docker + docker compose 插件 + zip，CPU 架构要和服务器一致（都是 x86_64 或都是 arm64）。

```bash
cd 服务端离线包
bash 打包离线包.sh
```

产出的 `服务端离线包.zip` 里有：`server/`（源码 + compose + `.env.example`）、`images/`（服务端与 coturn 的镜像 tar）、`离线安装.sh`。
详细说明见 [服务端离线包 README](../服务端离线包/README.md)。

**第 2 步：把 zip 传到服务器并解压。** 用 FinalShell 左侧文件树把 `服务端离线包.zip` 拖到 `/root`，然后在终端执行：

```bash
cd /root
unzip -o 服务端离线包.zip -d /opt/crossdesk-offline
cd /opt/crossdesk-offline
bash 离线安装.sh
```

脚本会 `docker load` 两个镜像、从模板生成 `.env`、建好 `data` 和 `logs`，并提示你还需要填哪些项。

**第 3 步：填 `.env` 并启动。** 内容与第 4 节的必改项相同，改完执行：

```bash
cd /opt/crossdesk-offline/server
docker compose up -d
docker compose ps
```

之后导入证书、自检、客户端连调，都与下面的在线流程一致。

---

## 4. 拉服务端源码并改配置

```bash
# 浅克隆服务端到 /opt/crossdesk
git clone --depth 1 https://github.com/kunkundi/crossdesk-server.git /opt/crossdesk

# 进目录
cd /opt/crossdesk

# 用模板生成配置
cp .env.example .env

# 生成两个密钥：跑两次，把两次输出分别填进下面两项
openssl rand -hex 32
openssl rand -hex 32

# 编辑配置
vi .env
```

`vi` 用法：按 `i` 进入编辑，改完按 `Esc`，输入 `:wq` 回车保存退出。

`.env` 必改项（其余保持默认）：

```ini
EXTERNAL_IP=1.2.3.4                     # 公网IP（示例，换成你的）：用于证书的 IP 备用地址，改完需重启容器
INTERNAL_IP=10.0.0.5                    # 内网网卡地址（示例）：ip -br -4 address 查，不是公网 IP
CROSSDESK_SERVER_PORT=9099
CROSSDESK_IMAGE=crossdesk/crossdesk-server:v1.1.48
COTURN_AUTH_SECRET=<第一次 openssl 的输出>
COTURN_STATELESS_NONCE_SECRET=<第二次 openssl 的输出>
MIN_PORT=50000
MAX_PORT=60000
ADMIN_USERNAME=                          # 不需要管理后台就留空
ADMIN_PASSWORD=
```

```bash
# 改完核对三项
grep -E '^(EXTERNAL_IP|INTERNAL_IP|CROSSDESK_SERVER_PORT)=' .env
```

---

## 5. 建目录并启动

```bash
# 数据、日志、更新器控制三个目录（compose 会挂载）
mkdir -p /var/lib/crossdesk /var/log/crossdesk /var/lib/crossdesk-updater/control/requests

# 校验 compose 语法
docker compose config -q

# 拉镜像（首次几分钟）
docker compose pull

# 后台启动
docker compose up -d --no-build

# 看状态：两个容器 healthy / running 才算成功
docker compose ps
```

怕断线就先装 tmux：

```bash
# 装 tmux
apt-get install -y tmux

# 新建名为 cd 的会话，之后在里面跑命令
tmux new -s cd

# 断线重连后回到会话
tmux attach -t cd
```

---

## 6. 证书（客户端要用它）

容器首次启动会按 `EXTERNAL_IP` 生成三份文件：

```bash
# 确认三份都在
ls -l /var/lib/crossdesk/certs
```

| 文件 | 用途 |
| --- | --- |
| `api.crossdesk.cn_root.crt` | **下载到 Windows 给客户端用** |
| `api.crossdesk.cn_bundle.crt` | 服务器证书链，别动 |
| `api.crossdesk.cn.key` | 服务器私钥，别外传 |

**用 FinalShell 下载**：左侧文件树路径栏输入 `/var/lib/crossdesk/certs` → 回车 → 右键 `api.crossdesk.cn_root.crt` → 「下载」→ 存到项目的 `源码\证书\`，保留原文件名和内容。

---

## 6.5 用 FinalShell 把证书换成支持域名的版本

**你已经装好服务端的话，直接从这里开始。** 打开 FinalShell，双击对应服务器的 SSH 连接。在下面的黑色终端执行命令。以下命令按 `root` 登录编写（提示符结尾是 `#`）。如果你用普通账号登录，先执行下面这一条。

```bash
# 切换到管理员终端，便于备份和更新服务端证书
sudo -i
```每个代码块执行完再看下一块。若有报错，停在该步。

### 先理解这两个文件

客户端连接时，服务器会出示一张证书，客户端会检查两件事。第一，证书上写的地址和你输入的地址是否一致。第二，签发这张证书的根证书是否受信任。如果旧证书只包含 IP，即使域名解析正确，通过域名访问也会因名称不匹配而失败。下面生成一套**同时支持域名和 IP** 的证书，方便旧客户端继续用 IP。

- `api.crossdesk.cn_bundle.crt` 是服务器出示的证书链，放在服务器上。
- `api.crossdesk.cn.key` 是服务器私钥，留在服务器上。
- `api.crossdesk.cn_root.crt` 是客户端用于验证服务器的根证书。**唯一需要下载的是这个文件。**

这些文件名由服务端程序读取，所以换成自己的域名后，文件名照旧。这里按默认数据目录 `/var/lib/crossdesk` 和默认端口 `9099` 操作。

### 1. 确认证书确实需要更换

```bash
# 进入服务端部署目录，后面的 Docker 命令会在这里读 compose.yaml 和 .env
cd /opt/crossdesk
```

```bash
# 查看两个容器是否在运行，并确认这就是你的部署目录
docker compose ps
```

```bash
# 显示当前证书认哪些地址。SAN 就是证书认可的地址列表
openssl x509 -in /var/lib/crossdesk/certs/api.crossdesk.cn_bundle.crt -noout -ext subjectAltName
```

只看到 `IP Address:1.2.3.4` 就继续第 2 步。已经看到 `DNS:crossdesk.example.com` 就先跳到第 5 步验证。若提示文件找不到，先核对部署时是否改了 `.env` 里的 `CROSSDESK_DATA_DIR`。

### 2. 备份旧证书，在独立目录做新证书

下面几条都在**同一个 FinalShell 终端**执行，后面会用到这里记下的目录。

```bash
# 创建仅当前账号可访问的工作目录，并记下它的位置
CERT_WORK=$(mktemp -d /root/crossdesk-cert.XXXXXX)
```

```bash
# 显示工作目录。把打印的路径记下来，回退时会用到
printf '%s\n' "$CERT_WORK"
```

```bash
# 把旧证书目录完整复制到工作目录下的 original，保留原有权限
cp -a /var/lib/crossdesk/certs "$CERT_WORK/original"
```

```bash
# 进入工作目录，后面生成的文件都放在这里
cd "$CERT_WORK"
```

```bash
# 让接下来生成的文件默认只有当前账号可读写
umask 077
```

### 3. 生成并检查新证书

```bash
# 生成根证书 root.crt 和用于签发证书的根私钥 root.key
openssl req -x509 -newkey rsa:3072 -noenc -sha256 -days 3650 -keyout root.key -out root.crt -subj '/CN=Example CrossDesk Root CA' -addext 'basicConstraints=critical,CA:TRUE' -addext 'keyUsage=critical,keyCertSign,cRLSign'
```

```bash
# 生成服务器私钥 server.key 和签发申请 server.csr
openssl req -new -newkey rsa:2048 -noenc -keyout server.key -out server.csr -subj '/CN=crossdesk.example.com'
```

```bash
# 写入证书用途和两个允许的地址。最后的 > server.ext 表示保存到文件
printf '%s\n' 'basicConstraints=critical,CA:FALSE' 'keyUsage=critical,digitalSignature,keyEncipherment' 'extendedKeyUsage=serverAuth' 'subjectAltName=DNS:crossdesk.example.com,IP:1.2.3.4' > server.ext
```

```bash
# 用刚生成的根证书签发服务器证书，有效期为 365 天
openssl x509 -req -in server.csr -CA root.crt -CAkey root.key -CAcreateserial -out server.crt -days 365 -sha256 -extfile server.ext
```

```bash
# 检查根证书能否验证服务器证书，并确认域名匹配
openssl verify -CAfile root.crt -purpose sslserver -verify_hostname crossdesk.example.com server.crt
```

```bash
# 检查旧的公网 IP 也能匹配同一张证书
openssl verify -CAfile root.crt -purpose sslserver -verify_ip 1.2.3.4 server.crt
```

**两条都显示 `server.crt: OK` 才继续。** 这一阶段还没有替换正在运行的服务器证书。

```bash
# 合并服务器证书和根证书，生成服务端要读取的证书链
cat server.crt root.crt > bundle.crt
```

### 4. 替换证书并重启服务

这一步会让在线客户端短暂断开。旧版本只信任旧根证书的客户端，需要在第 6 步换上新根证书。

```bash
# 更新服务端证书链，服务器仍按原来的文件名读取
install -m 0644 bundle.crt /var/lib/crossdesk/certs/api.crossdesk.cn_bundle.crt
```

```bash
# 更新对应的服务器私钥，文件权限限制为 root 读写
install -m 0600 server.key /var/lib/crossdesk/certs/api.crossdesk.cn.key
```

```bash
# 保存新根证书，稍后用 FinalShell 下载它
install -m 0644 root.crt /var/lib/crossdesk/certs/api.crossdesk.cn_root.crt
```

```bash
# 回到 Compose 部署目录
cd /opt/crossdesk
```

```bash
# 重启信令服务和 Coturn，让两个正在运行的容器重新读取证书
docker compose restart crossdesk-server coturn
```

```bash
# 等几秒后查看容器状态，服务应处于运行状态
docker compose ps
```

### 5. 验证服务器正在使用新证书

```bash
# 从服务器本机请求 /stats，仍按域名验证证书。这样先把 DNS 与公网网络因素排除
curl -fsS --noproxy '*' --max-time 10 --cacert /var/lib/crossdesk/certs/api.crossdesk.cn_root.crt --resolve crossdesk.example.com:9099:127.0.0.1 https://crossdesk.example.com:9099/stats
```

看到含 `online_device_count` 的 JSON，说明服务器已用新证书通过域名验证。数字是 `0` 也正常，表示当时没有客户端在线。若有报错，先看文件日志。当前 Compose 关闭了 Docker 日志驱动。

```bash
# 查看当天服务端日志最后 40 行，定位启动或证书报错
tail -n 40 "/var/log/crossdesk/crossdesk-server_$(date +%F).log"
```

### 6. 下载根证书，再连接 Windows 或安卓

1. 在 FinalShell 文件列表的路径栏输入 `/var/lib/crossdesk/certs`，回车。
2. 下载 `api.crossdesk.cn_root.crt` 原件到项目的 `源码\证书\`。根私钥和服务器私钥保存在服务器端。
3. 编辑项目根目录的 `服务器配置.json`，填写信令域名、端口和 `源码/证书/api.crossdesk.cn_root.crt`。
4. 双击 `源码\一键编译.cmd` 生成 Windows EXE 和 Android APK。两个包会携带同一张根证书，接收方无需把证书装进系统信任库。[Windows 编译教程](02-客户端编译-Windows.md) · [Android 编译教程](03-安卓编译.md)
5. Windows 底部出现「已连接服务器」并生成本机 ID 后，从手机连接一次并确认能看到画面。只有这一步完成，才算你的实际远控链路已验收。

如果服务器本机验证成功，但 Windows 还是连不上，回到 Windows PowerShell 执行以下命令。若本机查不到而公共 DNS 查得到，检查本机 DNS 缓存或所用 DNS。

```powershell
# 查 Windows 当前用的 DNS，应该返回 1.2.3.4
Resolve-DnsName crossdesk.example.com -Type A
```

```powershell
# 从 Windows 测试公网信令端口，TcpTestSucceeded 应为 True
Test-NetConnection crossdesk.example.com -Port 9099
```

### 7. 换证书后服务起不来时，恢复旧证书

仅在需要回退时执行。请用第 2 步记下的实际目录恢复 `CERT_WORK`，如果还在原终端可直接用现有值。确认路径无误再继续。

```bash
# 确认这里确实是第 2 步备份的旧证书目录
ls -l "$CERT_WORK/original"
```

```bash
# 恢复旧证书链、私钥和根证书，并保留备份时的权限
cp -a "$CERT_WORK/original/api.crossdesk.cn_bundle.crt" "$CERT_WORK/original/api.crossdesk.cn.key" "$CERT_WORK/original/api.crossdesk.cn_root.crt" /var/lib/crossdesk/certs/
```

```bash
# 从部署目录重启服务，让它重新读取旧文件
docker compose -f /opt/crossdesk/compose.yaml restart crossdesk-server coturn
```

回退后客户端继续用旧根证书，地址填 `1.2.3.4`。

---

## 7. 自检

```bash
# 用证书校验 TLS，把公网 IP 映射到本机回环，请求 /stats
curl --cacert /var/lib/crossdesk/certs/api.crossdesk.cn_root.crt --connect-to "1.2.3.4:9099:127.0.0.1:9099" "https://1.2.3.4:9099/stats"
```

返回 JSON 里有 `online_device_count` 字段 = 服务活着。

```bash
# 端口监听
ss -lntup | grep -E '9099|3478'

# 服务端日志最近 15 行
tail -n 15 /var/log/crossdesk/crossdesk-server_*.log
```

---

## 8. 常见问题

| 现象 | 原因 | 处理 |
| --- | --- | --- |
| `curl: (35) Recv failure` | 用了 `get.docker.com`，官方源被重置 | 按第 3 节用腾讯云镜像源 |
| `Malformed entry 1 ... no value` | 源文件里 `arch=` 或代号为空 | 重跑 `ARCH=`/`CODENAME=` 后重写源文件 |
| `Package 'docker-ce' has no installation candidate` | 源没生效 | `apt-get update` 后看 `apt-cache policy docker-ce` 有没有 Candidate |
| 容器起不来 | `.env` 的 IP 错 / 目录没建 | `docker compose logs --tail=80 crossdesk-server` |
| 改 `.env` 不生效 | 只 restart，没重建容器 | `docker compose up -d --no-build` |
| 外部打不开 9099 | 安全组没放通 | 控制台放通 9099/TCP、3478/TCP+UDP、50000–60000/UDP |
| 粘贴的脚本报 `bad interpreter` | 文件被存成 CRLF | `sed -i 's/\r$//' 文件名` |

---

服务端到这里就完成了。接下来：

- Windows 客户端编译 → `02-客户端编译-Windows.md`
- 安卓客户端编译 → `03-安卓编译.md`
