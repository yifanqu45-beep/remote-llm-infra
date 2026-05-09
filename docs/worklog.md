# 工作日志 & 踩坑记录

## 2026-05-09 — SSH 远程操作断裂问题

### 背景
Codex 通过 SSH 远程装环境时频繁中断，报错：
```
stream disconnected before completion: {"error":{"message":"...insufficient tool messages following tool_calls message..."}}
```

### 根因
SSH 命令耗时过长（>60s），tool_call 收不到响应 → stream 超时 → API 报错

### 验证过程
在 3080 Windows 机器（k25fv45）上实机测试：

| 测试 | 结果 | 结论 |
|------|------|------|
| `ssh host`（裸连） | 0.24s 返回，但有警告 | Windows 能退，Linux 会 hang |
| `ssh host 'ping -n 60'` | 60s 长命令 | 无保护必超时 |
| `ssh host` 加 `ConnectTimeout=5` | 5s 干净返回 | ✅ 防挂死 |
| `perl alarm` 包装长命令 | 按时切断 | ✅ 防 stream 超时 |
| 多步 SSH 链中间卡住 | 后续步全断 | ❌ 拆步翻车 |

### 解决方案
1. 每条 SSH 加 `-o ConnectTimeout=15 -o BatchMode=yes`
2. 耗时命令用 `perl -e 'alarm shift; exec @ARGV'` 保护
3. Windows 目标用 PowerShell -EncodedCommand 一次传输
4. 远程命令用单引号括起，防止 zsh 展开

## 2026-05-09 — WSL 状态异常

### 症状
`wsl -l -v` 显示 Ubuntu Running，但 `wsl -e echo hello` 超时无响应。

### 排查
- `wsl --shutdown` 不支持（旧版本 WSL）
- `wsl -t Ubuntu` 返回 WSL_E_DISTRO_NOT_FOUND
- `wsl --version` 不支持
- 首次 WSL 冷启动可能需要 10-30s，但超过 60s 仍无响应

### 待解决
可能需要用户本地执行 `wsl --shutdown` 重启 WSL VM，或重新注册发行版。

## 2026-05-09 — 完整部署实录（k25fv45 / RTX 3080 12GB）

### 环境

- Windows 11 (26100)
- WSL2 Ubuntu 26.04
- RTX 3080 12GB (driver 591.86)
- Tailscale 组网 (100.91.42.98)

### 踩坑汇总

1. **WSL `--version` 不支持** → 旧版内置 WSL，需更新。但从 GitHub/MS 下载太慢（国内网络）。
2. **`wsl.exe` 从 SSH session hang** → 重启 Windows 后解决。原因不明（可能是 MSI 安装或系统状态重置）。
3. **SSH → cmd → wsl 三层引号冲突** → 改用直接 `ssh host wsl <cmd>` 方式（去掉 cmd /c 中间层）。
4. **复杂命令无法传递** → Python `-c` 引号在 cmd.exe 转义中丢失。解决方案：把脚本写成 .py 文件传过去再执行。
5. **CUDA Toolkit 断网中断** → `dpkg --configure -a` 修复后 `apt install --reinstall`。
6. **nvcc 不在 PATH** → `/usr/local/cuda-13.1/bin/nvcc`，手动 ln 到 `/usr/local/bin/`。
7. **PEP 668 (Ubuntu 26.04)** → 系统 pip 被限制，创建 venv 绕过。

### 已验证成功的命令模式

```bash
# 正确的 WSL 命令格式
ssh -o ConnectTimeout=15 -o BatchMode=yes Administrator@host wsl whoami
ssh -o ConnectTimeout=15 -o BatchMode=yes Administrator@host wsl nvidia-smi

# 写 Python 脚本到 Windows 文件系统
ssh host cmd /c "echo print('hello') > D:\llm\test.py"
# 在 WSL 中执行
ssh host wsl python3 /mnt/d/llm/test.py

# 耗时命令加超时保护
perl -e 'alarm shift; exec @ARGV' 120 ssh -o ConnectTimeout=60 host wsl long_command
```

### 推理测试结果

- Qwen3.5-9B Q4_K_M (5.6GB) on RTX 3080 12GB
- 全部层加载到 GPU (n_gpu_layers=-1)
- 推理正常，生成内容可用
