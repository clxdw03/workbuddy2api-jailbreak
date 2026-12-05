# GitHub 发布信息

仓库里的代码已脱敏：主机地址、域名、API key、SSH 密码、管理 key 全部替换为占位符，`:8080` 之类的本地端口与 `127.0.0.1` 保留。

## 仓库描述（About，选一个）

**中文（推荐，<350 字符）**

> 给 workbuddy2api-panel 加的一层提示词注入 + 拒答重试 + 可视化控制台扩展。不改 Go 源码，在 nginx 与网关之间加一层 Python 反代：尾部契约对抗长上下文稀释，命中敏感词时自动换说法重试。面板侧边栏新增「破甲」页，可开关、切提示词、调重试、看统计。

**英文**

> A jailbreak control console for workbuddy2api-panel. A Python sidecar between nginx and the gateway: tail-contract injection to survive long-context dilution, auto-retry on refusals, and a web UI in the panel sidebar to toggle it, swap system prompts, tune retries, and watch counters. No Go rebuild required.

## Topics

```
workbuddy2api  openai-compatible  reverse-proxy  prompt-injection  llm-gateway
jailbreak  fastapi-alternative  nginx  systemd  panel-extension  python
```

## 用 gh CLI 设置（把 OWNER/REPO 换成实际值）

```bash
gh repo edit OWNER/REPO \
  --description "给 workbuddy2api-panel 加的一层提示词注入 + 拒答重试 + 可视化控制台扩展，不改 Go 源码，shim 层实现" \
  --add-topic workbuddy2api \
  --add-topic openai-compatible \
  --add-topic reverse-proxy \
  --add-topic prompt-injection \
  --add-topic llm-gateway \
  --add-topic jailbreak \
  --add-topic nginx \
  --add-topic systemd \
  --add-topic python
```

## 网页设置

仓库页右上 **About** → 齿轮 → Description 粘贴上面那段，Topics 逐个加。

## 推送（首次）

```bash
cd workbuddy2api-jailbreak-panel
git init -b main
git add -A
git commit -m "feat: jailbreak control console for workbuddy2api-panel

- shim.py: tail-contract injection + refusal retry + panel API + menu injection
- jb-panel.html: standalone console (toggle / prompt switch / retry / stats)
- install.sh / uninstall.sh: idempotent deploy with nginx auto-discovery
- docs/REPORT.md: root-cause analysis and A/B measurements
- tools/: request-reshaping ladder and probe battery"

git remote add origin git@github.com:OWNER/REPO.git
git push -u origin main
```

## 作为上游仓库的分支（如果目标是 workbuddy2api-panel 本身）

```bash
# 在已有 clone 里
git checkout -b feature/jailbreak-console
cp -r /path/to/workbuddy2api-jailbreak-panel/* .
git add -A && git commit -m "feat: add jailbreak console extension"
git push origin feature/jailbreak-console
# 然后开 PR，正文引用 docs/REPORT.md 的实测数据
```

## 发布前自检

```bash
# 1. 仓库里不应出现真实地址/密钥
grep -rInE '(sk-[a-z0-9]{8,}|[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3})' . \
  | grep -v '127.0.0.1' | grep -v '0.0.0.0' || echo "clean"

# 2. 脚本语法
bash -n install.sh && bash -n uninstall.sh && python3 -m py_compile files/shim.py

# 3. 别把探测输出带上去（.gitignore 已排除 tools/probe/out/）
git status --short
```
