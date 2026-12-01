# 5 分钟极简上手指南（Lite Start）

> 兼容 macOS、Linux 与 Windows Git Bash，不绑定任何单一 AI 客户端；所有运行时配置通过 `.agent-governance.yml` 动态生效。

## 1. Day-1 安装与场景化配置（1 分钟）

```bash
git clone https://github.com/geekma/dev-standards-bootstrap.git ~/.dev-standards-bootstrap/dev-standards-bootstrap
bash ~/.dev-standards-bootstrap/dev-standards-bootstrap/scripts/install.sh --from ~/.dev-standards-bootstrap/dev-standards-bootstrap --verify-sha256 --dry-run .
```

确认预览无误后，先让工具自动分析当前仓库并推荐 `--profile`，或直接用 `--profile auto` 一键落盘：

```bash
bash ~/.dev-standards-bootstrap/dev-standards-bootstrap/scripts/install.sh --from ~/.dev-standards-bootstrap/dev-standards-bootstrap --recommend .
bash ~/.dev-standards-bootstrap/dev-standards-bootstrap/scripts/bootstrap.sh --all --profile auto .
```

- `solo-fast`：写入 `governance_profile: solo-fast`（对应 `enforcement.mode: advisory`，除密钥泄露与参数错误外仅告警并记录，适合新仓与个人试点）。
- `startup`：写入 `governance_profile: startup`（对应 `enforcement.mode: ratchet`，存量变更只告警、新建变更严格阻断）。
- `enterprise-audit`：写入 `governance_profile: enterprise-audit`（对应 `enforcement.mode: strict`，全量严格门禁，零配置默认等价）。

## 2. 日常 5 条命令（4 分钟跑通首个变更）

```bash
# 1. 运行前预检当前仓库与客户端环境
scripts/agent-gate preflight

# 2. 查看下一步唯一推荐动作（机器/人类可读）
scripts/agent-gate next --json

# 3. 遇到缺失骨架或标签时先预览再自动修复
scripts/agent-gate fix <CHG> --dry-run

# 4. 提交前核验变更归属、密钥与证据
scripts/agent-gate --stage staged

# 5. 查看当前生效的 profile 与执法模式
scripts/agent-gate status --json
```
