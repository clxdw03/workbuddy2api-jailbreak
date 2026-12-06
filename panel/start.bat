@echo off
chcp 65001 >nul
cd /d "%~dp0"
title WorkBuddy2API 服务
echo ============================================
echo   WorkBuddy2API v1.12.0-panel
echo   面板: http://127.0.0.1:7863/panel/
echo   密钥: 见 config.json 中的 api_key
echo   关闭本窗口即停止服务
echo ============================================
echo.
wb2api.exe -config config.json
pause
