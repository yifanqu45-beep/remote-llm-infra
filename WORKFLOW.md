# 远程 LLM 环境部署工作流（完整可复制版）

> 两次实战验证：Tesla P4 (2026-05-08) + RTX 3080 (2026-05-09)
> 覆盖从零到 GPU 推理的全过程，含所有踩坑记录。

---

## 架构

```
macOS / Codex CLI
    │  SSH via Tailscale（直连 ~3ms）
    ▼
Windows 物理机
    ├── Tailscale (Windows 原生)     ← 网络层
    ├── OpenSSH Server (开机自启)    ← 入口
    └── WSL2 Ubuntu                  ← 计算层
        ├── CUDA Toolkit
        ├── llama-cpp-python
        └── 模型文件 → D:\Models\
```

**核心原则**：网络层全走 Windows 原生，WSL 只做计算不碰网络。

---

## Phase 0：前置条件（手动一次）

> ⚠️ 这些步骤需要物理接触或远程桌面，之后全程远程。

### 0.1 Windows 开启远程访问

```powershell
# 以管理员身份运行

# 1. 安装 OpenSSH Server
Add-WindowsCapability -Online -Name OpenSSH.Server~~~~0.0.1.0
Start-Service sshd
Set-Service -Name sshd -StartupType Automatic
New-NetFirewallRule -Name "SSH" -DisplayName "SSH" -Protocol TCP -LocalPort 22 -Action Allow

# 2. 添加 macOS 公钥
# 先在 macOS 上：cat ~/.ssh/id_ed25519.pub
$key = 'ssh-ed25519 AAA... your-key-here'
$key | Out-File -FilePath C:\ProgramData\ssh\administrators_authorized_keys -Encoding ASCII
Restart-Service sshd -Force
```

### 0.2 安装 Tailscale

```powershell
winget install tailscale.tailscale --accept-source-agreements
tailscale up
# 浏览器弹窗登录，或打开输出的 URL
```

### 0.3 安装 WSL2

```powershell
wsl --install -d Ubuntu
# 重启 Windows
```

**手动介入节点**：以上 0.1–0.3 需要物理/远程桌面操作，约 15 分钟。之后全程远程。

---

## Phase 1：WSL 基础配置（全程远程）

### 1.1 确认连通性

```bash
# 在 macOS 上
tailscale status | grep windows
ssh -o ConnectTimeout=15 -o BatchMode=yes Administrator@<tailscale-ip> wsl whoami
# 预期输出: root
```

### 1.2 配置 systemd + SSH 自启

```bash
# 写入 wsl.conf
ssh Administrator@host wsl sudo tee /etc/wsl.conf << 'EOF'
[boot]
systemd=true
[network]
generateResolvConf=true
EOF

# 重启 WSL 使配置生效
ssh Administrator@host cmd /c "wsl --terminate Ubuntu"
sleep 5

# 安装 OpenSSH Server（WSL 内）
ssh Administrator@host wsl sudo apt update -y
ssh Administrator@host wsl sudo apt install -y openssh-server
ssh Administrator@host wsl sudo systemctl enable ssh
ssh Administrator@host wsl sudo systemctl start ssh
```

> ⚠️ 坑：`wsl --terminate` 需在 Windows cmd 中执行（不能直接 `wsl` 前缀）。
> ⚠️ 坑：`/etc/sudoers.d/` 中用户名必须匹配 WSL 内用户名（通常是首次启动时设置的那个）。

### 1.3 基础工具

```bash
ssh Administrator@host wsl sudo apt install -y curl wget git build-essential cmake python3-pip python3-venv tmux htop
```

### 1.4 CUDA Toolkit

```bash
# 添加 NVIDIA CUDA 源
ssh Administrator@host wsl wget -O /tmp/cuda-keyring.deb https://developer.download.nvidia.com/compute/cuda/repos/ubuntu2404/x86_64/cuda-keyring_1.1-1_all.deb
ssh Administrator@host wsl sudo dpkg -i /tmp/cuda-keyring.deb
ssh Administrator@host wsl sudo apt update

# 安装 CUDA Toolkit（约 158 个包，5-15 分钟）
ssh Administrator@host wsl sudo apt install -y cuda-toolkit

# 修复 nvcc 路径（装完可能不在 PATH）
ssh Administrator@host wsl ls /usr/local/cuda-*/bin/nvcc
ssh Administrator@host wsl sudo ln -sf /usr/local/cuda-13.1/bin/nvcc /usr/local/bin/nvcc

# 验证
ssh Administrator@host wsl nvcc --version
```

> ⚠️ 坑：`apt install cuda-toolkit` 是 metapackage，只装依赖不装二进制。但 `cuda-nvcc-13-1` 会被自动安装。
> ⚠️ 坑：CUDA 13.1 在 Ubuntu 26.04 上通过 Ubuntu 24.04 源安装，兼容。
> ⚠️ 坑：断网中断后需 `sudo dpkg --configure -a` 修复。

---

## Phase 2：推理引擎（全程远程）

### 2.1 Python 环境

```bash
# Ubuntu 26.04 有 PEP 668 限制，必须用 venv
ssh Administrator@host wsl python3 -m venv /root/llm-env
ssh Administrator@host wsl /root/llm-env/bin/pip install --upgrade pip
```

### 2.2 llama-cpp-python

```bash
# 方法 A：pip 安装（自动编译 CUDA 支持）
ssh Administrator@host wsl /root/llm-env/bin/pip install llama-cpp-python

# 方法 B：如果预编译 wheel 不行会回退到源码编译（需 cmake + build-essential）
# 编译约 5-10 分钟
```

> ⚠️ 坑：直接 `python3 -m pip install` 因 PEP 668 失败。必须 venv 或 `--break-system-packages`。
> ⚠️ 坑：CUDA wheel 可能需要 `--extra-index-url https://abetlen.github.io/llama-cpp-python/whl/cu126`

### 2.3 模型准备

```bash
# 创建模型目录
ssh Administrator@host wsl sudo mkdir -p /mnt/d/Models

# 下载模型（以 Qwen3.5-9B 为例）
ssh Administrator@host wsl wget -O /mnt/d/Models/qwen-9b.gguf <模型下载URL>

# 或：直接把已有模型放到 D:\Models\ 下
# WSL 中路径: /mnt/d/Models/
```

---

## Phase 3：验证推理（全程远程）

### 3.1 GPU 测试

```bash
# 用 Python 脚本测试（避免 shell 引号问题）
ssh Administrator@host cmd /c "echo from llama_cpp import Llama > D:\llm\test.py"
ssh Administrator@host cmd /c "echo llm = Llama(model_path='/mnt/d/Models/qwen-9b.gguf', n_gpu_layers=-1, verbose=False) >> D:\llm\test.py"
ssh Administrator@host cmd /c "echo print(llm('Hello', max_tokens=50)['choices'][0]['text']) >> D:\llm\test.py"

# 执行
ssh Administrator@host wsl /root/llm-env/bin/python3 /mnt/d/llm/test.py
```

> 预期输出包含模型生成的文本。首次加载约 10-30 秒（5.6GB 模型加载到 GPU）。

---

## 重启持久化（关键）

### 重启后自动恢复的组件

| 组件 | 机制 | 状态 |
|------|------|------|
| Tailscale | Windows 服务自动启动 | ✅ |
| OpenSSH Server | `Set-Service sshd -StartupType Automatic` | ✅ |
| WSL VM | 首次 `wsl` 命令调用时自动启动 | ✅ |
| WSL SSH | `systemctl enable ssh` + `systemd=true` | ✅ |
| CUDA | 驱动级，重启后自动可用 | ✅ |

### 重启后测试闭环

```bash
# 1. 等 Windows 上线
tailscale status | grep windows

# 2. 测 SSH 到 Windows
ssh -o ConnectTimeout=15 -o BatchMode=yes Administrator@<tailscale-ip> whoami

# 3. 测 WSL 命令
ssh Administrator@host wsl whoami

# 4. 测 GPU
ssh Administrator@host wsl nvidia-smi

# 5. 测推理
ssh Administrator@host wsl /root/llm-env/bin/python3 /mnt/d/llm/test.py
```

---

## 踩坑百科

### 网络 / SSH

| 坑 | 原因 | 解决 |
|----|------|------|
| SSH 命令超时断开 | tool_call 协议要求命令在 60s 内返回 | 加 `-o ConnectTimeout=15` + `perl alarm` 保护 |
| `wsl.exe` 从 SSH hang | Windows session 0 无法访问 WSL2 VM | 重启 Windows 可能修复；或直接用 `ssh host wsl <cmd>` |
| 国内 GitHub 下载慢 | GFW 限制 | 挂 VPN/加速器（TUN 模式）；或从缓存/镜像下载 |
| 9 字节空文件 | curl 下载被拦截/重定向 | 检查网络；换 `Invoke-WebRequest`；换源 |

### WSL

| 坑 | 原因 | 解决 |
|----|------|------|
| `wsl --version` 不支持 | 旧版内置 WSL（非 Store 版） | 不影响功能；需要更新则从 GitHub/MS Store 安装 |
| `wsl echo hello` 报引号错误 | cmd.exe 吞掉外部引号 | 用 `wsl whoami` 等无引号命令；复杂操作通过脚本文件 |
| SSH → cmd → wsl 三层引号爆炸 | 每层有不同引号规则 | 不用 `cmd /c`，直接 `ssh host wsl <cmd>` |
| `wsl --shutdown` 不支持 | 旧版 WSL | 用 `wsl --terminate Ubuntu` |
| systemd 不生效 | `/etc/wsl.conf` 未正确配置 | 用 `wsl -u root tee` 写入；然后 `wsl --terminate` |

### CUDA

| 坑 | 原因 | 解决 |
|----|------|------|
| nvcc 找不到 | CUDA bin 不在 PATH | `ln -sf /usr/local/cuda-*/bin/nvcc /usr/local/bin/nvcc` |
| dpkg 锁冲突 | 多个 apt 进程并发 | `sudo dpkg --configure -a` |
| 断网中断安装 | apt 下载一半断连 | 修复 dpkg 后 `apt install --reinstall` |
| PEP 668 pip 限制 | Ubuntu 26.04 安全策略 | 创建 venv 或 `--break-system-packages` |

### Windows

| 坑 | 原因 | 解决 |
|----|------|------|
| 第三方防火墙拦截 WSL2 | 火绒等拦截虚拟网卡 | 卸载第三方防火墙（火绒已验证） |
| WSL2 DNS 不通 | `generateResolvConf=false` | 改为 `true` |
| Tailscale 卡 NoState | 网络出不去 | 修网络后 `tailscale up --reset` |
| 端口转发不可靠 | WSL2 IP 重启变化 | **不用端口转发**，直接走 Windows SSH + `wsl` 命令 |

---

## 手动接管节点清单

以下是整个流程中必须人类介入的步骤：

| 步骤 | 原因 | 预计时间 |
|------|------|---------|
| Windows 开机 + 登录 | 物理操作 | 2 min |
| 安装 OpenSSH Server | 管理员权限弹窗 | 1 min |
| 安装 Tailscale + OAuth 登录 | 浏览器弹窗授权 | 2 min |
| 安装 WSL2 + 重启 | 需要重启生效 | 5 min |
| WSL 首次用户设置 | 首次启动需创建 unix 用户 | 1 min |
| VPN/加速器（如需） | 国内网络下载大文件 | 1 min |
| **之后全部远程** | — | — |

---

## 文件结构

```
remote-llm-infra/
├── README.md            ← 项目概述（给人看）
├── AGENTS.md            ← Agent 操作手册（AI 可读）
├── WORKFLOW.md          ← 本文件：完整部署流程
├── ARCHITECTURE.md      ← 架构设计文档
├── bootstrap/
│   └── setup-wsl.sh     ← WSL 一键部署脚本（TODO）
├── docs/
│   └── worklog.md       ← 踩坑历史记录
└── scripts/
    ├── check-health.sh  ← 健康检查
    └── deploy-model.sh  ← 模型部署（TODO）
```

---

## 关联项目

- **P4 机器完整部署流程**: `windows-agent-lab/WORKFLOW.md`（Tesla P4 8GB）
- **本项目**: `remote-llm-infra/`（RTX 3080 12GB）
- 两套方案架构相同，仅在 GPU 配置上略有差异
