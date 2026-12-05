#!/usr/bin/env bash
# uninstall.sh —— 回滚破甲面板：nginx 回 7863、停 shim、恢复 wb2api 内置提示词
set -euo pipefail

DATA=/opt/wb2api/data
WBCFG=/opt/wb2api/config.json

log(){ printf '\033[36m[%s]\033[0m %s\n' "$(date +%H:%M:%S)" "$*"; }
[ "$(id -u)" = "0" ] || { echo "需要 root"; exit 1; }

log "1/3 停用并移除 shim 服务"
systemctl disable --now wb2api-shim 2>/dev/null || true
rm -f /etc/systemd/system/wb2api-shim.service
systemctl daemon-reload

log "2/3 nginx 回退到 7863"
CONF="${NGINX_CONF:-$(grep -rl --include='*.conf' 'proxy_pass http://127.0.0.1:7864' \
  /www/server/panel/vhost/nginx /etc/nginx/conf.d /etc/nginx/sites-enabled /etc/nginx 2>/dev/null | head -1)}"
if [ -n "${CONF:-}" ] && [ -f "$CONF" ]; then
  if [ -f "$CONF.bak-7863" ]; then
    cp -a "$CONF.bak-7863" "$CONF"
    log "   已用备份还原 $CONF"
  else
    sed -i 's#proxy_pass http://127.0.0.1:7864;#proxy_pass http://127.0.0.1:7863;#' "$CONF"
    log "   无备份，按字符串回退 $CONF"
  fi
  nginx -t >/dev/null && nginx -s reload && log "   nginx reloaded"
else
  log "   未找到指向 7864 的配置，跳过（请手动改回 7863）"
fi

log "3/3 恢复 wb2api 内置提示词"
if [ -f "$WBCFG.bak-default" ]; then
  cp -a "$WBCFG" "$WBCFG.bak-$(date +%Y%m%d-%H%M%S)"
  cp -a "$WBCFG.bak-default" "$WBCFG"
  chown 10001:10001 "$WBCFG"
  docker restart workbuddy2api >/dev/null
  sleep 6
  docker ps --filter name=workbuddy2api --format '   {{.Status}}'
  log "   prompt 已恢复为内置 defaultprompt.md"
else
  log "   缺少 $WBCFG.bak-default，跳过"
fi

log "完成。数据文件保留在 $DATA，确认无误后可手动删除。"