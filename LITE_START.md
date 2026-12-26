# 5 分钟极简上手指南（Lite Start）

> 兼容 macOS、Linux 与 Windows Git Bash，不绑定任何单一 AI 客户端；所有运行时配置通过 `.agent-governance.yml` 动态生效。

## 1. Day-1 安装与场景化配置（1 分钟）

```bash
git clone https://github.com/geekma/dev-standards-bootstrap.git ~/.dev-standards-bootstrap/dev-standards-bootstrap
bash ~/.dev-standards-bootstrap/dev-standards-bootstrap/scripts/install.sh --from ~/.dev-standards-bootstrap/dev-standards-bootstrap --verify-sha256 --dry-run .
```

确认预览无误后，可用 `--recommend` 自动推荐，或用 `--wizard` / `--model-tier low`（含 `AGENTS.lite.md` + `00-lite-change-card.md`）一键初始化：

```bash
bash ~/.dev-standards-bootstrap/dev-standards-bootstrap/scripts/install.sh --from ~/.dev-standards-bootstrap/dev-standards-bootstrap --wizard .
# 或非交互直装：bootstrap.sh --all --profile auto [--model-tier low] .
# 已安装仓库也可随时跑：scripts/agent-gate init --wizard [--answers solo,low,low]
```

> 3 档预设 Profile 规则（`solo-fast` / `startup` / `enterprise-audit`）见 [`README.zh-CN.md`](README.zh-CN.md#安装)。

## 2. 日常 5 条命令（4 分钟跑通首个变更）

```bash
# 1. 运行前体检当前仓库、脚本与客户端接线状态
scripts/agent-gate doctor --json

# 2. 查看下一步唯一推荐动作（机器/人类可读）
scripts/agent-gate next --json

# 3. 遇到缺失骨架或标签时先预览再自动修复
scripts/agent-gate fix <CHG> --dry-run

# 4. 提交前核验变更归属、密钥与证据
scripts/agent-gate --stage staged

# 5. 查看当前生效的 profile 与执法模式
scripts/agent-gate status --json
```
