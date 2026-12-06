@echo off
chcp 65001 >nul
title 停止服务
echo 正在停止 wb2api.exe 与 shim.py ...
taskkill /f /im wb2api.exe >nul 2>nul
for /f "tokens=2" %%i in ('tasklist /fi "imagename eq python.exe" /fo list ^| find "PID:"') do (
  wmic process where "ProcessId=%%i" get CommandLine 2>nul | find "shim.py" >nul && taskkill /f /pid %%i >nul
)
echo 已停止。
timeout /t 2 >nul
