#!/usr/bin/env bash
# 在「不能联网」的服务器上运行：导入镜像（如果包里有）、准备目录、按 .env 启动。
# 用法：sudo bash 离线安装.sh [--up]
set -euo pipefail

HERE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
START=0
[ "${1:-}" = "--up" ] && START=1

[ "$(id -u)" = 0 ] || { echo '请用 root 运行（sudo bash 离线安装.sh）。' >&2; exit 1; }
command -v docker >/dev/null || { echo '本机没有 Docker，先按教程第 3 节离线安装 Docker。' >&2; exit 1; }

IMG="$HERE/images"
img_ok=0
if [ -d "$IMG" ] && compgen -G "$IMG/*.tar" >/dev/null; then img_ok=1; fi

if [ "$img_ok" = 1 ]; then
    echo '[1/3] 导入镜像'
    for t in "$IMG"/*.tar; do
        echo "  docker load <- $(basename "$t")"
        docker load -i "$t" >/dev/null
    done
    for f in "$IMG"/*.image; do
        [ -f "$f" ] || continue
        docker image inspect "$(cat "$f")" >/dev/null 2>&1 || { echo "镜像导入失败：$(cat "$f")" >&2; exit 1; }
    done
else
    echo '[1/3] 这个包里没有镜像（仓库里的 zip 只含源码）'
    echo '      二选一：'
    echo '      A. 在能联网、有 Docker 的机器上运行 打包离线包.sh，把生成的 服务端离线包-完整.zip 拷进来重装；'
    echo '      B. 本机已有 ubuntu:22.04 与 coturn 镜像时，直接执行 docker compose build 补齐。'
fi

echo '[2/3] 准备配置'
cd "$HERE/server"
if [ ! -f .env ]; then
    cp .env.example .env
    echo '  已从 .env.example 生成 .env'
fi
for d in data logs; do mkdir -p "$d"; done
echo '  请编辑 server/.env：至少填 EXTERNAL_IP（公网 IP）、INTERNAL_IP（内网网卡地址）、'
echo '  COTURN_AUTH_SECRET 与 COTURN_STATELESS_NONCE_SECRET（各用 openssl rand -hex 32 生成一次）。'

if [ "$START" = 1 ]; then
    echo '[3/3] 启动'
    docker compose up -d
    docker compose ps
else
    echo '[3/3] 已就绪。确认 server/.env 填好后执行：'
    echo "  cd $HERE/server && docker compose up -d && docker compose ps"
fi
