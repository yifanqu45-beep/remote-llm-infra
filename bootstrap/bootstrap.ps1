<#
.SYNOPSIS
  Remote LLM Infrastructure — Windows 主机引导脚本
.DESCRIPTION
  Phase 0-1: 检查并修复 WSL 状态，准备 WSL 环境
  需要以管理员身份运行
.NOTES
  版本: 0.1
  日期: 2026-05-09
#>

#Requires -RunAsAdministrator

$ErrorActionPreference = "Stop"
Write-Host "=== Remote LLM Infra — Windows Bootstrap ===" -ForegroundColor Cyan

# ---- Step 1: WSL 检查 ----
Write-Host "`n[1/4] 检查 WSL 状态..." -ForegroundColor Yellow
$wslList = wsl -l -v 2>&1
Write-Host $wslList

# ---- Step 2: WSL 修复 ----
Write-Host "`n[2/4] 修复 WSL 状态..." -ForegroundColor Yellow
$running = $wslList | Select-String "Running"
if ($running) {
    Write-Host "  WSL VM 显示 Running，尝试重启..." -ForegroundColor Yellow
    wsl --shutdown 2>$null
    if ($LASTEXITCODE -ne 0) {
        Write-Host "  --shutdown 不支持，尝试 terminate..." -ForegroundColor Yellow
        $distro = ($wslList | Select-String "^\*" | ForEach-Object { $_.ToString().TrimStart('*').Trim().Split()[0] })
        if ($distro) {
            wsl --terminate $distro
        }
    }
    Start-Sleep -Seconds 3
}

# ---- Step 3: 启动 WSL 并验证 ----
Write-Host "`n[3/4] 启动 WSL 并测试..." -ForegroundColor Yellow
$result = wsl -e echo "WSL_OK" 2>&1
if ($result -match "WSL_OK") {
    Write-Host "  ✅ WSL 状态正常" -ForegroundColor Green
} else {
    Write-Host "  ❌ WSL 无响应，需要进一步修复" -ForegroundColor Red
    Write-Host "  尝试: wsl --unregister <发行版名> && wsl --install -d Ubuntu"
}

# ---- Step 4: 创建目录结构 ----
Write-Host "`n[4/4] 创建 D: 盘目录结构..." -ForegroundColor Yellow
$dirs = @(
    "D:\llm\models",
    "D:\llm\scripts",
    "D:\llm\logs"
)
foreach ($d in $dirs) {
    if (!(Test-Path $d)) {
        New-Item -ItemType Directory -Path $d -Force | Out-Null
        Write-Host "  创建: $d" -ForegroundColor Gray
    }
}

Write-Host "`n=== Bootstrap 完成 ===" -ForegroundColor Cyan
Write-Host "下一步: 在 WSL 中安装 CUDA Toolkit + 推理引擎"
