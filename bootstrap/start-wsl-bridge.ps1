<#
.SYNOPSIS
  创建 WSL 桥接服务（文件 IPC 模式）
  让 SSH 会话可以通过文件读写来执行 WSL 命令
  只需跑一次，重启自动恢复
#>

#Requires -RunAsAdministrator

$ErrorActionPreference = "Stop"
$pipeDir = "D:\llm\pipe"
mkdir $pipeDir -Force | Out-Null

# ---- 1. 创建 WSL 后台监听脚本 ----
$wslListener = @'
#!/usr/bin/env bash
# WSL 命令监听器 - 由 Windows 计划任务启动
PIPE_DIR="/mnt/d/llm/pipe"
mkdir -p "$PIPE_DIR"

# 启动 SSH（保证运行）
sudo service ssh start 2>/dev/null

# 持续监听
echo "LISTENER_READY" > "$PIPE_DIR/status"
while true; do
    if [ -f "$PIPE_DIR/cmd" ]; then
        CMD=$(cat "$PIPE_DIR/cmd")
        echo "[$(date)] EXEC: $CMD" >> "$PIPE_DIR/log"
        eval "$CMD" > "$PIPE_DIR/out" 2>&1
        echo $? > "$PIPE_DIR/exitcode"
        rm -f "$PIPE_DIR/cmd"
        echo "DONE" > "$PIPE_DIR/status"
    fi
    sleep 1
done
'@

$wslListener | Out-File -FilePath "D:\llm\pipe\listener.sh" -Encoding ASCII -Force

# ---- 2. 创建 WSL Helper 脚本（Windows 侧读写） ----
@'
@echo off
REM wsl-run.cmd - 通过文件 IPC 执行 WSL 命令
REM 用法: wsl-run.cmd <命令>
if "%1"=="" exit /b 1
echo %* > D:\llm\pipe\cmd
echo WAITING > D:\llm\pipe\status
:wait
type D:\llm\pipe\status 2>nul | findstr "DONE" >nul
if %errorlevel% neq 0 (
    timeout /t 1 /nobreak >nul
    goto wait
)
type D:\llm\pipe\out
type D:\llm\pipe\exitcode
'@ | Out-File -FilePath "D:\llm\wsl-run.cmd" -Encoding ASCII -Force

# ---- 3. 创建开机启动计划任务 ----
Write-Host "创建开机自启任务..." -ForegroundColor Yellow
$action = New-ScheduledTaskAction -Execute "wsl.exe" `
    -Argument "-u root bash /mnt/d/llm/pipe/listener.sh"
$trigger = New-ScheduledTaskTrigger -AtStartup
$settings = New-ScheduledTaskSettingsSet `
    -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries `
    -StartWhenAvailable -RunOnlyIfNetworkAvailable $false
Register-ScheduledTask -TaskName "WSL-Bridge" `
    -Action $action -Trigger $trigger -Settings $settings `
    -RunLevel Highest -Force | Out-Null

# ---- 4. 马上启动 ----
Write-Host "启动监听器..." -ForegroundColor Yellow
Start-ScheduledTask -TaskName "WSL-Bridge"
Start-Sleep 3

# ---- 5. 测试 ----
Write-Host "测试..." -ForegroundColor Yellow
"echo HELLO_FROM_WSL" | Out-File "D:\llm\pipe\cmd" -Encoding ASCII -Force
"WAITING" | Out-File "D:\llm\pipe\status" -Encoding ASCII -Force
$waitCount = 0
while ((Get-Content "D:\llm\pipe\status" -ErrorAction SilentlyContinue) -ne "DONE" -and $waitCount -lt 15) {
    Start-Sleep 1; $waitCount++
}
if (Test-Path "D:\llm\pipe\out") {
    Write-Host ("  ✅ " + (Get-Content "D:\llm\pipe\out")) -ForegroundColor Green
} else {
    Write-Host "  ⚠️ 首次启动可能较慢，重启 Windows 后会自动恢复" -ForegroundColor Yellow
}

Write-Host "`n=== 完成 ===" -ForegroundColor Green
Write-Host ""
Write-Host "之后 Agent 通过以下方式执行 WSL 命令："
Write-Host '  echo "<cmd>" | Out-File D:\llm\pipe\cmd'
Write-Host '  # 等 status 变成 DONE 后读取 D:\llm\pipe\out'
