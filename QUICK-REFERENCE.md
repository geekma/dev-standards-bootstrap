# Quick Reference — 常用门禁速查卡

> 适用于任意 Agent 客户端与 macOS / Linux / Windows Git Bash 环境；核心原则：**先立项建档 → 再改源码 → 用真命令拿实测输出**。

## 1. 高频门禁拦截 Top-15 与一步修复

| 错误码 | 通俗原因 | 一步修复命令 / 操作 |
|---|---|---|
| `GATE-E01` | 不在 Git 仓库内执行 | `cd <repo-root>` 后重试（或先 `git init`） |
| `GATE-E03` | 缺少变更入口文档（`00`/`00.5` 等） | `scripts/new-change <CHG> --risk Lx` 生成骨架并补全 |
| `GATE-E17` | `03.5-tasks.md` 缺五项派发输入标签或含占位符 | `scripts/agent-gate fix <CHG> --dry-run` 预览后补填真实来源 |
| `GATE-E19` | 变更文档缺少或手写了 `<!-- provenance -->` 块 | `scripts/stamp-provenance.sh --all <CHG>` |
| `GATE-E29` | 执行主体含占位符或 L2/L3 四主体未彼此区分 | 编辑 `00-governance.json`，保证 `spec_author != review_owner` |
| `GATE-E43` | 尚未设置活跃变更指针 | `scripts/agent-gate begin <CHG>` |
| `GATE-E46` | 交付文档（`04.5`/`05`/`06.5`/`09`）含模板占位符或空缺 | `scripts/agent-gate fix <CHG> --dry-run` 或补全对应文档 |
| `GATE-E49` | `06.5-deployment-config.md` 缺失或未声明 `未命中` | `scripts/agent-gate fix <CHG> --only deploy_miss` |
| `GATE-E51` | `09-changelog.md` 引用的 `REQ` 未回填至 `01.5` RTVM | `scripts/agent-gate fix <CHG> --only rtvm` |
| `GATE-E60` | `09-changelog.md` 项目总册行未以 `Pxx` 开头 | `scripts/agent-gate fix <CHG> --only masters` |
| `GATE-E66` | 未 `begin` 直接修改源码 | 先补全变更文档并执行 `scripts/agent-gate begin <CHG>` |
| `GATE-E67` | 提交信息未关联变更号 | 使用 `type(scope): summary (<CHG>)` 格式提交 |
| `GATE-E86` | `00-intent.md` 缺少目录落位声明 | `scripts/agent-gate fix <CHG> --only intent_anchors` |
| `GATE-E163` | L2/L3 源码先于意图/规格提交到 Git DAG | 先提交 `docs/changes/<CHG>/00-intent.md` 再提交源码 |
| `GATE-E164` | 暂存区新增行命中明文密钥/Token（永不降级） | 移至环境变量，或测试假数据加 `agent-guard: allow-secret` |

## 2. 10 个核心运行时环境变量（其余收敛至 `.agent-governance.yml` `overrides:`）

> 非核心调优项（如 `review_round_limit`、`stage_gates`、`plan_strict`、`verify_cache`、`suite_mode`、`dim_probe`）统一收敛至 `.agent-governance.yml` 的 `overrides:` 段；环境变量覆写仍保持向后兼容，规则全集见 `scripts/agent-gate policy`。

| 变量名 | 用途 | 常见取值 |
|---|---|---|
| `AGENT_GUARD_ENFORCEMENT_MODE` | 运行时覆盖执法严格度（最高优先） | `advisory` / `ratchet` / `strict` |
| `AGENT_GUARD_VERIFY_COMMAND` | 覆盖 `ci.verification_command` 测试命令 | 例：`npm test` / `pytest` |
| `AGENT_GUARD_CHANGE` | 指定当前变更 ID | 例：`CHG-172` |
| `AGENT_GUARD_MODEL` | 声明当前运行模型标识（实时适配窗口） | 由运行环境按需注入 |
| `AGENT_GUARD_SKIP_VERIFY` | 临时跳过停前测试（需在 09 登记理由） | `1` / `0` |
| `AGENT_GUARD_ALLOW_UNACCOUNTED` | 允许无活跃变更改动并记入摩擦账本 | `1` / `0` |
| `AGENT_GUARD_ALLOW_UNCONFIRMED` | 临时放行未确认门（需在 09 登记） | `1` / `0` |
| `AGENT_GUARD_ALLOW_NO_SHIFT` | 同会话继续交付豁免（需在 09 登记） | `1` / `0` |
| `AGENT_GUARD_ALLOW_CAUSAL_SKIP` | L2/L3 DAG 因果序应急豁免 | `1` / `0` |
| `AGENT_GUARD_FORCE_OS` | 覆盖平台检测（跨平台测试/兼容用） | `Darwin` / `Linux` / `MINGW64_NT` |
