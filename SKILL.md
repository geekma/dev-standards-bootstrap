---
name: dev-standards-bootstrap
version: 5.2.12
description: 在任意代码仓库中一键初始化或升级「全局软件开发与变更规范」体系（AGENTS.md 唯一入口 + 五道门禁 + 风险分级 + Git/CI 兜底）。当用户说"接入/初始化/升级 dev standards"、"加上 AGENTS.md"或首次做工程化配置时使用。当前携带规范版本 v5.2.12，低于此版本即需升级。
---

# dev-standards-bootstrap

> **当前携带版本：v5.2.12**（真源：`resources/DEVELOPMENT_STANDARDS.md` 页脚；目标仓对比 `bash scripts/bootstrap.sh --check <目标仓库>`）

将确定性工程治理（文档先行、测试先行、五道门禁、RTVM 追踪、独立评审与 Git/CI 兜底）注入任意仓库。`AGENTS.md` 是跨客户端通用上下文层，受保护分支的 CI 是最终信任边界。

## 触发场景

- 用户要求初始化、接入或升级开发规范、`AGENTS.md`、质量门禁或变更管理流程。
- 新建项目首次工程化配置，或存量项目补齐工程治理基线。

## 核心命令（3 步闭环）

1. **只读探测与零写入预览**（自动识别全新 / 存量 / 升级并推荐 `solo-fast` | `startup` | `enterprise-audit`）：

   ```bash
   bash scripts/install.sh --from <Skill目录> --recommend --dry-run <目标仓库>
   ```

2. **校验安装或升级 + 必做运行时动态接线**（同命令自动区分安装与 `--upgrade`；完成后**必须**读取 `install-hook-adapter --print-contract` 结合当前运行中客户端文档动态生成仓级双层 Hook——文件写前 `pre-write` + Shell 防绕过 `pre-cmd` 及防 fail-open 输出适配——并跑 `--verify-wiring` 校验配置，并在新会话验证宿主实际执行，不得跳过；多仓父目录按需再查 `--print-global-contract`）：

   ```bash
   bash scripts/install.sh --from <Skill目录> --verify-sha256 <目标仓库>
   ```

3. **日常变更推进与一键自修**：

   ```bash
   scripts/agent-gate start <CHG-xxx> --risk L2   # 立项并进入门禁；日常用 next --json / advance / fix --dry-run
   ```

- 注册 Skill 本体：`scripts/install.sh --as-skill <客户端|all|落点路径>` 或 `npx skills add geekma/dev-standards-bootstrap -g`。
- 安装清单唯一权威：`bash scripts/bootstrap.sh --manifest`（分层参数见 `bash scripts/bootstrap.sh --help`）。

## 不可逾越红线

- **绝不静默覆盖**：目标已存在内容不同的 `AGENTS.md` 或 `DEVELOPMENT_STANDARDS.md` 时先展示 diff；`--upgrade` 仅更新治理自有文件，原样保留 `bugfix-log.md`、`.agent-governance.yml`、`docs/changes/**` 与用户改动，脏工作树直接拒绝。
- **绝不臆造项目内容**：不编造构建/测试命令或业务规则；`--recommend` / 判定卡只给建议，需用户确认后执行。
- **磁盘落盘必校验**：写入任何文件后必须用 shell 命令（`wc -l` / `grep -c` / `git diff --stat`）核验落盘结果，不以工具返回或只读缓存为准。
- **派生自进化保护**：frontmatter 含 `derived_from: dev-standards-bootstrap` 的目录在所有写入路径中自动跳过（`--force` 不越过）；盘点见 `bootstrap.sh --derived-report`。
- **路径根配置**：仅在 `.agent-governance.yml` 的 `paths:` 块内解析（`env > yml > default`），由 `lib-gov-paths.sh` 统一读取；契约文件名与 `.github/` 位置不可配置。

## 权威文档指针

- **完整说明与安装/升级/卸载**：[README.md](README.md) / [README.zh-CN.md](README.zh-CN.md)
- **5 分钟极速上手 & 速查卡**：[LITE_START.md](LITE_START.md) · [QUICK-REFERENCE.md](QUICK-REFERENCE.md)
- **分发清单与分层详情**：`bash scripts/bootstrap.sh --manifest` · `bash scripts/bootstrap.sh --help`

## 版本同步

- **当前携带版本 v5.2.12**（与 `DEVELOPMENT_STANDARDS.md` 页脚、`STANDARDS_CHANGELOG.md` 顶部条目同源）。
- 三载体同步点：frontmatter `version:`、`description` 尾注、正文顶部横幅（由 `scripts/release.sh check` 机检）。
