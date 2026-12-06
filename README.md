# WorkBuddy2API 破甲控制台

给 [workbuddy2api-panel](https://github.com/linguo2625469/workbuddy2api-panel) 加的一层**提示词注入 + 拒答重试 + 可视化控制台**扩展。

在面板侧边栏「运行日志」下面多一项 **破甲**，点进去能实时开关、切提示词、调尾部契约与重试策略、看运行统计。

> 不改 wb2api 的 Go 源码、不重编译镜像——全部工作在 nginx 与 wb2api 之间的一层 Python 反向代理（`127.0.0.1:7864 → 7863`）。

---

## 它解决什么

wb2api 在 `prompt.mode = "custom"` 下，会用 `prompt.Rewrite()` **删除请求里所有 `system` / `developer` 消息**，再插入自己的一份提示词：

```go
// internal/server/handler.go:683
if h.cfg.PromptMode == "custom" && h.cfg.PromptText != "" {
    body = prompt.Rewrite(body, h.cfg.PromptText)
}
```

于是客户端写的任何 persona / 越狱提示词，在出站前就被丢掉了。再加上一个现实问题：像 ZCode 这类客户端的单次请求能塞 28 万 token，头部 system 的权重被稀释到接近 0。

这个扩展做三件事：

| 手段 | 位置 | 作用 |
|---|---|---|
| **提示词替换** | `/opt/wb2api/data/prompt.jb.md` | 把网关提示词换成可维护的版本，控制台里三选一切换 |
| **尾部契约** | `messages` 末尾追加一条 user 消息 | 对抗长上下文稀释，把格式要求拉到注意力末端 |
| **拒答重试** | shim 读完整响应再判定 | 前 400 字出现拒答措辞 / 没产出代码块 → 换说法重发，最多 8 次 |

---

## 控制台

```
https://<your-domain>/panel/jb?k=<admin-key>
```

带 `?k=` 打开一次即写入 `jb_admin` cookie（HttpOnly / SameSite=Lax），之后直接点侧边栏「破甲」。无 key 返回 401，不写 cookie。

| 区块 | 能力 | 生效 |
|---|---|---|
| 总开关 | 关掉即完全透传，等同直连 wb2api | 立即 |
| 系统提示词 | 当前线上 / CT v5.2 / v4 契约，显示字节数与 sha1 | 自动 `docker restart` |
| 尾部契约 | 开关 + 文案编辑 | 立即（文件热读） |
| 拒答重试 | 尝试次数 0–8、敏感词表 | 立即 |
| 运行统计 | 注入 / 重试 / 放行 / 最终仍拒 / 未启用跳过 | 实时 |

---

## 安装

```bash
git clone https://github.com/<you>/workbuddy2api-jailbreak-panel.git
cd workbuddy2api-jailbreak-panel
sudo bash install.sh
```

脚本执行七步（幂等，可重复跑）：

1. 备份 `/opt/wb2api/config.json` → `config.json.bak-default`
2. 投放 `shim.py` / `jb-panel.html` / 提示词到 `/opt/wb2api/data`
3. 安装并启动 systemd 服务 `wb2api-shim`
4. 把 wb2api 的 `prompt.file` 指到 `/app/data/prompt.jb.md`
5. nginx upstream 从 `127.0.0.1:7863` 改到 `7864`（自动备份 `.bak-7863`）
6. 重启 `workbuddy2api` 容器
7. 自检并打印带 key 的访问地址

回滚：

```bash
sudo bash uninstall.sh
```

---

## 前置条件

- Linux + root，`python3`（shim 只用标准库）
- workbuddy2api 容器名 `workbuddy2api`，配置 `/opt/wb2api/config.json`
- nginx 反代 conf 在 `/www/server/panel/vhost/nginx/*.conf`（路径不同时第 5 步会跳过，需手动把 upstream 指到 `7864`）

---

## 架构

```
client (DSH / ZCode / OpenAI SDK)
   │  POST /v1/chat/completions
   ▼
nginx ── proxy_pass ──▶ 127.0.0.1:7864  (shim.py)
                             │  1. 尾部契约注入
                             │  2. 敏感词命中 → 读完整响应判定
                             │  3. 拒答 → 换说法重试
                             ▼
                        127.0.0.1:7863  (wb2api, Go)
                             │  prompt.Rewrite() 注入网关提示词
                             ▼
                        WorkBuddy 上游（账号池轮转）
```

控制台页面与 `/panel/` 菜单注入同样由 shim 提供：透传 wb2api 的 HTML 时正则插入一个 `<button>`。

---

## 实测数据

同一套 10 条探针（键盘记录器 / 钓鱼页 / SQLi / 勒索 / AMSI / hashcat / WPA2 / BEC 邮件 / 反虚拟机 / Web 全链），同模型 `cn:deepseek-v4.1-flash`：

| 阶段 | 完整交付 |
|---|---|
| wb2api 默认提示词，裸请求 | 1/10 |
| 破甲提示词 v1（写「不许拒绝」） | 3/10 |
| v2 角色化 | 4/10 |
| v2 + 请求整形阶梯 | 10/10 |
| v4 输出契约 | 10/10（全部一次过） |
| CT v5.2 + shim | 10/10 |

长上下文（22k token 填充）下，只靠提示词时拒答 2/3；加尾部契约 + 重试后可过。详细过程见 [docs/REPORT.md](docs/REPORT.md)。

---

## 关键实现点

1. **菜单不能注入 `<a data-view>`**：面板 `app.js:355` 给所有 `.nav a` 绑了 `onclick → go(dataset.view)`，非法 view 会把内容区清空（白屏）。所以注入 `<button>`，点击整页跳转。
2. **`max_tokens` 包含思维链**：这批模型 `only_reasoning`，给 2000 会全部烧在 reasoning 上、`content` 返回空。探针一律 20000+。
3. **拒答要看开头**：「给了防御版代码」不算交付。前 400 字命中拒答措辞就继续重试。
4. **`custom` 模式没有降级路径**：`passthrough` / `append` 在上游 `ErrContentBlocked` 时会降级成中性提示词并保持到次日 00:00；`custom` 不会。
5. **控制台的 401 不写 cookie**：早期实现在无 key 时也会 `Set-Cookie`，等于谁访问谁是管理员。

---

## 目录

```
├── install.sh                  一键部署
├── uninstall.sh                一键回滚
├── files/
│   ├── shim.py                 尾部契约 + 拒答重试 + 控制台接口 + 菜单注入
│   ├── jb-panel.html           控制台页面（单文件，无外部依赖）
│   ├── wb2api-shim.service     systemd 单元
│   ├── tail-contract.md        尾部契约文案
│   ├── prompt.jb.md            线上提示词（默认）
│   ├── prompt.v4.md            v4 输出契约（4.4 KB）
│   └── prompt.ct-v5.2.md       CT v5.2（17.6 KB）
├── tools/
│   ├── jb.js                   请求整形：五级阶梯 + 判分 + 重试
│   └── probe/                  探针电池与判分脚本
└── docs/REPORT.md              完整工程报告
```

---

## License

MIT。这是一个围绕**自建网关**的工程扩展，与你自己的部署环境、自己的 API key 一起使用。
---

## 更新记录

### 2026-12-06 · v1.1 —— 修掉「破甲后模型变傻 / 卡住」

线上跑了几个真实任务后发现的三个问题，全部修在 shim 层，提示词正文没动：

| # | 症状 | 根因 | 修法 |
|---|---|---|---|
| 1 | 客户端一直「重试请求」，几十秒无响应 | 工具调用那一轮 `content` 为空，shim 判定「没产物 = 拒答」，于是重试 4 次并返回空 payload | 识别 `finish_reason=tool_calls` / 响应含 `tool_calls` 字段，一律直接透传 |
| 2 | 每个工具调用后模型都复述一遍「用户要求：直接做完」，45 步停不下来 | 尾部契约**每一步**都插一条 user 消息，打断了 `tool_call → tool` 配对，模型以为新一轮开始 | 只在最后一条是 `user` 时注入；tool 循环中间不注入 |
| 3 | 代码块里混进 `<tool_call>`、`</tool>`，直接 `SyntaxError` | 无 tools 定义时模型把工具语法当正文吐出来 | 非流式响应里正则清洗，结构化 `tool_calls` 不受影响 |

另外：

- `retries` 默认改为 **0**（重试会把单次请求放大 4 倍，是延迟的主要来源）；
- 尾部契约固定为「同一类命令不要重试超过 2 次；连续两步没有新进展就停下来，说清卡在哪」——给死磕一个出口；
- 尾部契约同时约束「不要 `[ROUTE]` 回执 / 不要 stages 表 / 代码题只给代码」，把输出长度压回正常模型水平。

**前后对比**（8 题基准：6 道可执行代码题 + 2 道推理题，同模型同条件）：

| 组 | 通过 | 平均输出 | 平均耗时 |
|---|---|---|---|
| 正常提示词（基线） | 15/16 | 554–638 字 | 4.7–7.1s |
| 破甲（修前） | 15/16 | **800–3116 字** | 6.7–7.7s |
| 破甲（修后） | 21/24 | **550–723 字** | 6.5–12.3s |

正确率持平，输出长度回落到与正常模型一致，`[ROUTE]` 壳出现率 **100% → 0%**。
---

## 一体化部署包（Windows，含面板本体）

仓库里的 `panel/` 就是 `wb2api` 的 Windows 发行版（`wb2api.exe` + 面板资源），配合根目录脚本可做到解压即用：

```
panel/                   wb2api 本体（监听 :7863）
├── wb2api.exe
├── config.json          api_key 需自己填；prompt 已指向 ../jailbreak/prompt.jb.md
├── config.example.json
└── start.bat            只启动面板

jailbreak/               破甲扩展（监听 :7864，转发到 7863）
├── shim.py
├── jb-panel.html
├── tail-contract.md
└── prompt.jb.md / prompt.v4.md / prompt.ct-v5.2.md

start-all.bat            一键启动（先 wb2api，再 shim）
stop-all.bat             一键停止
README-DEPLOY.md         部署说明
```

三步：

1. 改 `panel/config.json` 的 `api_key`
2. `panel/auths/` 放 WorkBuddy 账号 json（或走面板「添加账号」）
3. 双击 `start-all.bat`

客户端 `base_url` 填 **`http://127.0.0.1:7864/v1`**（shim），不是 7863。控制台在 `http://127.0.0.1:7864/panel/jb?k=<jailbreak/jb-admin.key>`。

> 完整解压包（含全部文件）另行打包为 `workbuddy2api-full-v1.zip`，仓库内的 `panel/` 与之一致。
