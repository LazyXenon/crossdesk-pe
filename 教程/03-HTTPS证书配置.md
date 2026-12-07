# 03 HTTPS 证书配置（线性实操版）

这一篇只做一件事：**让站点从 `http://` 变成浏览器地址栏带小锁的 `https://`，并且长期不用管**。

按顺序做，每一步只用得到前面已经做完的东西。文中域名写作 `cd.example.com`，服务器 IP 写作 `1.2.3.4`，截图里的站点名和账号已隐去。

> 前提：站点已经建好，`http://cd.example.com` 能打开。站点怎么建不在这篇范围。

---

## 先回答一个常见误解：「没有到期日期」不是「永久有效」

面板「网站」列表有个「证书过期时间」列：

- 显示 `2027-03-07` 这类日期 → **证书正常，有到期时间**；
- 显示 `1-01-01`（红色）→ **没有可用证书，或面板读不到证书信息**，它只是占位值。

**不存在"永久有效"的证书。** 让浏览器信任的证书都由 CA 签发，都有到期时间。目前唯一免费且被所有设备信任的是 Let's Encrypt，有效期 **90 天**。

所以"长期不用管"的正确做法不是找一张无限期的证书，而是：**90 天到期前自动续期**。续期配好后，证书会一直有效，你永远不用手动处理——效果上等于"长期"。

这篇的流程就是把这条链路配通：申请（90 天）→ 挂到站点 → 自动续期。

---

## 第 1 步：三条前提自检

在服务器上执行：

```bash
# ① 域名是否指向本机
dig +short cd.example.com

# ② 80 / 443 是否在听
ss -lntp | grep -E ':80 |:443 '

# ③ 容器名（后面重载要用）
docker ps --format '{{.Names}}' | grep -i openresty
```

| 检查 | 期望 | 不满足怎么办 |
| --- | --- | --- |
| ① | 返回你的公网 IP | 去域名商加 A 记录（主机记录只写 `cd`，TTL 600）；Cloudflare 要把橙云改灰云（仅 DNS） |
| ② | `openresty` 占着 `0.0.0.0:80`、`0.0.0.0:443` | 面板「网站」页确认 OpenResty「已启动」 |
| ③ | 形如 `1Panel-openresty-qNwE` | 记下来，替换本文所有命令里的容器名 |

再在**你自己的电脑上**确认 80 端口通（证书验证走 http，不通就签不下来）：

```bash
curl -I http://cd.example.com/
```

`200 / 301 / 403` 都算通；`Connection timed out` 就是云平台安全组或系统防火墙没放行 80。

---

## 第 2 步：在面板「证书」页申请一张

申请入口**不在站点设置里**，在左侧「证书」页。

1. 左侧「网站」分组 → 点 **「证书」**；
2. 点 **「申请证书」**（下图 ①）。

![证书页：点申请证书](images/https-01-cert-list.png)

表单里只动三处：

| 字段 | 填什么 |
| --- | --- |
| 主域名 | `cd.example.com`（也可用右侧「从网站中获取」直接选站点） |
| Acme 账户 | 第一次是空的，先建（见下） |
| 验证方式 | 选 **HTTP** |

选 HTTP 后会出现两行提示：

- 「HTTP 模式需要安装 OpenResty」——面板本身就装了，满足；
- 「HTTP 模式无法申请泛域名证书」——`*.example.com` 不行，我们是单域名，不受影响。

### 2.1 第一次先建 Acme 账户

1. 还在「证书」页，点上方 **「Acme 账户」**；
2. 点 **「创建」**；
3. 填邮箱（证书到期提醒用，填你能收到信的）；
4. 账号类型选 **Let's Encrypt**；
5. 确认，回到证书页。

### 2.2 提交并确认签发成功

回到申请表单：Acme 账户选刚建的，勾上「自动续签」，点 **「确认」**。等 10～60 秒。

证书列表里出现一行，看四个关键信息（就是上图那行）：

| 列 | 期望值 |
| --- | --- |
| 申请方式 | `HTTP` |
| Acme 账号 | 你刚填的邮箱 |
| 状态 | **正常**（绿色） |
| 过期时间 | 90 天后的日期 |

**这一步做完**：证书已经签发好了，但站点还没用它。

---

## 第 3 步：把证书挂到站点

1. 左侧「网站」→「网站」，点你的**站点名**；
2. 左侧设置项点 **「HTTPS」**；
3. 打开 **「启用 HTTPS」** 开关（下图 ①）。

![站点 HTTPS：打开开关](images/https-02-enable.png)

4. 下方「证书设置」里：
   - **HTTP 选项**：选「访问 HTTP 自动跳转到 HTTPS」；
   - **HSTS**：勾上；
   - **SSL 选项**：选 **「选择已有证书」**（下图 ①，这里没有"创建证书"这个选项）；
   - **Acme 账户**：选第 2 步建的那个；
   - **证书**：选第 2 步签发的那张（下图 ②）；
5. 点保存。

![证书设置：选账户和证书](images/https-03-cert-select.png)

> 如果「证书」下拉是空的，说明 **Acme 账户** 还没选。先选账户，证书列表才会出来——面板是按账户过滤证书的。

**这一步做完**：面板已经往站点配置里写入了 HTTPS 段。

---

## 第 4 步：检查配置（这一步不能省）

### 4.1 先看有没有冲突

```bash
docker exec 1Panel-openresty-qNwE nginx -t 2>&1 | grep -E "conflicting|successful"
```

- 只有 `test is successful` → 跳到 4.3 验证；
- 出现 `conflicting server name "cd.example.com" on 0.0.0.0:443, ignored` → 继续 4.2。

这个警告的意思是：**同一个域名有两个监听 443 的 server 块**。面板会追加一个块，如果你之前手写过这个站点，两者就撞了。撞了之后常见后果是浏览器无限重定向、打不开。

### 4.2 把配置改成「两块结构」

打开站点 → 顶部 **「配置文件」** 页签（下图 ①）→ 全选删掉，粘贴下面这段 → 点 **「保存并重载」**（下图 ②）。

![配置文件页签与保存并重载](images/https-04-config.png)

```nginx
server {
    listen 80 ;
    server_name cd.example.com ;
    # 证书续期要访问这个路径，必须放在跳转之前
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

三条硬规则：

1. **一个域名只能有一个监听 443 的 server 块**；
2. **跳转只能写在 `listen 80` 的块里**，不能写进 443 的块（否则 443 自己跳 443，浏览器无限转圈）；
3. 路径写**容器内**的 `/www/sites/...`，不是宿主机那串长路径。

### 4.3 再检查一次

```bash
docker exec 1Panel-openresty-qNwE nginx -t
```

必须是 `syntax is ok` + `test is successful`，**且没有 conflicting 警告**。然后：

```bash
docker exec 1Panel-openresty-qNwE nginx -s reload
```

如果用的是「配置文件」页签的「保存并重载」，这两条它会自动做。

---

## 第 5 步：验证

```bash
# ① 本机带 SNI 访问 443
curl -skvo /dev/null --resolve cd.example.com:443:127.0.0.1 https://cd.example.com/ 2>&1 | grep "^< HTTP"

# ② 从公网（在你电脑上）
curl -I https://cd.example.com/
curl -I http://cd.example.com/

# ③ 证书是谁签的、什么时候到期
openssl x509 -in /www/sites/cd.example.com/ssl/fullchain.pem -noout -subject -issuer -dates
```

实测通过的输出长这样：

```
< HTTP/2 200
https://cd.example.com/  → 200
http://cd.example.com/   → 301

subject=CN = cd.example.com
issuer=C = US, O = Let's Encrypt, CN = YE1
notAfter=Mar  7 15:05:30 2027 GMT
```

`issuer` 是 Let's Encrypt、`notAfter` 是 90 天后 → 全部正常。

浏览器再确认：地址栏有小锁、点锁能看到 Let's Encrypt、`http://` 会自动跳到 `https://`。

---

## 第 6 步：确认自动续期（"永久"靠这一步）

证书 90 天到期，靠续期续命。两条来源，看你用哪条：

**面板签的（本文第 2 步）**：证书列表那条记录勾了「自动续签」，面板会自己在到期前 30 天续。想验一次，在列表该行点「申请」旁边的手动续签即可。

**命令行签的**：

```bash
crontab -l | grep acme          # 有 --cron 记录
/root/.acme.sh/acme.sh --list   # 看 NextRenew 时间
```

续期成功后会自动重载 OpenResty（`--reloadcmd` 里配的），站点不需要你动。

---

## 第 7 步：换域名 / 迁服务器

1. 新域名加 A 记录，`dig +short 新域名` 确认返回新 IP；
2. 按第 1 步确认 80/443 通；
3. 按第 2 步用新域名再申请一张；
4. 把第 4 步配置里的 `server_name` 和两行 `ssl_certificate` 路径换成新域名；
5. `nginx -t` → `nginx -s reload` → 按第 5 步验证。

---

## 常见问题

| 现象 | 原因 | 处理 |
| --- | --- | --- |
| 证书过期时间显示 `1-01-01` | 该站没有证书，或面板读不到 | 按第 2 步签一张，再按第 3 步挂上，就会变成真实日期 |
| 浏览器一直转圈 / `ERR_TOO_MANY_REDIRECTS` | 两个 443 块，或 443 块里有 `return 301` | 回第 4 步：`nginx -t` 看 conflicting，改成两块结构 |
| `unknown directive "http2"` | 这版 OpenResty 不认 `http2 on;` | 写 `listen 443 ssl http2 ;` |
| `curl -k https://127.0.0.1` 握手失败 | 没带 SNI，nginx 用了默认站点证书 | 用 `--resolve cd.example.com:443:127.0.0.1` 测 |
| 证书下拉是空的 | 没先选 Acme 账户 | 先选账户再选证书 |
| 申请报 `DNS problem: NXDOMAIN` | 域名没解析 | 回第 1 步 |
| 申请报 `Timeout during connect` | 80 没放通 | 云安全组 + 系统防火墙 |
| 申请报 `Invalid response ... 404` | 站点 `root` 错，或 `.well-known` 被 301 掉 | 检查 80 块里 acme 的 `location` 在 `return 301` 之前 |
| 申请报 `unauthorized` | Cloudflare 橙云没关，或 WAF 拦 | 改灰云（仅 DNS） |
| 续期后证书还是旧的 | `--reloadcmd` 没生效 / 容器名写错 | 手动 `docker exec 真容器名 nginx -s reload` |

## 回滚

改配置前先备份：

```bash
F=/opt/1panel/apps/openresty/openresty/conf/conf.d/cd.example.com.conf
cp "$F" "$F.bak-$(date +%m%d%H%M)"
```

出问题时把备份覆盖回去，再 `nginx -t && nginx -s reload`。证书文件同理，`ssl/` 里的 `fullchain.pem`、`privkey.pem` 各留一份 `.bak`。
