<#
.SYNOPSIS
  在 WSL 中安装 SSH Server + 端口转发 + 开机自启
  只需跑一次，之后 Agent 通过 -p 2222 直接 SSH 进 WSL
#>

#Requires -RunAsAdministrator

$ErrorActionPreference = "Stop"
$logFile = "D:\llm\logs\wsl-bootstrap.log"
Start-Transcript -Path $logFile -Append | Out-Null
Write-Host "=== WSL SSH Bootstrap ===" -ForegroundColor Cyan
Write-Host "日志: $logFile"

# ---- 0. 检查 WSL 状态 ----
Write-Host "`n[0/5] WSL 状态检查..." -ForegroundColor Yellow
wsl -l -v

# ---- 1. WSL 内安装 SSH Server ----
Write-Host "`n[1/5] WSL 内安装 OpenSSH Server..." -ForegroundColor Yellow
wsl sudo apt update -y
wsl sudo apt install -y openssh-server

# ---- 2. SSH 配置 ----
Write-Host "`n[2/5] 配置 SSH..." -ForegroundColor Yellow
wsl sudo sed -i 's/#PasswordAuthentication yes/PasswordAuthentication yes/' /etc/ssh/sshd_config
wsl sudo sed -i 's/#PermitRootLogin prohibit-password/PermitRootLogin yes/' /etc/ssh/sshd_config
wsl sudo service ssh restart
wsl sudo systemctl enable ssh

# 记录 WSL 用户名
$wslUser = wsl whoami
Write-Host "  WSL 用户: $wslUser"

# ---- 3. 端口转发 ----
Write-Host "`n[3/5] 端口转发 2222 → WSL:22..." -ForegroundColor Yellow
$wslIp = wsl hostname -I | ForEach-Object { $_.Trim() }
Write-Host "  WSL IP: $wslIp"
netsh interface portproxy delete v4tov4 listenport=2222 listenaddress=0.0.0.0 2>$null
netsh interface portproxy add v4tov4 listenport=2222 listenaddress=0.0.0.0 connectport=22 connectaddress=$wslIp
netsh advfirewall firewall add rule name="WSL-SSH-2222" dir=in action=allow protocol=TCP localport=2222 2>$null

# ---- 4. 开机自启 ----
Write-Host "`n[4/5] 开机自启..." -ForegroundColor Yellow
$taskAction = New-ScheduledTaskAction -Execute "powershell.exe" -Argument "-NoProfile -Command `"wsl -d Ubuntu -u root service ssh start; netsh interface portproxy delete v4tov4 listenport=2222 listenaddress=0.0.0.0; `$ip = wsl hostname -I; netsh interface portproxy add v4tov4 listenport=2222 listenaddress=0.0.0.0 connectport=22 connectaddress=`$ip`""
$taskTrigger = New-ScheduledTaskTrigger -AtStartup
$taskSettings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable
Register-ScheduledTask -TaskName "WSL-SSH-Forward" -Action $taskAction -Trigger $taskTrigger -Settings $taskSettings -RunLevel Highest -Force
Write-Host "  已创建开机任务: WSL-SSH-Forward"

# ---- 5. 验证 ----
Write-Host "`n[5/5] 验证..." -ForegroundColor Yellow
Start-Sleep -Seconds 2
try {
    $test = ssh -o ConnectTimeout=5 -o StrictHostKeyChecking=accept-new localhost -p 2222 whoami 2>&1
    Write-Host "  ✅ SSH to WSL: $test" -ForegroundColor Green
} catch {
    Write-Host "  ⚠️ 验证失败，可能需重启 WSL" -ForegroundColor Red
}

Write-Host "`n=== 完成 ===" -ForegroundColor Green
Write-Host "之后 Agent 连接:"
Write-Host "  ssh -o ConnectTimeout=10 -p 2222 Administrator@<tailscale-ip>"
Write-Host "  sudo -i  # 提权"
Stop-Transcript
