# 04 下载站部署（FinalShell + 1Panel）

目标：把编译好的 Windows 安装包和 Android APK 放到网上，用一个域名直接下载，例如 `https://cd.example.com/`。

本文假设你已经按 [01 服务端安装](01-服务端安装-FinalShell.md) 装好了 1Panel 和 OpenResty，并且客户端也已经编出来了（[02 客户端编译](02-客户端编译.md)）。文中的域名统一写作 `cd.example.com`，服务器公网 IP 写作 `1.2.3.4`，执行时换成你自己的值。

## 1. 先做域名解析

在域名服务商后台加一条 A 记录：

| 主机记录 | 类型 | 值 | TTL |
| --- | --- | --- | --- |
| `cd` | A | `1.2.3.4`（你的服务器公网 IP） | 600 |

解析生效后再往下做，否则后面申请 HTTPS 证书会失败。在 FinalShell 的终端里确认一次：

```bash
ping -c 2 cd.example.com
```

解析没生效就先等着，或者把 TTL 调小重新加。

## 2. FinalShell 连服务器

1. 打开 FinalShell →「连接管理器」→ 新建 SSH 连接；
2. 主机填 `1.2.3.4`，端口 `22`，认证方式用户名密码，用户名 `root`；
3. 保存后双击连接，第一次会提示保存指纹，选接受；
4. 连上后左下角能看到这台机器的 CPU、内存、磁盘曲线，就说明通了。

后续的命令都在 FinalShell 下方的终端里执行，传文件用上方的文件树直接拖拽。

## 3. 在 1Panel 里确认 OpenResty

浏览器打开 `http://1.2.3.4:20000/<你的面板入口>`，登录 1Panel：

1. 左侧「应用商店」→「已安装」，确认有 **OpenResty**；
2. 没有就在「应用商店」搜 OpenResty → 安装；
3. 记住它的容器名，本机叫 `1Panel-openresty-qNwE`，后面重载要用，查一下：

```bash
docker ps --format '{{.Names}}' | grep -i openresty
```

> 容器名末尾是随机的，请用上面这条命令查出来，不要照抄。

## 4. 建站点目录

1Panel 的 OpenResty 把宿主机的 `/opt/1panel/apps/openresty/openresty/www` 挂成了容器里的 `/www`，所以网站文件放在宿主机这个目录下。

```bash
SITE=/opt/1panel/apps/openresty/openresty/www/sites/cd.example.com
mkdir -p "$SITE/index" "$SITE/log" "$SITE/ssl"
chmod -R 755 "$SITE"
ls -d "$SITE"/*
```

目录用途：

```
sites/cd.example.com/
├─ index/   ← 网页和两个安装包放这里
├─ log/     ← 访问日志、错误日志
└─ ssl/     ← HTTPS 证书
```

## 5. 上传安装包和网页

**方式 A：FinalShell 文件树（推荐，适合大文件）**

1. FinalShell 上方文件面板，左侧是本机、右侧是服务器；
2. 右侧进到 `/opt/1panel/apps/openresty/openresty/www/sites/cd.example.com/index/`；
3. 把 `dist` 里的两个文件直接拖进去：
   - `CrossDesk-1.7.8pe-Setup-x64.exe`
   - `CrossDesk-1.7.8pe-arm64.apk`
4. 再拖一个 `index.html` 进去（内容见下面第 6 节，本地先建好）。

**方式 B：1Panel 文件管理**

左侧「主机」→「文件」→ 进到同一路径 →「上传」，可以一次选多个文件。

传完核对大小，`exe` 约 17 MB、`apk` 约 28 MB：

```bash
ls -lh "$SITE/index"
```

**方式 C：命令行 scp（不想开图形界面时）**

```bash
scp CrossDesk-1.7.8pe-Setup-x64.exe root@1.2.3.4:$SITE/index/
scp CrossDesk-1.7.8pe-arm64.apk      root@1.2.3.4:$SITE/index/
scp index.html                       root@1.2.3.4:$SITE/index/
```

## 6. 写下载页 index.html

在本地新建 `index.html`，内容如下（文件名、大小、指纹换成你自己的）：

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

## 7. 写 OpenResty 站点配置

1Panel 的站点配置放在 `conf.d/`，一个域名一个文件。用 FinalShell 的文件面板进到

```
/opt/1panel/apps/openresty/openresty/conf/conf.d/
```

新建 `cd.example.com.conf`，内容（先只开 HTTP，HTTPS 在第 9 节再加）：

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

注意：容器里的站点根目录是 `/www/sites/...`，不是宿主机那个长路径。配置里写容器路径。

## 8. 检查并重载

```bash
docker exec 1Panel-openresty-qNwE nginx -t
```

看到 `syntax is ok` 和 `test is successful` 再重载：

```bash
docker exec 1Panel-openresty-qNwE nginx -s reload
```

本机自测（带 Host 头，不依赖 DNS）：

```bash
curl -sI -H "Host: cd.example.com" http://127.0.0.1/ | head -3
curl -s -o /dev/null -w "%{http_code} %{size_download}\n" -H "Host: cd.example.com" \
  http://127.0.0.1/CrossDesk-1.7.8pe-Setup-x64.exe
```

返回 `200` 和正确字节数就通了。浏览器打开 `http://cd.example.com/` 应该能看到下载页。

> 如果 1Panel 里之前没有这个站点的记录，面板「网站」列表可能看不到它。这不影响访问；想让它出现在面板里，就在面板「网站 → 创建网站」用同一个域名建一次，然后把本文的 `conf.d` 内容覆盖到面板生成的文件里。

## 9. 配 HTTPS（两条路，选一条）

### 路线 A：1Panel 面板申请（点几下，推荐新手）

1. 面板左侧「网站」→「创建网站」→ 域名填 `cd.example.com`，其它默认，提交；
2. 点进该站点 →「HTTPS」→「启用 HTTPS」→「申请证书」；
3. 选 Let's Encrypt，验证方式选「文件验证」，提交；
4. 成功后把第 7 节的 `conf.d` 配置覆盖回该站点（面板会自动在配置里加证书路径）。

### 路线 B：命令行 acme.sh（本文实测用的，可复制）

服务器上已装 acme.sh（`/root/.acme.sh/acme.sh`）。签发：

```bash
cd /root/.acme.sh
./acme.sh --issue -d cd.example.com --webroot /opt/1panel/apps/openresty/openresty/root --server letsencrypt
```

装到站点目录并让 OpenResty 自动重载：

```bash
SITE=/opt/1panel/apps/openresty/openresty/www/sites/cd.example.com
./acme.sh --install-cert -d cd.example.com --ecc \
  --key-file       "$SITE/ssl/privkey.pem" \
  --fullchain-file "$SITE/ssl/fullchain.pem" \
  --reloadcmd      "docker exec 1Panel-openresty-qNwE nginx -s reload"
```

然后把站点配置改成 80 跳 443 + 443 提供服务：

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

再检查、重载、验证：

```bash
docker exec 1Panel-openresty-qNwE nginx -t
docker exec 1Panel-openresty-qNwE nginx -s reload
curl -skvo /dev/null --resolve cd.example.com:443:127.0.0.1 https://cd.example.com/ | tail -5
```

> `http2 on;` 这种写法在这版 OpenResty 不支持，必须写成 `listen 443 ssl http2 ;`，否则 `nginx -t` 报 `unknown directive "http2"`。
> 用 `curl -k https://127.0.0.1/` 测会握手失败，因为没带 SNI；要用 `--resolve 域名:443:127.0.0.1` 的方式测。

## 10. 以后换版本怎么更新

1. 重新编译得到新的 `dist` 两个文件；
2. 用 FinalShell 覆盖上传到 `sites/cd.example.com/index/`（同名覆盖即可）；
3. 顺手更新 `index.html` 里的文件名、大小、SHA256；
4. 不需要重载 OpenResty——静态文件直接生效；
5. 校验一下：

```bash
sha256sum "$SITE/index/"*.exe "$SITE/index/"*.apk
```

## 11. 常见问题

| 现象 | 原因与处理 |
| --- | --- |
| 打开域名显示 1Panel 默认页 | `conf.d` 里没有这个域名的配置，或 `server_name` 拼错；`nginx -t` 后重载 |
| 访问返回 403 | 目录权限不对，`chmod -R 755` 站点目录；或 `root` 路径写成了宿主机长路径 |
| 访问返回 404 | 文件名不一致；用 `ls "$SITE/index"` 对照 |
| 下载变成在浏览器里打开 | 缺 `Content-Disposition attachment`，检查 `location ~* \.(exe\|apk\|zip)$` 段 |
| 申请证书失败 | DNS 没生效，或 80 端口没放通；先在云控制台安全组放通 80/443 |
| `unknown directive "http2"` | 改用 `listen 443 ssl http2 ;` |
| `curl` 测 HTTPS 握手失败 | 缺 SNI，用 `--resolve 域名:443:127.0.0.1` |
| 面板里看不到这个站点 | 面板的站点记录与手写 `conf.d` 是两套；按第 8 节说明在面板补建一次 |

## 目录速查

```
宿主机
├─ /opt/1panel/apps/openresty/openresty/conf/conf.d/cd.example.com.conf   ← 站点配置
└─ /opt/1panel/apps/openresty/openresty/www/sites/cd.example.com/
   ├─ index/{index.html, *.exe, *.apk}   ← 网页与安装包
   ├─ log/                               ← 日志
   └─ ssl/{fullchain.pem, privkey.pem}   ← 证书

容器内对应路径
├─ /usr/local/openresty/nginx/conf/conf.d/
└─ /www/sites/cd.example.com/...
```
