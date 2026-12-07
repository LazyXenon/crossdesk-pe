#!/usr/bin/env bash
# 在「能联网、装了 Docker」的 Linux 机器上运行，产出可拷进内网的 服务端离线包-完整.zip
# 用法：bash 打包离线包.sh [server 源码目录] [输出 zip 路径]
set -euo pipefail

HERE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
PROJECT="$(dirname -- "$HERE")"
SERVER="${1:-$PROJECT/源码/server}"
OUT="${2:-$HERE/服务端离线包-完整.zip}"

command -v docker >/dev/null || { echo '需要 Docker：先在本机安装并启动。' >&2; exit 1; }
docker compose version >/dev/null 2>&1 || { echo '需要 docker compose 插件。' >&2; exit 1; }
[ -f "$SERVER/compose.yaml" ] || { echo "找不到 $SERVER/compose.yaml" >&2; exit 1; }

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

echo '[1/4] 构建服务端镜像'
cp -a "$SERVER" "$WORK/server"
cd "$WORK/server"
[ -f .env ] || cp .env.example .env
docker compose build

echo '[2/4] 拉取依赖镜像'
docker compose pull --ignore-buildable || docker compose pull

echo '[3/4] 导出镜像'
# 从 .env 解析镜像名，避免写死版本
get_env() { awk -F= -v key="$1" '$1==key {print substr($0, index($0,"=")+1)}' .env | tail -1; }
SERVER_IMAGE="$(get_env CROSSDESK_IMAGE)"; SERVER_IMAGE="${SERVER_IMAGE:-crossdesk/crossdesk-server:latest}"
COTURN_IMAGE="$(get_env COTURN_IMAGE)";  COTURN_IMAGE="${COTURN_IMAGE:-coturn/coturn:4.17.2-r0-debian}"
mkdir -p "$WORK/images"
docker save -o "$WORK/images/crossdesk-server.tar" "$SERVER_IMAGE"
docker save -o "$WORK/images/coturn.tar" "$COTURN_IMAGE"
printf '%s\n' "$SERVER_IMAGE" > "$WORK/images/crossdesk-server.image"
printf '%s\n' "$COTURN_IMAGE" > "$WORK/images/coturn.image"

echo '[4/4] 打成 zip'
cp "$HERE/离线安装.sh" "$HERE/README.md" "$WORK/"
command -v zip >/dev/null || { echo '需要 zip 命令：apt install -y zip' >&2; exit 1; }
( cd "$WORK" && zip -q -r -9 "$OUT" . )
echo "完成：$OUT"
du -h "$OUT"
