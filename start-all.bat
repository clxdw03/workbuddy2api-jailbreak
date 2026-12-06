@echo off
chcp 65001 >nul
cd /d "%~dp0"
title WorkBuddy2API + 破甲控制台

set JB_DATA=%~dp0jailbreak
set JB_WBCONFIG=%~dp0panel\config.json
set JB_NO_DOCKER=1

echo ============================================
echo   WorkBuddy2API 一体化部署包
echo     网关   : http://127.0.0.1:7863   (wb2api.exe)
echo     破甲入口: http://127.0.0.1:7864   (shim)
echo     控制台  : http://127.0.0.1:7864/panel/jb?k=KEY
echo ============================================
echo.

where python >nul 2>nul
if errorlevel 1 (
  echo [错误] 没找到 python，请先安装 Python 3.8+ 并勾选 Add to PATH
  pause
  exit /b 1
)

if not exist "%JB_DATA%\jb-admin.key" (
  python -c "import secrets,pathlib;pathlib.Path(r'%JB_DATA%\jb-admin.key').write_text(secrets.token_hex(16))"
  echo [init] 已生成破甲控制台管理 key
)

echo [1/2] 启动网关 wb2api.exe ...
start "WorkBuddy2API" cmd /c "cd /d %~dp0panel && wb2api.exe -config config.json"
timeout /t 3 >nul

echo [2/2] 启动破甲 shim ...
start "JB-Shim" cmd /c "python %~dp0jailbreak\shim.py"

timeout /t 3 >nul
for /f %%i in (%JB_DATA%\jb-admin.key) do set JBKEY=%%i
echo.
echo 全部启动完成。
echo   客户端 base_url : http://127.0.0.1:7864/v1
echo   API key         : 见 panel\config.json 的 api_key
echo   破甲控制台      : http://127.0.0.1:7864/panel/jb?k=%JBKEY%
echo.
echo 关闭这两个黑窗口即停止服务。
pause
