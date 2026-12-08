# 01 服务端安装（FinalShell 面板版）

目标：在一台 Linux 云服务器上把 CrossDesk 服务端跑起来，让客户端能登录。

**上半部分全是 FinalShell 里的点击操作**，不需要背命令；**下半部分是同一套流程的命令版**，排障或批量部署时用。

> 文中服务器 IP 写作 `1.2.3.4`，主机名写作 `server`，域名写作 `example.com`，截图里的真实信息已打码替换。照着自己填即可。

## 做完的样子

终端里执行最后一条检查，应该看到两个容器都 `Up`：

```
crossdesk_server   Up (healthy)
crossdesk_coturn   Up
```

---

# 上半部分：FinalShell 面板操作

## 第 1 步：新建一个 SSH 连接

1. 打开 FinalShell，左侧「连接管理器」里点 **新建**（文件夹图标旁边的 `+`）；
2. 选 **SSH 连接**，按下表填：

| 字段 | 填什么 |
| --- | --- |
| 名称 | 随便，比如 `crossdesk-server` |
| 主机 | `1.2.3.4`（你的公网 IP） |
| 端口 | `22` |
| 认证方法 | 密码 |
| 用户名 | `root` |
| 密码 | 你的 root 密码 |

3. 点「确定」保存，双击这条连接开始连接；
4. 首次会弹指纹确认，点「接受并保存」。

连上后就是下面这个界面：

![FinalShell 主界面](images/fs-01-overview.png)

四个区域记一下，后面每一步都在这上面操作：

| 标号 | 区域 | 用途 |
| --- | --- | --- |
| ① | 连接标签 | 一个标签就是一个会话，可同时连多台 |
| ② | 终端区 | 敲命令、看输出 |
| ③ | 底部文件面板 | 浏览服务器文件、上传下载、打开编辑器 |
| ④ | 命令输入条 | 一次执行一条命令的回车框（等同在终端里敲） |

## 第 2 步：在文件面板里进入 `/opt/crossdesk`

1. 点底部 **「文件」** 标签（图下 ①）；
2. 上方路径栏直接输入 `/opt/crossdesk` 回车（图下 ②）；
3. 列表里能看到 `.env`、`compose.yaml` 就对了（图下 ③）。

![文件面板与路径](images/fs-02-filepanel.png)

> `.env` 是以点开头的隐藏文件。如果列表里没有，在文件面板设置里勾上「显示隐藏文件」。

## 第 3 步：上传 `compose.yaml` 和 `.env`

面板右上角有一排图标（图下 ④）：刷新、上传、下载。

1. 点 **上传**（向上箭头那个），选择本地的 `compose.yaml`，传到现在这个目录；
2. 同样再传 `.env`；
3. 传完刷新一下，列表里文件大小不为 0 就成功。

也可以直接把本地文件**拖进文件面板**，效果一样。

## 第 4 步：用内置编辑器改 `.env`

1. 在列表里选中 `.env`；
2. 右键 → **编辑**（或直接双击），FinalShell 会用内置编辑器打开它；
3. 只改下面这几个值，其余保持原样：

```ini
EXTERNAL_IP=1.2.3.4          # 公网 IP
INTERNAL_IP=10.1.0.17        # 网卡内网地址，绝不能填公网 IP
CROSSDESK_SERVER_PORT=9099
COTURN_PORT=3478
MIN_PORT=50000
MAX_PORT=60000
COTURN_AUTH_SECRET=openssl rand -hex 32 生成的第一串
COTURN_STATELESS_NONCE_SECRET=openssl rand -hex 32 生成的第二串
```

4. `Ctrl+S` 保存，关掉编辑器。

**`INTERNAL_IP` 怎么查**：在终端区敲 `ip -br -4 address`，看 `eth0` 后面那个地址（形如 `10.1.0.17/22`），只填斜杠前面的部分。

**两个密钥怎么来**：终端区执行 `openssl rand -hex 32`，连按两次，两次结果分别贴进去。

## 第 5 步：启动服务

在命令输入条（图 ④）里输入下面这条，回车：

```
cd /opt/crossdesk && docker compose up -d
```

等十几秒，看终端输出出现 `Started`。然后确认：

```
docker compose ps
```

![终端区与命令输入条](images/fs-03-terminal.png)

期望输出：

```
crossdesk_server   Up (healthy)
crossdesk_coturn   Up
```

## 第 6 步：三个必查项（这次踩过的坑）

### 6.1 `INTERNAL_IP` 必须是网卡地址

填成公网 IP，coturn 会绑不上网卡，反复重启，表现为「3478 端口连不上」。

```
docker inspect crossdesk_coturn --format "{{.State.Status}} {{.RestartCount}}"
```

`RestartCount` 一直涨就是这个问题。

### 6.2 证书文件必须存在

```
ls -l /var/lib/crossdesk/certs/
```

要有 `api.crossdesk.cn.key` 和 `api.crossdesk.cn_bundle.crt`。缺了的话 `crossdesk_server` 会一直 `unhealthy`，而 coturn 依赖它健康，于是两个都起不来。

### 6.3 云防火墙要放行 UDP 50000-60000

这是媒体中继端口段，只放 9099 和 3478 的话，客户端能登录、能看到在线设备，但一连接就「连接失败」。

```
协议      端口              策略
TCP       9099              允许（信令）
TCP/UDP   3478              允许（STUN/TURN）
UDP       50000-60000       允许（中继媒体）
```

---

# 下半部分：终端命令版

同一条流程，纯命令，适合批量部署或排障。

## 1. 准备目录与文件

```bash
mkdir -p /opt/crossdesk
cd /opt/crossdesk
# 把 compose.yaml 和 .env 放进这个目录（scp / FinalShell 上传都行）
ls -l compose.yaml .env
```

## 2. 生成两个密钥

```bash
openssl rand -hex 32   # 填 COTURN_AUTH_SECRET
openssl rand -hex 32   # 填 COTURN_STATELESS_NONCE_SECRET
```

## 3. 确认内网地址

```bash
ip -br -4 address
```

输出示例（取 `eth0` 那行）：

```
eth0   UP   10.1.0.17/22
```

`INTERNAL_IP` 就填 `10.1.0.17`。

## 4. 编辑 `.env`

```bash
vi .env
```

必改项：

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

`vi` 用法：`i` 进入编辑 → 改 → `Esc` → `:wq` 回车。

## 5. 启动并检查

```bash
cd /opt/crossdesk
docker compose up -d
docker compose ps
```

实测正常输出：

```
NAME               STATUS
crossdesk_server   Up 19 hours (healthy)
crossdesk_coturn   Up (restarts=0)
```

## 6. 验证端口真的在听

```bash
ss -lntup | grep -E ':9099|:3478'
```

期望：

```
tcp   LISTEN  0.0.0.0:9099     crossdesk-server
tcp   LISTEN  <内网IP>:3478    turnserver
udp   UNCONN  <内网IP>:3478    turnserver
```

## 7. 从外部验证（在你自己的电脑上）

```powershell
Test-NetConnection 1.2.3.4 -Port 9099
```

能连上说明信令通了。中继是否可用要看客户端日志里有没有 `relay` 候选。

## 8. 常见问题

| 现象 | 原因 | 处理 |
| --- | --- | --- |
| `3478` 端口 `Connection refused` | coturn 没起来（`INTERNAL_IP` 填错最常见） | 改成网卡地址后 `docker compose up -d` |
| `crossdesk_coturn` 一直 `Restarting` | 同上，绑不上 `--listening-ip` | 同上 |
| `crossdesk_server` 一直 `unhealthy` | 缺 `certs/` 证书文件 | 补 `api.crossdesk.cn.key` 与 `_bundle.crt` |
| 能登录、能看到 ID，但一连接就失败 | 只开了 9099 | 补 `UDP 50000-60000` |
| 手机（流量）连不上电脑（校园网） | 双方都是对称 NAT，必须走中继 | 同上，并确认 coturn 在跑 |
| 改完 `.env` 没反应 | 容器没重建 | `docker compose up -d` 会重建 |

## 9. 常用维护命令

```bash
cd /opt/crossdesk
docker compose ps                     # 状态
docker compose up -d                  # 改完 .env 后重建
docker compose restart crossdesk-server
docker compose logs --tail 50 crossdesk-server
tail -50 /var/log/crossdesk/coturn/turn.log
```
