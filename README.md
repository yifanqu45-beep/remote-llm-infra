# Remote LLM Infrastructure

在一台 Windows + GPU 机器上部署可远程操控的 LLM 推理环境。
两次实战验证（Tesla P4 / RTX 3080），含完整踩坑记录。

## 快速开始

```bash
# 1. 确认连通
bash scripts/check-health.sh <tailscale-ip>

# 2. 参考完整部署文档
#    → WORKFLOW.md（从零部署）
#    → AGENTS.md（Agent 操作手册）
#    → docs/worklog.md（踩坑记录）
```

## 已验证机器

| 机器 | IP | GPU | 状态 |
|------|----|-----|------|
| desktop-k25fv45 | 100.91.42.98 | RTX 3080 12GB | ✅ 运行中 |
| desktop-8jc456m-1 | 100.120.152.69 | Tesla P4 8GB | ✅ 运行中 |

## 目录

- [完整部署流程](WORKFLOW.md)
- [Agent 操作手册](AGENTS.md)
- [架构设计](ARCHITECTURE.md)
- [一键脚本](bootstrap/)
- [运维工具](scripts/)
- [踩坑日志](docs/worklog.md)
