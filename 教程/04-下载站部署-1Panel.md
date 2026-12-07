# 04 下载站部署（FinalShell + 1Panel）

目标：把编好的 Windows 安装包和 Android APK 放到网上，用域名直接下载，例如 `https://cd.example.com/`。

本文分两部分：

- **上半部分：纯面板操作**，全程点鼠标，不需要记命令，每步都圈了要点的按钮；
- **下半部分：命令版**，适合批量更新、排查问题，或面板操作不灵时对照。

> 文中的域名统一写作 `cd.example.com`，服务器公网 IP 写作 `1.2.3.4`，执行时换成你自己的值。截图里的站点名已隐去，只保留示例域名。

---

# 上半部分：纯 UI 版（跟着点就行）

## 准备：域名先解析到服务器

去域名服务商后台加一条 A 记录：

| 主机记录 | 类型 | 值 | TTL |
| --- | --- | --- | --- |
| `cd` | A | `1.2.3.4`（你的服务器公网 IP） | 600 |

解析生效（一般几分钟）后再做下面的步骤，否则第 6 步申请证书会失败。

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

## 第 5 步：给站点开 HTTPS

1. 回到「网站」列表，点你要配置的 **站点名**（不是文件夹图标），进入站点详情；
2. 左侧一列设置项里点 **「HTTPS」**；
3. 把 **「启用 HTTPS」** 开关打开；
4. 下方「证书设置」里：
   - **SSL 选项**：选「创建证书」（让面板直接申请）或「选择已有证书」（你已经有证书文件时）；
   - **HTTP 选项**：选「访问 HTTP 自动跳转到 HTTPS」；
   - **HSTS**：可以勾上；
5. 点页面底部的保存。

![HTTPS 开关与证书设置](images/ui-09-https-on.png)

> 用面板申请 Let's Encrypt 证书时，域名必须已经解析到本机，且 80 端口放开；否则会申请失败。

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
