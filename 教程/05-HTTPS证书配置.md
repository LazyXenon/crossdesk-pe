# 05 HTTPS 证书配置（完整可用版）

这篇只讲一件事：**把站点从 `http://` 变成能正常访问的 `https://`**，并确认证书有效、会自动续期。

本文的每条命令和配置都在真实服务器上跑过，文中"实测输出"就是当时的返回。文中域名写作 `cd.example.com`，服务器公网 IP 写作 `1.2.3.4`，截图里的站点名已隐去。

> 站点本身怎么建、文件怎么传，见 [04 下载站部署](04-下载站部署-1Panel.md)。本篇假设站点已经建好、能通过 `http://` 打开。

## 先看结果长什么样

做完全篇，这三条命令应该这样返回：

```bash
curl -I http://cd.example.com/     # 301（跳 https）
curl -I https://cd.example.com/    # 200
openssl x509 -in /opt/1panel/apps/openresty/openresty/www/sites/cd.example.com/ssl/fullchain.pem -noout -subject -issuer -dates
```

实测输出：

```
subject=CN = cd.lazyxenon.fun
issuer=C = US, O = Let's Encrypt, CN = YE1
notBefore=Dec  7 15:05:31 2026 GMT
notAfter=Mar  7 15:05:30 2027 GMT
```

`issuer` 是 Let's Encrypt、`notAfter` 是 90 天后，就说明证书是对的。

## 第 0 步：三条前提，先自检

HTTPS 出问题，九成是这三条没满足。先在服务器上跑一遍：

```bash
# 1. 域名是否指向本机
dig +short cd.example.com

# 2. 80 / 443 端口是否在听
ss -lntp | grep -E ':80 |:443 '

# 3. 80 端口能否从公网访问（在你自己电脑上执行）
curl -I http://cd.example.com/
```

预期：

| 检查 | 期望结果 | 不满足时 |
| --- | --- | --- |
| 解析 | 返回你的公网 IP | 去域名商加 A 记录，TTL 600，等生效；Cloudflare 要把橙云改灰云（仅 DNS） |
| 端口 | `openresty` 占着 `0.0.0.0:80`、`0.0.0.0:443` | 面板「网站」页确认 OpenResty 已启动 |
| 公网 80 | 200 / 301 / 403 | 云平台安全组放行 `TCP:80`、`TCP:443`；系统防火墙 `ufw allow 80,443` |

第二条命令的实测输出：

```
LISTEN 0 511 0.0.0.0:80  ... users:(("openresty",...))
LISTEN 0 511 0.0.0.0:443 ... users:(("openresty",...))
```

## 第 1 步：选一条签发路线

| | 路线 A：acme.sh 命令 | 路线 B：面板点选 |
| --- | --- | --- |
| 适合谁 | 想一次做完、喜欢看输出 | 不想碰命令行 |
| 实测状态 | ✅ 已用它签出当前在用的证书 | 表单/账户流程已核对，签发后需按第 3 步修配置 |
| 自动续期 | acme.sh 自带 cron | 面板自己管 |
| 证书落盘位置 | 你指定的 `ssl/` 目录 | 面板证书库 |

两条路最后都要做第 3 步（站点配置），因为这一步决定 443 能不能正常响应。

---

## 路线 A：acme.sh 签发（实测）

### A1. 签发

服务器已装 acme.sh（`/root/.acme.sh/acme.sh`）。webroot 用 OpenResty 的网页根目录，这样 CA 来取验证文件时能读到：

```bash
cd /root/.acme.sh
./acme.sh --issue -d cd.example.com \
  --webroot /opt/1panel/apps/openresty/openresty/root \
  --server letsencrypt
```

成功时末尾会打印 `Cert success` 和证书路径。产物在 `/root/.acme.sh/cd.example.com_ecc/`。

### A2. 安装到站点目录，并让 OpenResty 自动重载

```bash
SITE=/opt/1panel/apps/openresty/openresty/www/sites/cd.example.com
cd /root/.acme.sh
./acme.sh --install-cert -d cd.example.com --ecc \
  --key-file       "$SITE/ssl/privkey.pem" \
  --fullchain-file "$SITE/ssl/fullchain.pem" \
  --reloadcmd      "docker exec 1Panel-openresty-qNwE nginx -s reload"
```

实测输出：

```
Installing key to: .../ssl/privkey.pem
Installing full chain to: .../ssl/fullchain.pem
Running reload cmd: docker exec 1Panel-openresty-qNwE nginx -s reload
Reload successful
```

> 容器名 `1Panel-openresty-qNwE` 是这台机器的，你的可能不同：
> `docker ps --format '{{.Names}}' | grep -i openresty`

`--reloadcmd` 的意义：90 天后自动续期时，acme.sh 续完会自己重载 OpenResty，你不用管。

### A3. 确认续期任务在

```bash
crontab -l | grep acme
```

能看到一条 `acme.sh --cron` 的记录即可。没有就补：

```bash
cd /root/.acme.sh && ./acme.sh --install-cronjob
```

---

## 路线 B：面板点选签发

### B1. 在「证书」页申请

1. 左侧「网站」分组 → **「证书」**；
2. 点 **「申请证书」**。

![证书页：点申请证书](images/cert-01-ssl.png)

表单只动三处：

| 位置 | 填法 |
| --- | --- |
| ① 主域名 | `cd.example.com`（也可用「从网站中获取」） |
| ② Acme 账户 | 第一次为空，见 B2 |
| ③ 验证方式 | 选 **HTTP** |

![申请证书表单](images/cert-02-apply.png)

![验证方式选 HTTP](images/cert-03-http.png)

选 HTTP 后下方会写：「HTTP 模式需要安装 OpenResty」（已满足）、「HTTP 模式无法申请泛域名证书」（单域名不受影响）。

### B2. 第一次先建 Acme 账户

1. 同页点 **「Acme 账户」** → **「创建」**；
2. 填邮箱（到期提醒）；
3. 类型选 **Let's Encrypt**；确认。

![Acme 账户：点创建](images/cert-04-acme.png)

回到 B1 的表单，② 选刚建账户，勾「自动续签」，点「确认」。等 10~60 秒，列表出现 `cd.example.com`、状态**已签发**。

### B3. 挂到站点

站点名 → 左侧 **「HTTPS」** → 打开开关 → **SSL 选项选「选择已有证书」** → 选 Acme 账户和刚签的证书 → HTTP 选项选「访问 HTTP 自动跳转到 HTTPS」→ 保存。

![站点 HTTPS：选已有证书](images/ui-09-https-on.png)

> 这里没有"创建证书"选项，证书必须先在「证书」页签好，再回来选。

---

## 第 3 步：站点配置（关键，两条路线都要做）

### 3.1 为什么必须自己看一眼配置

面板在开启 HTTPS 时会**自动追加**一个 server 块。如果这个站点之前手写过配置，就会变成**两个监听 443、同名 server_name** 的块，而且面板那个块里有：

```nginx
location / { return 301 https://$host$request_uri; }   # 443 的请求也被跳走
```

结果：443 收到 301 → 又跳到 443 → **无限重定向**，浏览器表现就是打不开、一直转圈。

一条命令判断：

```bash
docker exec 1Panel-openresty-qNwE nginx -t 2>&1 | grep conflicting
```

有输出（`conflicting server name "cd.example.com" on 0.0.0.0:443`）就是这个问题。

### 3.2 正确配置：两个块，各管一个端口

规则只有一条：**一个域名只能有一个监听 443 的 server 块**，跳转只写在 `listen 80` 的块里。

```nginx
server {
    listen 80 ;
    server_name cd.example.com ;
    # 证书验证走这个路径，必须放在跳转之前，否则续期会失败
    location ^~ /.well-known/acme-challenge {
        allow all ;
        root /usr/share/nginx/html ;
    }
    location / {
        return 301 https://$host$request_uri ;
    }
}

server {
    listen 443 ssl http2 ;
    server_name cd.example.com ;
    index index.html ;
    root /www/sites/cd.example.com/index ;
    access_log /www/sites/cd.example.com/log/access.log main ;
    error_log /www/sites/cd.example.com/log/error.log ;

    ssl_certificate     /www/sites/cd.example.com/ssl/fullchain.pem ;
    ssl_certificate_key /www/sites/cd.example.com/ssl/privkey.pem ;
    ssl_protocols TLSv1.2 TLSv1.3 ;
    ssl_prefer_server_ciphers on ;
    ssl_session_cache shared:SSL:10m ;
    ssl_session_timeout 10m ;

    add_header Strict-Transport-Security "max-age=31536000" always ;
    add_header X-Content-Type-Options nosniff always ;

    # 安装包按"下载"返回，而不是被浏览器当网页打开
    location ~* \.(exe|apk|zip)$ {
        add_header Content-Disposition "attachment" ;
        expires 1h ;
        try_files $uri =404 ;
    }
    location / {
        try_files $uri $uri/ /index.html ;
    }
}
```

三个要点：

- `listen 443 ssl http2 ;` —— 这版 OpenResty 不认 `http2 on;`，写了会报 `unknown directive "http2"`；
- `.well-known/acme-challenge` 必须留在 80 那个块里、且在 `return 301` 之前，否则续期时 CA 取不到文件；
- 路径写**容器内**的 `/www/sites/...`，不是宿主机那串长路径。

### 3.3 两种改法

**改法一：面板内改（推荐，界面可见）**

站点名 → 顶部 **「配置文件」** 页签 → 把上面整段粘进去 → 点 **「保存并重载」**。

![配置文件页签与保存并重载](images/cert-05-config-tab.png)

**改法二：终端改**

```bash
F=/opt/1panel/apps/openresty/openresty/conf/conf.d/cd.example.com.conf
cp "$F" "$F.bak-$(date +%m%d%H%M)"     # 先备份
vi "$F"                                # 粘贴上面配置，:wq 保存

docker exec 1Panel-openresty-qNwE nginx -t
docker exec 1Panel-openresty-qNwE nginx -s reload
```

`nginx -t` 必须是 `test is successful` 且**没有 conflicting 警告**，再 reload。

## 第 4 步：验证（这几条都过才算完）

```bash
# 1. 配置无冲突、语法正确
docker exec 1Panel-openresty-qNwE nginx -t 2>&1 | grep -E "successful|conflicting"

# 2. 本机带 SNI 访问 443（不加 --resolve 会握手失败，那是测法问题不是配置问题）
curl -skvo /dev/null --resolve cd.example.com:443:127.0.0.1 https://cd.example.com/ 2>&1 | grep "^< HTTP"

# 3. 从公网访问（在你电脑上）
curl -I https://cd.example.com/          # 200
curl -I http://cd.example.com/           # 301

# 4. 证书信息
openssl x509 -in /www/sites/.../ssl/fullchain.pem -noout -issuer -dates
```

实测通过的输出：

```
nginx: configuration file ... test is successful
< HTTP/2 200
https://cd.lazyxenon.fun/  → 200
http://cd.lazyxenon.fun/   → 301
issuer=C = US, O = Let's Encrypt, CN = YE1
notAfter=Mar  7 15:05:30 2027 GMT
```

浏览器再确认三点：地址栏有小锁、点锁能看到签发者是 Let's Encrypt、点下载按钮能弹出保存框。

## 第 5 步：自动续期确认

Let's Encrypt 有效期 90 天。两条路线都会自动续，但要确认一下：

**路线 A（acme.sh）**

```bash
crontab -l | grep acme        # 有 --cron 记录
/root/.acme.sh/acme.sh --list # 看 NextRenew 时间
```

想手动验一次续期有没有配好（不会重复签发，只在 30 天内才真续）：

```bash
/root/.acme.sh/acme.sh --renew -d cd.example.com --ecc --force
```

续完会自动执行 `--reloadcmd` 重载 OpenResty。

**路线 B（面板）**

「证书」页里那条记录会显示到期时间，面板自己按 30 天续；到期前可在该行操作里点「续签」手动试一次。

## 第 6 步：换域名 / 迁服务器

顺序照抄就行：

1. 新域名加 A 记录指向服务器，等解析生效（`dig` 确认）；
2. 按第 0 步确认 80/443 通；
3. 重签证书：路线 A 把 `-d` 换成新域名重跑 A1/A2；路线 B 在「证书」页再申请一张；
4. 站点配置里把 `server_name` 和 `ssl_certificate` 路径改成新的；
5. `nginx -t` + `-s reload`，按第 4 步验证。

## 故障排查

| 现象 | 原因 | 处理 |
| --- | --- | --- |
| 浏览器一直转圈 / `ERR_TOO_MANY_REDIRECTS` | 两个 443 块，且其一无条件 301 | 看 `nginx -t` 的 conflicting 警告，按第 3 步换成单块配置 |
| `nginx: [emerg] unknown directive "http2"` | 老版本 OpenResty 不认 `http2 on;` | 改成 `listen 443 ssl http2 ;` |
| `curl -k https://127.0.0.1` 握手失败 | 没带 SNI，nginx 用了默认站点的证书 | 用 `--resolve cd.example.com:443:127.0.0.1` 测 |
| 证书报 `DNS problem: NXDOMAIN` | 域名没解析 | 回第 0 步 |
| 证书报 `Timeout during connect` | 80 没放通 | 云安全组 + 系统防火墙 |
| 证书报 `Invalid response ... 404` | 站点 `root` 错，或 `.well-known` 被 301 掉 | 检查 80 块里 acme 的 `location` 在 `return 301` 之前 |
| 证书报 `unauthorized` | Cloudflare 橙云没关，或 WAF 拦 | 改灰云（仅 DNS） |
| 站点能开但 exe 被浏览器当网页打开 | 缺 `Content-Disposition: attachment` | 加第 3 步里那个 `location ~* \.(exe\|apk\|zip)$` 段 |
| 续期后站点证书变旧 | `--reloadcmd` 没生效 | 手动 `docker exec ... nginx -s reload`，并检查容器名是否写错 |

## 回滚

改配置前先备份（第 3 步命令里已包含 `cp ... .bak-时间`）。出问题时：

```bash
F=/opt/1panel/apps/openresty/openresty/conf/conf.d/cd.example.com.conf
cp "$F.bak-XXXX" "$F"
docker exec 1Panel-openresty-qNwE nginx -t && docker exec 1Panel-openresty-qNwE nginx -s reload
```

证书文件同理，`ssl/` 目录里旧的 `fullchain.pem`、`privkey.pem` 建议各留一份 `.bak`。
