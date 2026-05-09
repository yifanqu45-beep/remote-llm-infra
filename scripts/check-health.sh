#!/usr/bin/env bash
# ============================================================
# 远程 LLM 环境健康检查
# 用法: bash check-health.sh [tailscale-ip]
# ============================================================
HOST="${1:-100.91.42.98}"
USER="Administrator"
SSH_OPTS="-o ConnectTimeout=10 -o BatchMode=yes -o StrictHostKeyChecking=accept-new"
PASS=0
FAIL=0

check() {
    local desc="$1" cmd="$2"
    echo -n "  [ ] $desc ... "
    if eval "$cmd" >/dev/null 2>&1; then
        echo -e "\r  [\e[32m✓\e[0m] $desc"
        PASS=$((PASS+1))
    else
        echo -e "\r  [\e[31m✗\e[0m] $desc"
        FAIL=$((FAIL+1))
    fi
}

echo "=== 远程 LLM 环境检查 ==="
echo "目标: $USER@$HOST"
echo ""

check "Windows SSH 可达" "ssh $SSH_OPTS $USER@$HOST cmd /c echo OK"
check "WSL 可达" "ssh $SSH_OPTS $USER@$HOST wsl whoami"
check "GPU 检测" "ssh $SSH_OPTS $USER@$HOST wsl nvidia-smi"
check "CUDA Toolkit" "ssh $SSH_OPTS $USER@$HOST wsl nvcc --version"
check "llama-cpp-python" "ssh $SSH_OPTS $USER@$HOST cmd /c "echo import llama_cpp > D:\\llm\\check_import.py" && ssh $SSH_OPTS $USER@$HOST wsl /root/llm-env/bin/python3 /mnt/d/llm/check_import.py"
check "模型文件存在" "ssh $SSH_OPTS $USER@$HOST cmd /c 'dir D:\\Models\\*.gguf /b' | grep -q ."
check "磁盘空间 D:" "ssh $SSH_OPTS $USER@$HOST wsl df -h /mnt/d | awk 'NR==2 {exit \$4<10}'"
check "系统时间同步" "ssh $SSH_OPTS $USER@$HOST wsl date"

echo ""
echo "结果: $PASS 通过, $FAIL 失败"
exit $FAIL
