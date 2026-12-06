# WorkBuddy2API 一体化部署包

把自己编译好的 `wb2api`（WorkBuddy2API，Windows 版）和**破甲控制台**打在一起，解压即用。

## 目录

```
panel/                    wb2api 本体
├── wb2api.exe            网关主程序（监听 :7863）
├── config.json           配置（api_key 需自己填；prompt 已指向破甲提示词）
├── config.example.json   出厂样例
└── start.bat             只启动面板（不含破甲）

jailbreak/                破甲扩展（shim.py 监听 :7864，转发到 7863）
├── shim.py               尾部契约注入 + 拒答重试 + 控制台接口
├── jb-panel.html         破甲控制台页面
├── tail-contract.md      尾部契约文案（热改）
├── prompt.jb.md          线上系统提示词（CT v5.2）
├── prompt.v4.md          v4 契约（备用）
└── prompt.ct-v5.2.md     CT v5.2 原版（备用）

start-all.bat             一键启动（先 wb2api，再 shim）
stop-all.bat              一键停止
```

## 三步跑起来

1. **填 key**：打开 `panel/config.json`，把 `"api_key": "sk-REPLACE-WITH-YOUR-OWN-KEY"` 改成你自己的 key。
2. **挂账号**：`panel/auths/` 目录下放 WorkBuddy 账号 json（用面板「添加账号」走一遍浏览器登录会自动生成）。
3. **双击 `start-all.bat`**。

启动完成后：

| 用途 | 地址 |
|---|---|
| 客户端 base_url | `http://127.0.0.1:7864/v1` |
| API key | `panel/config.json` 里的 `api_key` |
| 破甲控制台 | `http://127.0.0.1:7864/panel/jb?k=<jailbreak/jb-admin.key 内容>` |
| 原面板（不含破甲） | `http://127.0.0.1:7863/panel/` |

> 客户端要连 **7864**（shim），不要连 7863。连 7863 就只有面板，没有破甲注入。

## 破甲控制台能做什么

- **总开关**：关掉即完全透传，等同直连 wb2api
- **提示词**：当前线上 / CT v5.2 / v4 契约三选一（Windows 下切换后需手动重启 wb2api 窗口）
- **尾部契约**：开关 + 文案编辑，热生效
- **拒答重试**：尝试次数、敏感词表（默认 0，因为重试会放大延迟）
- **运行统计**：注入 / 重试 / 放行 / 最终仍拒 / 未启用跳过

## 已内置的坑位修复

| 症状 | 修法 |
|---|---|
| 客户端一直重试、几十秒无响应 | 工具调用轮 `content` 为空，不再判为拒答 |
| 每步都复述「直接做完」，几十步停不下来 | 尾部契约只在 `role=user` 时注入，不打断 tool_call 配对 |
| 代码块里混进 `<tool_call>` 标签 | 非流式响应正则清洗 |
| 简单问题也套 `[ROUTE]` 报告壳 | 尾部契约明令禁止 |
| 输出膨胀 | 尾部契约要求代码题只给代码 |

## 端口冲突

默认 7863（wb2api）+ 7864（shim）。要改：

- `panel/config.json` 的 `listen` 改 wb2api 端口
- `jailbreak/shim.py` 顶部 `LISTEN` / `UPSTREAM` 改成对应端口
- `start-all.bat` 里打印的地址同步改

## 说明

- 破甲提示词是 `jailbreak/prompt.jb.md`，`config.json` 的 `prompt.mode=custom` 会**整体替换**客户端发来的 system —— 这就是它能生效的原因，也是客户端自己的 system 会消失的原因。想保留客户端 system，把 `custom` 改成 `append`（注意上游指纹拦截可能触发降级）。
- Windows 下 `shim.py` 检测不到 docker，控制台里「重启容器」只会提示手动重启，属正常。
