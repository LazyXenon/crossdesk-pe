# 04 下载站部署（FinalShell + 1Panel）

目标：把编好的 Windows 安装包和 Android APK 放到网上，用域名直接下载，例如 `https://cd.example.com/`。

本文分两部分：

- **上半部分：纯面板操作**，全程点鼠标，不需要记命令，每步都圈了要点的按钮；
- **下半部分：命令版**，适合批量更新、排查问题，或面板操作不灵时对照。

> 文中的域名统一写作 `cd.example.com`，服务器公网 IP 写作 `1.2.3.4`，执行时换成你自己的值。截图里的站点名已隐去，只保留示例域名。

---

# 上半部分：纯 UI 版（跟着点就行）

## 第 0 步：域名解析 + 放行 80/443（申请证书的前提）

后面第 5 步要在面板里申请 Let's Encrypt 证书。证书机构要证明「这个域名确实是你的」，办法是**从公网访问 `http://你的域名/.well-known/acme-challenge/随机串`**，读到面板放进去的验证文件。所以必须同时满足三件事，缺一件就申请失败：

1. 域名解析到这台服务器的公网 IP；
2. 公网的 80 端口能通（验证走 HTTP，不走 HTTPS）；
3. 这台机器上 80 端口有程序在听（OpenResty 已经在听，装好面板就有）。

### 0.1 加一条 A 记录

打开你买域名那家的控制台（腾讯云 DNSPod / 阿里云云解析 / Cloudflare 都行），进「解析」页，点「添加记录」：

| 字段 | 填法 | 例子 |
| --- | --- | --- |
| 主机记录 | 子域名前缀，**只写前缀** | `cd` |
| 记录类型 | `A` | `A` |
| 记录值 | 服务器**公网 IP** | `1.2.3.4` |
| 线路/线路类型 | 默认 | 默认 |
| TTL | 600（秒），越小生效越快 | `600` |

保存后等 1～10 分钟。**用 Cloudflare 的话，那条记录要把橙色云朵点成灰色（仅 DNS）**，否则请求先到 Cloudflare，验证文件取不到，证书申请会报 `unauthorized`。

在服务器上验证（把域名换成你自己的）：

```bash
nslookup cd.example.com 8.8.8.8
# 或
dig +short cd.example.com
```

看到返回你服务器的公网 IP 就对了。如果返回别的 IP、或返回空，就是还没生效或填错，继续等/改。

### 0.2 放行 80 和 443

这一步最容易漏，因为**有两层防火墙**，两层都要放行：

**第一层：云平台（安全组 / 防火墙）** —— 新服务器默认只开 22，80/443 往往是关的。

- **腾讯云轻量应用服务器**：控制台 →「轻量应用服务器」→ 点你这台实例 → 上方「防火墙」页 → 「添加规则」→ 应用类型选 `HTTP (80)`，再重复一次选 `HTTPS (443)` → 确定；
- **腾讯云 CVM**：控制台 → 实例 → 「安全组」→ 编辑规则 → 入站规则 → 添加 `TCP:80`、`TCP:443`，来源 `0.0.0.0/0`；
- **阿里云**：ECS → 安全组 → 配置规则 → 入方向 → 手动添加 `80/80`、`443/443`，授权对象 `0.0.0.0/0`；
- **其他厂商**：找「安全组」「防火墙」「网络 ACL」，加同样的入方向规则。

**第二层：系统防火墙（服务器里）** —— 1Panel 装的机器常见 ufw 或 firewalld：

```bash
# Ubuntu / Debian（ufw）
ufw status
# 如果显示 active，就放行：
ufw allow 80/tcp && ufw allow 443/tcp

# CentOS / Rocky（firewalld）
firewall-cmd --state
firewall-cmd --permanent --add-service=http
firewall-cmd --permanent --add-service=https
firewall-cmd --reload
```

`ufw status` 显示 `inactive`，说明系统层没拦，只需要管云平台那层。

**第三层：确认有程序在听**

```bash
ss -lntp | grep -E ':80 |:443 '
```

正常会看到 `openresty` 占着 `0.0.0.0:80` 和 `0.0.0.0:443`。没有的话先回去确认 OpenResty 已启动（面板「网站」页顶部能看到「已启动」）。

### 0.3 从公网验证

在你自己电脑上（不是服务器上）执行：

```bash
curl -I http://cd.example.com
```

- 返回 `HTTP/1.1 200` 或 `301` → 通了，可以申请证书；
- 返回 `Connection timed out` → 80 没放行（多半是云平台那层）；
- 返回 `Could not resolve host` → 解析没生效；
- 手机切 4G 打开 `http://cd.example.com` 也能验证，比 curl 更直观。

### 0.4 申请证书时的报错对照

| 面板报错 | 含义 | 处理 |
| --- | --- | --- |
| `DNS problem: NXDOMAIN` | 域名查不到 | 解析没加或没生效，等 TTL |
| `Timeout during connect` | 80 连不上 | 云平台/系统防火墙没放行 |
| `Invalid response ... 404` | 能连上但找不到验证文件 | 站点 `root` 指错了，或站点没建在这个域名上 |
| `unauthorized` / `403` | 请求被挡在中间层 | Cloudflare 代理没关（橙云），或 WAF 拦了 |
| `too many certificates already issued` | 同一域名短时间申请太多次 | 等 1 小时再试，或先用测试环境 |

> 这三个条件同时满足后，面板申请就是点几下的事：站点 → HTTPS → 启用 → SSL 选项选「创建证书」→ Acme 账户（没有就新建，填个邮箱）→ 域名自动带出 → 验证方式选「文件验证」→ 提交。1Panel 会自己写验证文件、自己续期。
## 第 1 步：进 1Panel 的「网站」页

浏览器打开面板地址（形如 `http://1.2.3.4:20000/你的入口`），登录后：

1. 左侧竖排菜单点 **「网站」**（会展开二级菜单）；
2. 再点二级里的 **「网站」**。

![点左侧网站菜单](images/ui-01-sites.png)

进入后上方能看到 OpenResty 状态、以及 **「创建」** 按钮（图里 ①② 两处）。如果你之前没装 OpenResty，先去「应用商店」搜 OpenResty 装上再回来。

## 第 2 步：点「创建」，选「静态网站」

点页面上的 **「创建」** 按钮，右侧弹出抽屉。抽屉顶部有四个页签：

| 页签 | 用途 |
| --- | --- |
| 创建 | 建静态网站、反向代理等（**用这个**） |
| 一键部署 | 从已安装的应用一键生成站点 |
| 运行环境 | 建 PHP/Node 等运行环境 |
| 反向代理 | 纯反向代理 |

在 **「创建」** 页签下，点类型标签里的 **「静态网站」**（蓝色高亮那个）。

![选静态网站](images/ui-04-static.png)

## 第 3 步：填域名，点确认

抽屉里只需要填两处，其它保持默认：

| 字段 | 填什么 | 说明 |
| --- | --- | --- |
| **主域名** | `cd.example.com` | 就是第 1 步解析的域名，不要带 `http://` |
| **代号** | 自动跟着域名生成 | 它决定网站目录：`/www/sites/<代号>/index` |
| 监听 IPV6 | 不用勾 | 一般用不到 |
| 创建 FTP | 不用勾 | 上传我们直接用面板文件管理 |

填完点右下角 **「确认」**。

![填域名与代号](images/ui-05-filled.png)

创建成功后，列表里会多出一行你的域名，类型是「静态网站」，协议先显示 HTTP。

![列表里出现新站点](images/ui-06-created.png)

## 第 4 步：上传安装包和网页

在列表里找到你刚建的站点那一行，点「网站目录」列那个 **蓝色文件夹小图标**，直接跳到该站点的文件管理页面（路径是 `/www/sites/<代号>/index`）。

![点文件夹图标](images/ui-07-files.png)

在这个页面：

1. 点上方 **「上传」** 按钮；
2. 选择本地的三个文件，一起传上去：
   - `index.html`（下载页，内容见下方「附：下载页 HTML」）
   - `CrossDesk-1.7.8pe-Setup-x64.exe`
   - `CrossDesk-1.7.8pe-arm64.apk`
3. 传完看下列表，两个大文件各 17 MB / 28 MB 左右，大小对得上就成功。

> 第一次打开域名会看到 1Panel 默认的 `index.html`（707 字节），**用你的下载页覆盖它**。

## 第 5 步：申请 Let's Encrypt 证书并挂到站点

很多人卡在这里，因为**「申请证书」不在站点设置里，而在左侧「证书」页**。顺序是：先在「证书」页签一张证书，再回站点把这张证书挂上去。

### 5.1 在「证书」页申请

1. 左侧「网站」分组里点 **「证书」**（不是「网站」）；
2. 点上方 **「申请证书」** 按钮。

![证书页：点申请证书](images/cert-01-ssl.png)

弹出右侧表单，只有三处要动：

| 位置 | 填法 |
| --- | --- |
| ① 主域名 | `cd.example.com`（也可用右边「从网站中获取」直接选已建站点） |
| ② Acme 账户 | 第一次是空的，看下面 5.2 先建一个 |
| ③ 验证方式 | 选 **HTTP**（就是文件验证） |

![申请证书表单：主域名 / Acme 账户 / 验证方式](images/cert-02-apply.png)

验证方式一定要选 **HTTP**，选了才会走「放一个文件到网站根目录让 CA 来取」这条路，也才用得上第 0 步里放行的 80 端口。

![验证方式选 HTTP](images/cert-03-http.png)

> 选 HTTP 后，表单下方提示「HTTP 模式需要安装 OpenResty」和「HTTP 模式无法申请泛域名证书」。前者你已满足（面板就是 OpenResty）；后者表示 `*.example.com` 这种泛域名不能走 HTTP 模式，我们是单个域名 `cd.example.com`，不受影响。

### 5.2 第一次要先建 Acme 账户

Acme 账户就是你在证书机构那边的"账号"，用来申请和续期。没有的话：

1. 在同一页点上方 **「Acme 账户」**；
2. 点抽屉里的 **「创建」**；
3. 填邮箱（证书到期提醒用，随便一个你能收到的邮箱即可）；
4. 账号类型选 **Let's Encrypt**（想用 ZeroSSL 也行）；
5. 确认，回到证书页。

![Acme 账户：点创建](images/cert-04-acme.png)

建好后回到 5.1 的表单，把 **② Acme 账户** 选上刚建的那个，勾选「自动续签」，点右下角 **「确认」**。

等 10～60 秒，「证书」列表里会出现一行：域名 `cd.example.com`、申请方式 `HTTP`、状态 **已签发**。签发成功后 90 天自动续期，不用再管。

### 5.3 回到站点把证书挂上

1. 左侧「网站」→「网站」，点你的 **站点名**；
2. 左侧设置项里点 **「HTTPS」**；
3. 打开 **「启用 HTTPS」** 开关；
4. **SSL 选项** 选 **「选择已有证书」**（不是"创建证书"，这里没有那个选项）；
5. **Acme 账户** 选 5.2 建的那个；
6. **证书** 选 5.3 签发的 `cd.example.com`；
7. **HTTP 选项** 选「访问 HTTP 自动跳转到 HTTPS」；
8. 点保存。

![站点 HTTPS：选已有证书](images/ui-09-https-on.png)

保存后站点协议会从 `HTTP` 变成 `HTTPS`，列表里的「证书过期时间」也会显示出日期。
## 第 6 步：验证

浏览器直接打开 `https://cd.example.com/`，应该看到下载页；点两个按钮能开始下载。

再确认一下「下载」而不是在浏览器里直接打开：点 APK 按钮时，浏览器应弹出下载/保存提示。

## 以后换版本（纯 UI）

1. 重新编译，得到新的 `dist` 两个文件；
2. 回到第 4 步的文件管理页面，点 **「上传」** 覆盖同名文件；
3. 如果你改过文件名，顺手把 `index.html` 里的链接和 SHA256 也改掉；
4. 静态文件不需要重启，刷新页面即生效。

---

# 下半部分：命令版

适合：想批量上传、想在 FinalShell 终端一口气做完、或面板点不通时排查。

## 0. FinalShell 连服务器

1. FinalShell →「连接管理器」→ 新建 SSH 连接；
2. 主机 `1.2.3.4`，端口 `22`，用户名 `root`，认证方式选密码；
3. 双击连接，首次提示指纹时接受；
4. 连上后下方就是终端，上方左右两栏分别是本机/服务器文件树（可直接拖拽上传）。

## 1. 确认 OpenResty 容器名

```bash
docker ps --format '{{.Names}}' | grep -i openresty
```

容器名末尾是随机串（本机是 `1Panel-openresty-qNwE`），下面命令里请换成你查到的。

## 2. 建站点目录

```bash
SITE=/opt/1panel/apps/openresty/openresty/www/sites/cd.example.com
mkdir -p "$SITE/index" "$SITE/log" "$SITE/ssl"
chmod -R 755 "$SITE"
```

宿主机这个 `www` 目录被挂载到容器的 `/www`，所以面板里显示的路径是 `/www/sites/...`，两者是同一份文件。

## 3. 上传文件

三条路任选：

```bash
# A. FinalShell 文件树：右侧进到 $SITE/index，把两个包和 index.html 拖进去

# B. scp（本机执行，不是服务器）
scp CrossDesk-1.7.8pe-Setup-x64.exe root@1.2.3.4:$SITE/index/
scp CrossDesk-1.7.8pe-arm64.apk      root@1.2.3.4:$SITE/index/
scp index.html                       root@1.2.3.4:$SITE/index/

# C. 面板「文件」→ 上传
```

核对：

```bash
ls -lh "$SITE/index"
```

## 4. 写站点配置

文件：`/opt/1panel/apps/openresty/openresty/conf/conf.d/cd.example.com.conf`

> 如果你已经按上半部分用面板建过站点，面板会自己生成同名文件；**不要手写覆盖它**，而是把下面的 `location ~* \.(exe|apk|zip)$` 段合并进面板生成的配置里，或用面板「配置文件」页签编辑。

从零手写时的完整内容（先只跑 HTTP）：

```nginx
server {
    listen 80 ;
    server_name cd.example.com ;
    index index.html ;
    root /www/sites/cd.example.com/index ;
    access_log /www/sites/cd.example.com/log/access.log main ;
    error_log /www/sites/cd.example.com/log/error.log ;
    location ^~ /.well-known/acme-challenge {
        allow all ;
        root /usr/share/nginx/html ;
    }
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

## 5. 检查并重载

```bash
docker exec 1Panel-openresty-qNwE nginx -t
docker exec 1Panel-openresty-qNwE nginx -s reload
```

自测（带 Host 头，不依赖 DNS）：

```bash
curl -sI -H "Host: cd.example.com" http://127.0.0.1/ | head -3
curl -s -o /dev/null -w "%{http_code} %{size_download}\n" -H "Host: cd.example.com" \
  http://127.0.0.1/CrossDesk-1.7.8pe-Setup-x64.exe
```

## 6. 签发证书（命令路线）

```bash
cd /root/.acme.sh
./acme.sh --issue -d cd.example.com --webroot /opt/1panel/apps/openresty/openresty/root --server letsencrypt

SITE=/opt/1panel/apps/openresty/openresty/www/sites/cd.example.com
./acme.sh --install-cert -d cd.example.com --ecc \
  --key-file       "$SITE/ssl/privkey.pem" \
  --fullchain-file "$SITE/ssl/fullchain.pem" \
  --reloadcmd      "docker exec 1Panel-openresty-qNwE nginx -s reload"
```

然后把配置换成 80 跳 443 + 443 服务：

```nginx
server {
    listen 80 ;
    server_name cd.example.com ;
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

```bash
docker exec 1Panel-openresty-qNwE nginx -t
docker exec 1Panel-openresty-qNwE nginx -s reload
curl -skvo /dev/null --resolve cd.example.com:443:127.0.0.1 https://cd.example.com/ | tail -3
```

两个实际踩到的坑：

- `http2 on;` 这版 OpenResty 不支持，会报 `unknown directive "http2"`，必须写 `listen 443 ssl http2 ;`；
- 用 `curl -k https://127.0.0.1/` 测会握手失败，因为没带 SNI，要用 `--resolve 域名:443:127.0.0.1`。

## 7. 更新版本

```bash
# 覆盖上传后校验一致性
sha256sum "$SITE/index/"*.exe "$SITE/index/"*.apk
```

静态文件不需要 reload。

---

## 附：下载页 HTML

文件名：`index.html`，放在站点 `index/` 目录下。文件大小和 SHA256 记得改成你自己的。

```html
<!DOCTYPE html>
<html lang="zh-CN">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>CrossDesk PE 下载</title>
<style>
  body{font:16px/1.7 -apple-system,"Microsoft YaHei",sans-serif;margin:0;padding:32px 18px;background:#f6f8fc;color:#0f172a}
  .wrap{max-width:820px;margin:0 auto}
  h1{font-size:28px;margin:0 0 6px}
  .sub{color:#5a6a85;margin:0 0 22px}
  .card{background:#fff;border:1px solid #e2e8f0;border-radius:14px;padding:18px;margin-bottom:14px}
  .card h2{font-size:17px;margin:0 0 8px}
  .meta{color:#5a6a85;font-size:13px;margin:0 0 12px}
  a.btn{display:inline-block;background:#2f6fed;color:#fff;text-decoration:none;padding:12px 18px;border-radius:10px;font-weight:600}
  code{background:#eef2f7;border-radius:4px;padding:1px 5px}
</style>
</head>
<body>
<div class="wrap">
  <h1>CrossDesk PE 下载</h1>
  <p class="sub">版本 1.7.8pe · 自托管信令 <code>crossdesk.example.com:9099</code></p>

  <div class="card">
    <h2>Windows 客户端（安装包）</h2>
    <p class="meta">CrossDesk-1.7.8pe-Setup-x64.exe · 17.2 MB · 64 位</p>
    <a class="btn" href="./CrossDesk-1.7.8pe-Setup-x64.exe" download>下载 Windows 安装包</a>
  </div>

  <div class="card">
    <h2>Android 客户端（APK）</h2>
    <p class="meta">CrossDesk-1.7.8pe-arm64.apk · 28.4 MB · arm64 · Android 8.0+</p>
    <a class="btn" href="./CrossDesk-1.7.8pe-arm64.apk" download>下载 Android APK</a>
  </div>
</div>
</body>
</html>
```

## 常见问题

| 现象 | 原因与处理 |
| --- | --- |
| 打开域名看到 1Panel 默认页 | 站点 `index/` 里还是面板默认 `index.html`，用你的覆盖 |
| 返回 403 | 目录权限不对，`chmod -R 755 "$SITE"`；或 `root` 写了宿主机长路径 |
| 返回 404 | 文件名不一致，`ls "$SITE/index"` 对照 |
| 下载变成浏览器直接打开 | 缺 `Content-Disposition attachment`，检查 `location ~* \.(exe\|apk\|zip)$` |
| 申请证书失败 | 域名没解析到本机，或 80 端口没放通（云安全组 + 系统防火墙） |
| `unknown directive "http2"` | 改成 `listen 443 ssl http2 ;` |
| `curl` 测 HTTPS 握手失败 | 缺 SNI，用 `--resolve 域名:443:127.0.0.1` |
| 面板里看不到站点 | 手写的 `conf.d` 与面板数据库是两套；按上半部分用面板建一次即可 |
