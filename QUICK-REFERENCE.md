# Quick Reference — 常用门禁速查卡

> v5.0.1 增量：v5 五核布局**仅 L0/L1**；`reopen`/`policy --tier`/`static_checks`/metrics 4 指标见文末「v5 布局与遥测速查」。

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

## v5 布局与遥测速查（v5.0.1）

- `scripts/new-change <CHG> --risk L0|L1 --v5`：5 核精简布局（`01-brief`/`02-design`/`03-verify`/`04-review`/`05-delivery`）；**L2/L3 被拒绝**（门禁对等锚定 14 件），改用 `--legacy-layout`。
- `scripts/agent-gate reopen <CHG> [--reason <text>]`：显式重开已闭环变更（须重跑验证与独立评审）。
- `scripts/agent-gate policy --tier Tier2-HardBlock` / `--code <GATE-E>`：三分级为**迁移目录（目标态）**，当前不改变阻断行为。
- `.agent-governance.yml` `static_checks`：秒级静态检查；失败回显命令输出；`on_staged: false` 不支持（fail-closed 拒绝）。
- E142 规模熔断的 `staged_loc` = **added + deleted 行数（churn）**，默认阈值 `AGENT_GUARD_MAX_STAGED_LOC=1500`、文件数 `AGENT_GUARD_MAX_STAGED_FILES=15`；超限须分批提交或 `scripts/agent-gate review-plan <CHG> --write` 生成绑定当前 CHG 与当前暂存 diff 的切片深审计划（无 python3 时不可用）。
- `scripts/agent-gate metrics --summary [--json] [--report md|html]`：`doc_overhead_ratio`（活跃变更文档行数 ÷ 非 change_root 变更行数，无上界）/`engineering_finding_ratio`/`behavior_tc_ratio`/`escaped_defect_to_rule_rate` 为**按活跃变更的 proxy**（无数据时 `null`）。
- v5 布局的 `risk_level` 为**作者自述**；敏感面由 `check_staged_diff_guard`（E28）自动升档；声明 L2/L3 的 v5 目录在收尾会被 **E49 拒收**（v5 仅 L0/L1）。
- 版本锚：派生链 `docs/DEVELOPMENT_STANDARDS.md` 页脚 → 源仓 `resources/DEVELOPMENT_STANDARDS.md` → `SKILL.md` → `AGENT_GUARD_STANDARDS_VERSION=<x.y.z>`；全不可得时写 `0.0.0`（= 未知锚）：冷 holistic 校验按**武装**处理（fail-closed），其余版本锚定规则按存量豁免。
