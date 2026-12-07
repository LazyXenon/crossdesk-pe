# 04 下载站部署（FinalShell + 1Panel）

目标：把自己编的 Windows 安装包和 Android APK 放到网上，用域名直接下载，例如 `https://cd.example.com/`。

**按顺序做，每一步只用到前面已经做完的东西，不用往回翻。**

| 顺序 | 这一步做什么 | 做完的标志 |
| --- | --- | --- |
| 第 1 步 | 域名解析到服务器 | `dig +short cd.example.com` 返回你的公网 IP |
| 第 2 步 | 放行 80 / 443 | 浏览器打开 `http://cd.example.com` 有反应（不是超时） |
| 第 3 步 | 面板建站点 | 「网站」列表出现你的域名 |
| 第 4 步 | 上传网页和安装包 | 文件管理里能看到 3 个文件、大小对得上 |
| 第 5 步 | 申请证书并挂到站点 | 站点协议变成 HTTPS，证书过期时间有日期 |
| 第 6 步 | 验证下载 | `https://cd.example.com` 能打开并下载 |
| 第 7 步 | 以后换版本 | 覆盖上传即生效 |

> 文中域名一律写作 `cd.example.com`，服务器公网 IP 写作 `1.2.3.4`。截图里的站点名已隐去，只保留示例域名，照着自己填即可。

---

## 第 1 步：把域名解析到服务器

打开你买域名那家的控制台（腾讯云 DNSPod / 阿里云云解析 / Cloudflare 都行），进「解析」页，点「添加记录」：

| 字段 | 填法 | 例子 |
| --- | --- | --- |
| 主机记录 | 子域名前缀，**只写前缀** | `cd` |
| 记录类型 | `A` | `A` |
| 记录值 | 服务器**公网 IP** | `1.2.3.4` |
| 线路 | 默认 | 默认 |
| TTL | 600（秒），越小生效越快 | `600` |

两个常见错：

- 主机记录写 `cd`，**不要**写整条 `cd.example.com`，否则会变成 `cd.example.com.example.com`；
- Cloudflare 用户要把那条记录的**橙云点成灰云（仅 DNS）**，否则请求先到 Cloudflare，后面申请证书会报 `unauthorized`。

验证（在服务器上执行）：

```bash
dig +short cd.example.com
```

返回你的服务器公网 IP 就对了。返回空或别的 IP，就是还没生效或填错，继续等（TTL 600 最多等 10 分钟）。

## 第 2 步：放行 80 和 443

证书申请和网站访问都要用到这两个端口，而且**两层防火墙都要放行**。

**第一层：云平台（安全组 / 防火墙）**，新服务器默认只开 22：

- **腾讯云轻量应用服务器**：控制台 →「轻量应用服务器」→ 点这台实例 → 上方「防火墙」→「添加规则」→ 应用类型选 `HTTP (80)` → 确定；再重复一次选 `HTTPS (443)`；
- **腾讯云 CVM**：实例 →「安全组」→ 编辑规则 → 入站规则 → 添加 `TCP:80`、`TCP:443`，来源 `0.0.0.0/0`；
- **阿里云 ECS**：安全组 → 配置规则 → 入方向 → 手动添加 `80/80`、`443/443`，授权对象 `0.0.0.0/0`。

**第二层：系统防火墙**（在服务器里执行）：

```bash
# Ubuntu / Debian
ufw status
# 显示 inactive 就是没拦；显示 active 就放行：
ufw allow 80/tcp && ufw allow 443/tcp

# CentOS / Rocky
firewall-cmd --permanent --add-service=http
firewall-cmd --permanent --add-service=https
firewall-cmd --reload
```

再确认有程序在听这两个端口：

```bash
ss -lntp | grep -E ':80 |:443 '
```

正常会看到 `openresty` 占着 `0.0.0.0:80` 和 `0.0.0.0:443`。

**验证这一层通没通**（在你自己电脑上，不是服务器上）：

```bash
curl -I http://cd.example.com
```

| 返回 | 说明 |
| --- | --- |
| `200` / `301` / `403` | 端口通了，可以继续 |
| `Connection timed out` | 80 没放行，回上面两层检查 |
| `Could not resolve host` | 域名还没解析好，回第 1 步 |

这时打开会是 1Panel 的默认页或 404，正常，站点还没建。

## 第 3 步：在面板建一个静态站点

浏览器打开面板地址（形如 `http://1.2.3.4:20000/你的入口`），登录后：

1. 左侧竖排菜单点 **「网站」**（会展开二级菜单）；
2. 再点二级里的 **「网站」**。

![点左侧网站菜单](images/ui-01-sites.png)

3. 点页面上的 **「创建」** 按钮，右侧弹出抽屉；
4. 页签选 **「创建」**（不是「一键部署」）；
5. 类型标签里点 **「静态网站」**。

![选静态网站](images/ui-04-static.png)

6. 填写：

| 字段 | 填什么 |
| --- | --- |
| 主域名 | `cd.example.com`（不要带 `http://`） |
| 代号 | 自动跟着域名生成，它决定网站目录 `/www/sites/<代号>/index` |
| 监听 IPV6 / 创建 FTP | 都不用勾 |

7. 点右下角 **「确认」**。

![填域名与代号](images/ui-05-filled.png)

列表里会多出一行你的域名，类型「静态网站」，协议先显示 HTTP。

![列表里出现新站点](images/ui-06-created.png)

**这一步做完**：站点有了，目录也有了，里面是面板给的默认 `index.html`。

## 第 4 步：上传下载页和两个安装包

在列表里找到你的站点，点「网站目录」列那个**蓝色文件夹小图标**，进入该站点的文件管理（路径 `/www/sites/<代号>/index`）。

![点文件夹图标](images/ui-07-files.png)

1. 点上方 **「上传」**；
2. 一次选好这 3 个文件一起传：

| 文件 | 说明 |
| --- | --- |
| `CrossDesk-1.7.8pe-Setup-x64.exe` | Windows 安装包，约 17 MB |
| `CrossDesk-1.7.8pe-arm64.apk` | Android 包，约 28 MB |
| `index.html` | 下载页，代码见下面，先在本机建好 |

3. 传完看列表大小对不对；同名文件会被覆盖，这是后面换版本的方式。

### 下载页 index.html（复制即可用）

大小和 SHA256 换成你自己的（Windows 上 `Get-FileHash 文件 -Algorithm SHA256` 可以算）。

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

**这一步做完**：`http://cd.example.com` 已经能看到下载页、能点下载了，只是还没有 HTTPS。

## 第 5 步：申请 Let's Encrypt 证书并挂到站点

申请证书的入口**不在站点设置里**，而在左侧「证书」页。顺序是：先签一张证书，再回站点挂上去。

### 5.1 在「证书」页申请

1. 左侧「网站」分组里点 **「证书」**；
2. 点上方 **「申请证书」**。

![证书页：点申请证书](images/cert-01-ssl.png)

表单里只动三处：

| 位置 | 填法 |
| --- | --- |
| ① 主域名 | `cd.example.com`（也可用右边「从网站中获取」直接选） |
| ② Acme 账户 | 第一次是空的，先看 5.2 |
| ③ 验证方式 | 选 **HTTP** |

![申请证书表单](images/cert-02-apply.png)

![验证方式选 HTTP](images/cert-03-http.png)

> 选 HTTP 后表单会提示两句话：
> - 「HTTP 模式需要安装 OpenResty」——面板本身就装了，已满足；
> - 「HTTP 模式无法申请泛域名证书」——`*.example.com` 这种不行，我们是单域名 `cd.example.com`，不受影响。

### 5.2 第一次要先建 Acme 账户

Acme 账户就是你在证书机构那边的账号，用来申请和续期。

1. 还在「证书」页，点上方 **「Acme 账户」**；
2. 点抽屉里的 **「创建」**；
3. 填邮箱（到期提醒用，随便一个能收到的）；
4. 账号类型选 **Let's Encrypt**；
5. 确认后回到证书页。

![Acme 账户：点创建](images/cert-04-acme.png)

回到 5.1 的表单：**② Acme 账户** 选刚建的，勾上「自动续签」，点 **「确认」**。

等 10～60 秒，证书列表里出现一行 `cd.example.com`、申请方式 `HTTP`、状态**已签发**。90 天自动续期，以后不用管。

### 5.3 回到站点把证书挂上

1. 左侧「网站」→「网站」，点你的**站点名**；
2. 左侧设置项里点 **「HTTPS」**；
3. 打开 **「启用 HTTPS」** 开关；
4. **SSL 选项** 选 **「选择已有证书」**（这里没有"创建证书"这个选项）；
5. **Acme 账户** 选 5.2 建的；
6. **证书** 选 5.3 签发的 `cd.example.com`；
7. **HTTP 选项** 选「访问 HTTP 自动跳转到 HTTPS」；
8. 保存。

![站点 HTTPS：选已有证书](images/ui-09-https-on.png)

保存后站点协议从 `HTTP` 变成 `HTTPS`，「证书过期时间」列会显示日期。

### 5.4 保存后打不开、一直转圈怎么办（很重要）

面板开 HTTPS 时会**自动往 `conf.d` 里追加一段 server 块**。如果之前手写过这个站点的配置，就会出现两份 `server_name` 相同、都监听 443 的块，`nginx -t` 会提示：

```
nginx: [warn] conflicting server name "cd.example.com" on 0.0.0.0:443, ignored
```

更麻烦的是它会生成这样的块：同一个块里同时 `listen 80` 和 `listen 443`，并且有一条 `location / { return 301 https://$host$request_uri; }`。结果 **443 的请求也被 301 到 443，浏览器无限重定向**，表现就是打不开、一直转圈。

判断方法：

```bash
docker exec 1Panel-openresty-qNwE nginx -t 2>&1 | grep conflicting
```

有输出就是这个问题。

修法（任选其一）：

- **A. 从面板改**：站点详情 →「配置文件」，把内容替换成「命令版第 6 节」那份单块配置（80 跳转 + 443 服务，只有一个 443 块）；
- **B. 从终端改**：直接覆盖 `/opt/1panel/apps/openresty/openresty/conf/conf.d/cd.example.com.conf`，然后

```bash
docker exec 1Panel-openresty-qNwE nginx -t
docker exec 1Panel-openresty-qNwE nginx -s reload
curl -skvo /dev/null --resolve cd.example.com:443:127.0.0.1 https://cd.example.com/ | head -3
```

看到 `HTTP/2 200` 就恢复了。

> 一句话记法：**一个域名只能有一个监听 443 的 server 块**；块里不要写"把 / 无条件 301 到 https"，跳转只放在 `listen 80` 的那个块里。

## 第 6 步：验证

浏览器打开 `https://cd.example.com/`：

- 能看到下载页；
- 点两个按钮能开始下载，浏览器弹出保存提示（而不是把 exe 当网页打开）；
- 地址栏有小锁，点开能看到证书签发者是 Let's Encrypt。

命令行再确认一次（在自己电脑上）：

```bash
curl -I https://cd.example.com/            # 200
curl -I https://cd.example.com/CrossDesk-1.7.8pe-arm64.apk   # 200，且带 Content-Disposition: attachment
```

## 第 7 步：以后换版本

1. 重新编译，拿到新的两个文件；
2. 回到第 4 步的文件管理页，点 **「上传」** 覆盖同名文件；
3. 文件名变了的话，顺便改 `index.html` 里的链接和 SHA256；
4. 静态文件不用重启、不用重载，刷新页面就生效。

---

## 常见问题

| 现象 | 原因与处理 |
| --- | --- |
| 打开域名是 1Panel 默认页 | 站点 `index/` 里还是面板默认 `index.html`，用你的覆盖（第 4 步） |
| 返回 403 | 目录权限不对：`chmod -R 755 /opt/1panel/apps/openresty/openresty/www/sites/<代号>` |
| 返回 404 | 文件名不一致，在文件管理里对照一下 |
| 下载变成浏览器里直接打开 | 缺 `Content-Disposition: attachment`，见下方命令版第 4 节的 `location` 段 |
| 申请证书报 `DNS problem: NXDOMAIN` | 域名没解析到本机，回第 1 步 |
| 报 `Timeout during connect` | 80 没放通，回第 2 步检查两层防火墙 |
| 报 `Invalid response ... 404` | 站点 `root` 指错，或这个域名没绑到当前站点 |
| 报 `unauthorized` / `403` | Cloudflare 橙云没关，或 WAF 拦了 |
| 报 `too many certificates already issued` | 同域名短时间申请太多，等 1 小时 |
| 面板里看不到手写的站点 | 手写 `conf.d` 与面板数据库是两套，按第 3 步用面板建一次即可 |

---

# 附：命令版（可选）

只用在你需要批量上传、想在 FinalShell 终端一次做完、或面板点不通要排查的时候。**已经按上面做完的，这部分可以跳过。**

## 1. FinalShell 连服务器

1. 「连接管理器」→ 新建 SSH 连接；
2. 主机 `1.2.3.4`，端口 `22`，用户名 `root`，认证方式密码；
3. 双击连接，首次提示指纹时接受；
4. 连上后下方是终端，上方左右两栏是本机/服务器文件树，可直接拖拽上传。

## 2. 确认 OpenResty 容器名

```bash
docker ps --format '{{.Names}}' | grep -i openresty
```

容器名末尾是随机串，下面命令里换成你查到的。

## 3. 建站点目录并上传

```bash
SITE=/opt/1panel/apps/openresty/openresty/www/sites/cd.example.com
mkdir -p "$SITE/index" "$SITE/log" "$SITE/ssl"
chmod -R 755 "$SITE"

# 本机执行 scp
scp CrossDesk-1.7.8pe-Setup-x64.exe root@1.2.3.4:$SITE/index/
scp CrossDesk-1.7.8pe-arm64.apk      root@1.2.3.4:$SITE/index/
scp index.html                       root@1.2.3.4:$SITE/index/
```

宿主机这个 `www` 目录挂载到容器的 `/www`，所以配置里写 `/www/sites/...`。

## 4. 写站点配置

文件：`/opt/1panel/apps/openresty/openresty/conf/conf.d/cd.example.com.conf`

> 已经用面板建过站点的，面板会自己生成同名文件，**不要手写覆盖**；把下面对应的 `location` 段合并进面板生成的配置，或用面板站点详情里的「配置文件」页签编辑。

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

curl -sI -H "Host: cd.example.com" http://127.0.0.1/ | head -3
curl -s -o /dev/null -w "%{http_code} %{size_download}\n" -H "Host: cd.example.com" \
  http://127.0.0.1/CrossDesk-1.7.8pe-Setup-x64.exe
```

## 6. 命令行签证书（替代第 5 步）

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
- `curl -k https://127.0.0.1/` 会握手失败（没带 SNI），要用 `--resolve 域名:443:127.0.0.1`。

## 7. 校验上传结果

```bash
sha256sum "$SITE/index/"*.exe "$SITE/index/"*.apk
```
