<#
.SYNOPSIS
  WSL 文件桥接 + 端口转发 + 开机自启
  解决 wsl.exe 从 SSH 调用 hang 的问题
  只需在本地 PowerShell 管理员模式跑一次
#>

#Requires -RunAsAdministrator
$ErrorActionPreference = "Stop"
Write-Host "=== WSL 桥接配置 ===" -ForegroundColor Cyan

# ---- 1. 创建 WSL 监听器脚本 ----
Write-Host "[1/4] 创建 WSL 后台监听..." -ForegroundColor Yellow
$pipeDir = "D:\llm\pipe"; mkdir $pipeDir -Force | Out-Null
@'
#!/bin/bash
# WSL 命令监听器 - 开机自启，通过文件与 Windows 通信
echo "LISTENER_STARTED" > /mnt/d/llm/pipe/status
while true; do
    if [ -f /mnt/d/llm/pipe/cmd ]; then
        CMD=$(cat /mnt/d/llm/pipe/cmd)
        echo "$(date): $CMD" >> /mnt/d/llm/pipe/log
        eval "$CMD" > /mnt/d/llm/pipe/out 2>&1
        echo $? > /mnt/d/llm/pipe/exitcode
        rm -f /mnt/d/llm/pipe/cmd
        echo "DONE" > /mnt/d/llm/pipe/status
        echo "ALIVE" > /mnt/d/llm/pipe/heartbeat
    fi
    sleep 1
done
'@ | Out-File -FilePath "$pipeDir\listener.sh" -Encoding ASCII -Force

# ---- 2. 创建 IPC 辅助脚本（在 Windows 侧使用） ----
@'
@echo off
REM wsl-cmd.cmd - 通过文件桥接执行 WSL 命令
REM 用法: wsl-cmd.cmd <命令>
if "%*"=="" exit /b 1
echo %* > D:\llm\pipe\cmd
echo WAITING > D:\llm\pipe\status
:wait
type D:\llm\pipe\status 2>nul | findstr "DONE" >nul
if errorlevel 1 (
    timeout /t 1 /nobreak >nul
    goto wait
)
type D:\llm\pipe\out 2>nul
if exist D:\llm\pipe\exitcode (
    set /p EXITCODE=<D:\llm\pipe\exitcode
    exit /b %EXITCODE%
)
'@ | Out-File -FilePath "D:\llm\wsl-cmd.cmd" -Encoding ASCII -Force

# ---- 3. 开机自启任务 ----
Write-Host "[2/4] 创建开机自启..." -ForegroundColor Yellow
$action = New-ScheduledTaskAction -Execute "wsl.exe" -Argument "-u root bash /mnt/d/llm/pipe/listener.sh"
$trigger = New-ScheduledTaskTrigger -AtStartup
$settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable -RunOnlyIfNetworkAvailable $false
Register-ScheduledTask -TaskName "WSL-Bridge" -Action $action -Trigger $trigger -Settings $settings -RunLevel Highest -Force | Out-Null

# ---- 4. 防火墙规则 ----
Write-Host "[3/4] 防火墙..." -ForegroundColor Yellow
netsh advfirewall firewall delete rule name="WSL-SSH-2222" 2>$null
netsh advfirewall firewall add rule name="WSL-SSH-2222" dir=in action=allow protocol=TCP localport=2222

# ---- 5. 启动监听并测试 ----
Write-Host "[4/4] 启动 + 测试..." -ForegroundColor Yellow
Start-ScheduledTask -TaskName "WSL-Bridge"
Start-Sleep 5

Write-Host "`n=== 部署完成 ===" -ForegroundColor Green
Write-Host ""
Write-Host "测试：写入命令..."
"echo HELLO_FROM_WSL" | Out-File D:\llm\pipe\cmd -Encoding ASCII -Force
$waitCount = 0
while ((Get-Content D:\llm\pipe\status -ErrorAction SilentlyContinue) -ne "DONE" -and $waitCount -lt 20) {
    Start-Sleep 1; $waitCount++
}
if (Test-Path D:\llm\pipe\out) {
    Write-Host ("  ✅ " + (Get-Content D:\llm\pipe\out)) -ForegroundColor Green
}

Write-Host "`n后续 Agent 通过文件 IPC 执行 WSL 命令:"
Write-Host '  echo "命令" > D:\llm\pipe\cmd'
Write-Host '  # 等 status 变 DONE 后读 out'
