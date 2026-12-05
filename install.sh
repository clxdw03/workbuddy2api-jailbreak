#!/usr/bin/env bash
# install.sh —— 一键部署「破甲面板」到本机 wb2api
# 用法（在服务器上，root）：bash install.sh
# 环境变量：NGINX_CONF（可选，指定反代配置文件）、SHIM_PORT（默认 7864）
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DATA=/opt/wb2api/data
UNIT=/etc/systemd/system/wb2api-shim.service
WBCFG=/opt/wb2api/config.json
SHIM_PORT="${SHIM_PORT:-7864}"

log(){ printf '\033[36m[%s]\033[0m %s\n' "$(date +%H:%M:%S)" "$*"; }
die(){ printf '\033[31m[fail]\033[0m %s\n' "$*"; exit 1; }

[ "$(id -u)" = "0" ] || die "需要 root"
command -v python3 >/dev/null || die "缺少 python3"
docker ps --format '{{.Names}}' | grep -qx workbuddy2api || die "找不到容器 workbuddy2api"
[ -f "$WBCFG" ] || die "找不到 $WBCFG"

find_nginx_conf() {
  if [ -n "${NGINX_CONF:-}" ] && [ -f "${NGINX_CONF}" ]; then echo "$NGINX_CONF"; return; fi
  grep -rl --include='*.conf' 'proxy_pass http://127.0.0.1:7863' \
    /www/server/panel/vhost/nginx /etc/nginx/conf.d /etc/nginx/sites-enabled /etc/nginx 2>/dev/null | head -1
}
NGINX_CONF="$(find_nginx_conf || true)"

log "1/7 备份 wb2api 配置"
[ -f "$WBCFG.bak-default" ] || cp -a "$WBCFG" "$WBCFG.bak-default"

log "2/7 投放文件到 $DATA"
install -m 640 -o 10001 -g 10001 "$HERE/files/shim.py"        "$DATA/shim.py"
install -m 644 "$HERE/files/jb-panel.html"                    "$DATA/jb-panel.html"
install -m 640 "$HERE/files/tail-contract.md"                 "$DATA/tail-contract.md"
install -m 640 -o 10001 -g 10001 "$HERE/files/prompt.v4.md"   "$DATA/prompt.v4.md"
install -m 640 -o 10001 -g 10001 "$HERE/files/prompt.ct-v5.2.md" "$DATA/prompt.ct-v5.2.md"

# 线上提示词已存在就保留（避免重装把控制台里切换过的版本冲掉）
if [ -f "$DATA/prompt.jb.md" ]; then
  log "   已存在 prompt.jb.md（$(stat -c%s "$DATA/prompt.jb.md") B），保留不动"
else
  install -m 640 -o 10001 -g 10001 "$HERE/files/prompt.jb.md" "$DATA/prompt.jb.md"
  log "   安装默认提示词"
fi

if [ ! -f "$DATA/jb-admin.key" ]; then
  head -c 32 /dev/urandom | od -An -tx1 | tr -d ' \n' > "$DATA/jb-admin.key"
  chmod 600 "$DATA/jb-admin.key"
  log "   已生成管理 key"
fi
KEY=$(cat "$DATA/jb-admin.key")

log "3/7 安装 systemd 服务"
sed "s#/opt/wb2api/data/shim.py#$DATA/shim.py#" "$HERE/files/wb2api-shim.service" > "$UNIT"
systemctl daemon-reload
systemctl enable --now wb2api-shim >/dev/null
systemctl restart wb2api-shim
sleep 3
systemctl is-active --quiet wb2api-shim || { journalctl -u wb2api-shim -n 30 --no-pager; die "shim 未起来"; }
for i in 1 2 3 4 5; do ss -lntp | grep -q ":$SHIM_PORT" && break || sleep 1; done
ss -lntp | grep -q ":$SHIM_PORT" || die "$SHIM_PORT 未监听"

log "4/7 让 wb2api 使用破甲提示词"
python3 - "$WBCFG" <<'PY'
import json, sys
p = sys.argv[1]
c = json.load(open(p, encoding='utf-8'))
c['prompt'] = {'mode': 'custom', 'file': '/app/data/prompt.jb.md'}
json.dump(c, open(p, 'w', encoding='utf-8'), ensure_ascii=False, indent=2)
open(p, 'a').write('\n')
print('   prompt =', json.dumps(c['prompt'], ensure_ascii=False))
PY
chown 10001:10001 "$WBCFG"

log "5/7 nginx 指向 shim（7863 → $SHIM_PORT）"
if [ -n "$NGINX_CONF" ] && [ -f "$NGINX_CONF" ]; then
  [ -f "$NGINX_CONF.bak-7863" ] || cp -a "$NGINX_CONF" "$NGINX_CONF.bak-7863"
  sed -i "s#proxy_pass http://127.0.0.1:7863;#proxy_pass http://127.0.0.1:$SHIM_PORT;#" "$NGINX_CONF"
  nginx -t >/dev/null && nginx -s reload
  log "   $NGINX_CONF 已改并 reload"
else
  log "   未找到反代到 7863 的 nginx 配置，请手动把 upstream 指到 127.0.0.1:$SHIM_PORT"
fi

log "6/7 重启 wb2api 容器"
docker restart workbuddy2api >/dev/null
sleep 7
docker ps --filter name=workbuddy2api --format '   {{.Status}}'

log "7/7 自检"
python3 - "$KEY" "$SHIM_PORT" <<'PY'
import json, sys, urllib.request
key, port = sys.argv[1], sys.argv[2]
def get(path, cookie=None):
    r = urllib.request.Request("http://127.0.0.1:%s%s" % (port, path))
    if cookie:
        r.add_header("Cookie", "jb_admin=" + cookie)
    with urllib.request.urlopen(r, timeout=60) as x:
        return x.status, x.read().decode("utf-8", "replace")
st, html = get("/panel/")
print("   /panel/ 菜单注入:", "破甲" in html and "panel/jb" in html)
st, page = get("/panel/jb?k=" + key)
print("   /panel/jb 页面:", st, len(page), "bytes")
st, js = get("/panel/jb/api/state", key)
s = json.loads(js)
print("   state: enabled=%s retries=%s container=%s prompt=%sB" %
      (s["enabled"], s["retries"], s["container"], s["prompts"]["custom"]["bytes"]))
PY

cat <<EOF

部署完成。

  控制台： https://<你的域名>/panel/jb?k=$KEY
  （打开一次写入 cookie，之后点侧边栏「破甲」即可）

  管理 key：$DATA/jb-admin.key
  配置：    $DATA/jb-config.json
  日志：    journalctl -u wb2api-shim -f  或  tail -f $DATA/shim.log
  回滚：    bash uninstall.sh
EOF