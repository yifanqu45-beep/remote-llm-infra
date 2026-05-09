#!/usr/bin/env bash
# ============================================================
# WSL 一键部署脚本（在 WSL 内运行）
# 用法: bash setup-wsl.sh
# 或: wsl -u root bash /path/to/setup-wsl.sh
# ============================================================
set -euo pipefail

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; CYAN='\033[0;36m'; NC='\033[0m'
log()  { echo -e "${GREEN}[✓]${NC} $*"; }
warn() { echo -e "${YELLOW}[!]${NC} $*"; }
err()  { echo -e "${RED}[✗]${NC} $*"; }

# ---- 只在 WSL 中运行检查 ----
if ! grep -qi microsoft /proc/version 2>/dev/null; then
    err "这个脚本只能在 WSL2 中运行"
    exit 1
fi

echo -e "${CYAN}========================================${NC}"
echo -e "${CYAN}  WSL LLM Environment Bootstrap${NC}"
echo -e "${CYAN}========================================${NC}"

# ---- Step 1: 系统更新 + 基础工具 ----
log "Step 1/6: 系统更新 + 基础工具..."
apt-get update -qq
apt-get upgrade -y -qq
apt-get install -y -qq curl wget git build-essential cmake unzip tmux htop \
    python3-pip python3-venv openssh-server net-tools

# ---- Step 2: CUDA 源 + Toolkit ----
log "Step 2/6: CUDA Toolkit..."
if ! command -v nvcc &>/dev/null; then
    wget -q -O /tmp/cuda-keyring.deb https://developer.download.nvidia.com/compute/cuda/repos/ubuntu2404/x86_64/cuda-keyring_1.1-1_all.deb
    dpkg -i /tmp/cuda-keyring.deb
    apt-get update -qq
    apt-get install -y -qq cuda-toolkit
    # 修复 nvcc 路径
    NVCC_PATH=$(ls -d /usr/local/cuda-*/bin/nvcc 2>/dev/null | head -1)
    if [ -n "$NVCC_PATH" ] && [ ! -f /usr/local/bin/nvcc ]; then
        ln -sf "$NVCC_PATH" /usr/local/bin/nvcc
    fi
    log "CUDA $(nvcc --version | grep release | cut -d, -f2) 安装完成"
else
    log "CUDA 已安装，跳过"
fi

# ---- Step 3: Python venv + llama-cpp ----
log "Step 3/6: Python 推理环境..."
if [ ! -d /root/llm-env ]; then
    python3 -m venv /root/llm-env
    /root/llm-env/bin/pip install --upgrade pip -q
fi
if ! /root/llm-env/bin/python3 -c "import llama_cpp" 2>/dev/null; then
    /root/llm-env/bin/pip install llama-cpp-python -q
    log "llama-cpp-python 安装完成"
else
    log "llama-cpp-python 已安装"
fi

# ---- Step 4: SSH 配置 ----
log "Step 4/6: SSH 服务..."
mkdir -p /run/sshd
systemctl enable ssh 2>/dev/null || true
service ssh start 2>/dev/null || true

# ---- Step 5: 创建 D 盘模型链接 ----
log "Step 5/6: 模型目录..."
mkdir -p /mnt/d/llm /mnt/d/Models
ln -sf /mnt/d/Models /root/models 2>/dev/null || true

# ---- Step 6: 验证 ----
log "Step 6/6: 验证..."
echo ""
echo "  nvcc:    $(nvcc --version 2>&1 | grep release | cut -d, -f2 || echo 'NOT FOUND')"
echo "  python:  $(python3 --version)"
echo "  GPU:     $(nvidia-smi --query-gpu=name --format=csv,noheader 2>/dev/null || echo 'NOT DETECTED')"
echo "  llama:   $(/root/llm-env/bin/python3 -c 'import llama_cpp; print(llama_cpp.__version__)' 2>/dev/null || echo 'NOT INSTALLED')"

echo ""
echo -e "${GREEN}========================================${NC}"
echo -e "${GREEN}  部署完成！${NC}"
echo -e "${GREEN}  下一步: 下载模型到 /mnt/d/Models/${NC}"
echo -e "${GREEN}  推理: /root/llm-env/bin/python3 your_script.py${NC}"
echo -e "${GREEN}========================================${NC}"
