# Remote LLM Infrastructure — Agent 操作手册（已验证 v1.0）

## 连接参数

- **主机**: Administrator@100.91.42.98 (desktop-k25fv45 / RTX 3080)
- **SSH**: `-o ConnectTimeout=15 -o BatchMode=yes`
- **WSL 命令**: 直接 `wsl <command>`（不要 `cmd /c` 包裹）

## ✅ 已验证的工作模式

### WSL 命令（重启后可用）

```bash
# 基本命令（不要加 cmd /c）
ssh Administrator@host wsl whoami                    # → root
ssh Administrator@host wsl nvidia-smi                # → GPU OK
ssh Administrator@host wsl python3 --version         # → 3.14.4
ssh Administrator@host wsl cat /etc/os-release        # → Ubuntu 26.04
```

### SSH 引号规则（关键！）

```bash
# ❌ 不行：通过 cmd /c + 引号 → 引号被吞
ssh host cmd /c 'wsl echo hello'

# ❌ 不行：复杂 bash -c + 引号
ssh host wsl python3 -c "print(1)"

# ✅ 可行：简单命令无引号
ssh host wsl whoami

# ✅ 可行：复杂逻辑通过脚本文件
ssh host cmd /c "echo 'print(\"hello\")' > /tmp/test.py"
ssh host wsl python3 /tmp/test.py
```

### apt 注意事项

```bash
# 避免并发 apt（dpkg 锁冲突）
ssh host wsl sudo apt install -y cuda-toolkit    # 等它完成，不要重试
# 如果中断，先修复：
ssh host wsl sudo dpkg --configure -a
```

### CUDA 路径修复

```bash
# 安装后 nvcc 可能在 /usr/local/cuda-13.1/bin/ 而非 PATH
ssh host wsl sudo ln -sf /usr/local/cuda-13.1/bin/nvcc /usr/local/bin/nvcc
```

### 推理引擎

```bash
ssh host wsl /root/llm-env/bin/pip install llama-cpp-python
ssh host wsl /root/llm-env/bin/python3 -c "from llama_cpp import Llama; ..."
```

## 坑点记录（见 docs/worklog.md）

## 已部署环境

| 组件 | 版本/路径 |
|------|----------|
| WSL | Ubuntu 26.04 |
| CUDA | 13.1 (nvcc 13.1.115) |
| GPU | RTX 3080 12GB (sm_86) |
| 推理引擎 | llama-cpp-python 0.3.22 |
| 模型 | Qwen3.5-9B Q4_K_M (5.6GB) |
| 模型路径 | /mnt/d/Models/Qwen3.5-9B-.../ |
| Python venv | /root/llm-env |
