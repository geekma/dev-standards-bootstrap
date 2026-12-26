# Quick Reference — 常用门禁速查卡

> v5.2.12 延续行为类与布局统一，并加强阶段收据、宿主接线及提交归属。行为类既有约定如下。行为类改由 `rtvm.json` 行内显式 `behavior` 权威判定（语义通道仅辅助）；RTVM 解析按全表头名映射、缺 `行为类` 列 fail-closed；`dp` 双名按布局统一判定；gate lib 管道谓词清零改进程替换。v5 五核布局仍为**默认**（L0/L1 三件 / L2/L3 六件），Tier 三分级经 `gate_soft` 接管运行时；要点见文末三节。

> 适用于任意 Agent 客户端与 macOS / Linux / Windows Git Bash 环境；核心原则：**先立项建档 → 再改源码 → 用真命令拿实测输出**。

## 1. 高频门禁拦截 Top-15 与一步修复

| 错误码 | 通俗原因 | 一步修复命令 / 操作 |
|---|---|---|
| `GATE-E01` | 不在 Git 仓库内执行 | `cd <repo-root>` 后重试（或先 `git init`） |
| `GATE-E03` | 缺少变更入口文档（v5：`01-brief` 等 / legacy：`00`/`00.5` 等） | `scripts/new-change <CHG> --risk Lx` 生成骨架并补全 |
| `GATE-E17` | `03.5-tasks.md` 缺五项派发输入标签或含占位符 | `scripts/agent-gate fix <CHG> --dry-run` 预览后补填真实来源 |
| `GATE-E19` | 变更文档缺少或手写了 `<!-- provenance -->` 块 | `scripts/stamp-provenance.sh --all <CHG>` |
| `GATE-E29` | 执行主体含占位符或 L2/L3 四主体未彼此区分（亦含 E18/E31-E33） | 编辑 `00-governance.json`，保证 L2/L3 四主体互异 |
| `GATE-E43` | 尚未设置活跃变更指针 | `scripts/agent-gate begin <CHG>` |
| `GATE-E46` | 交付文档（v5：`03-verify`/`05-delivery` / legacy：`04.5`/`05`/`06.5`/`09`）含占位符或空缺 | `scripts/agent-gate fix <CHG> --dry-run` 或补全对应文档 |
| `GATE-E49` | 缺交付日志/闭合锚点（`05-delivery`/`09-changelog`）或 L2/L3 独立评审报告（`04-review`/`07`） | 补齐交付文档/闭合锚点并派发独立只读评审落盘 `04-review.md` |
| `GATE-E51` | 交付文档引用的 `REQ` 未回填至 `rtvm.json` / `01.5` | `scripts/agent-gate fix <CHG> --only rtvm` |
| `GATE-E60` | 交付文档项目总册行未以 `Pxx` 开头 | `scripts/agent-gate fix <CHG> --only masters` |
| `GATE-E66` | 未 `begin` 直接修改源码或存在未闭环高危债 | 先补全变更文档并执行 `scripts/agent-gate begin <CHG>` |
| `GATE-E68` | 代码提交信息未关联变更号（`E67` 为提交信息文件为空） | 使用 `type(scope): summary (<CHG>)` 格式提交 |
| `GATE-E86` | `00-intent.md` 缺少目录落位声明（legacy） | `scripts/agent-gate fix <CHG> --only intent_anchors` |
| `GATE-E163` | L2/L3 源码先于意图/规格提交到 Git DAG | 先提交 `docs/changes/<CHG>/01-brief.md`（或 `00-intent.md`）再提交源码 |
| `GATE-E164` | 暂存区或 CI diff 新增行命中明文密钥/Token（永不降级） | 移至环境变量，或测试假数据加 `agent-guard: allow-secret` |

## 2. 10 个核心运行时环境变量（其余收敛至 `.agent-governance.yml` `overrides:`）

> 非核心调优项（如 `review_round_limit`、`stage_gates`、`plan_strict`、`verify_cache`、`suite_mode`、`dim_probe`）统一收敛至 `.agent-governance.yml` 的 `overrides:` 段；环境变量覆写仍保持向后兼容，规则全集见 `scripts/agent-gate policy`。

| 变量名 | 用途 | 常见取值 |
|---|---|---|
| `AGENT_GUARD_ENFORCEMENT_MODE` | 运行时收紧执法严格度（仅允许收紧，不可降级 HEAD 锚定的 `strict`/`ratchet`） | `advisory` / `ratchet` / `strict` |
| `AGENT_GUARD_VERIFY_COMMAND` | 覆盖 `ci.verification_command` 测试命令 | 例：`npm test` / `pytest` |
| `AGENT_GUARD_CHANGE` | 指定当前变更 ID | 例：`CHG-172` |
| `AGENT_GUARD_MODEL` | 声明当前运行模型标识（实时适配窗口） | 由运行环境按需注入 |
| `AGENT_GUARD_SKIP_VERIFY` | 临时跳过停前测试（需在 09 登记理由） | `1` / `0` |
| `AGENT_GUARD_ALLOW_UNACCOUNTED` | 允许无活跃变更改动并记入摩擦账本 | `1` / `0` |
| `AGENT_GUARD_ALLOW_UNCONFIRMED` | 临时放行未确认门（需在 09 登记） | `1` / `0` |
| `AGENT_GUARD_ALLOW_NO_SHIFT` | 同会话继续交付豁免（需在 09 登记） | `1` / `0` |
| `AGENT_GUARD_ALLOW_CAUSAL_SKIP` | L2/L3 DAG 因果序应急豁免 | `1` / `0` |
| `AGENT_GUARD_FORCE_OS` | 覆盖平台检测（跨平台测试/兼容用） | `Darwin` / `Linux` / `MINGW64_NT` |

## v5 布局与遥测速查（v5.2.12）

- `scripts/new-change <CHG> --risk L0|L1|L2|L3`：v5 五核为**默认布局**——L0/L1 生成 `00-governance.json`/`01-brief`/`03-verify` + `rtvm.json`，L2/L3 再加 `02-design`/`04-review`/`05-delivery`；`--legacy-layout` 退回 14 件旧路径（与 `--v5`/`--core-layout` 互斥，`NC-E03`；`.agent-governance.yml` 显式 `layout: legacy` 同效）。
- `scripts/agent-gate reopen <CHG> [--reason <text>]`：显式重开已闭环变更（须重跑验证与独立评审）。
- `scripts/agent-gate policy --tier <Tier>` / `--code <GATE-E>` / `--hard-codes`：三分级**已接管运行时**（判据见下节）；`--hard-codes` 输出三口径硬门计数。
- `.agent-governance.yml` `static_checks`：秒级静态检查；失败回显命令输出；`on_staged: false` 不支持（fail-closed 拒绝）。
- E142 规模熔断的 `staged_loc` = **added + deleted 行数（churn）**，默认阈值 `AGENT_GUARD_MAX_STAGED_LOC=1500`、文件数 `AGENT_GUARD_MAX_STAGED_FILES=15`；超限须分批提交或 `scripts/agent-gate review-plan <CHG> --write` 生成绑定当前 CHG 与当前暂存 diff 的切片深审计划（无 python3 时不可用）；规模复核同时覆盖 `stop`/`ci`。
- `scripts/agent-gate metrics --summary [--json] [--report md|html]`：`doc_overhead_ratio`（活跃变更文档字节 ÷ 文档+非文档面变更字节）为**字节精确**；`engineering_finding_ratio`/`behavior_tc_ratio`/`escaped_defect_to_rule_rate` 仍为按活跃变更的 proxy（无数据时 `null`）。
- v5 布局的 `risk_level` 为**作者自述**；敏感面由 `check_staged_diff_guard`（E28）自动升档并与自述交叉校验；v5 与 legacy 在 E49/E85/E50/E51/E44/E46/E59/E82/E19 **同码同判**（`dp` 双名解析）。
- 版本锚：派生链 `docs/DEVELOPMENT_STANDARDS.md` 页脚 → 源仓 `resources/DEVELOPMENT_STANDARDS.md` → `SKILL.md` → `AGENT_GUARD_STANDARDS_VERSION=<x.y.z>`；全不可得时写 `0.0.0`（= 未知锚）：冷 holistic 校验按**武装**处理（fail-closed），其余版本锚定规则按存量豁免。

## Tier 三分级运行时速查（v5.2.12）

- 四档账本：`Tier0-Usage`（15 码，纯 CLI 参数校验，运行时仍硬阻断但排除出硬门三口径）/ `Tier1-AutoFix`（50 码，账本标可修，运行时仍硬阻断）/ `Tier2-HardBlock`（39 码）/ `Tier3-Retire`（58 码，站点降级为 WARN）。
- `gate_soft <code> <msg> [<site>]` 判据顺序：① denylist（`<code>` 或 `<code>@<site>`）→ 硬阻断；② `gate-policy.tsv` 第 11 列 tier；③ `Tier3-Retire` → WARN + `.agent-state/gate-friction.tsv`（kind=WARN）；④ 其它/未知 tier → 硬阻断（fail-closed）。
- 站点键 = 调用栈**首个非包装帧**（`die_eNN`/`e17_refuse`/`stage_gate_fail` 等包装不把多个调用点塌缩成同一键）；denylist 支持 `code@site` 细粒度加固。
- `scripts/agent-gate policy --hard-codes [--json]`：三口径硬门计数 `tier2_plus_denylist` / `unique_codes_with_die_site` / `physical_throw_sites`（均排除 `Tier0-Usage`）。
- `GATE-E01`（非 Git 仓库）归 `Tier0-Usage`：消除 `severity=hard` × `Tier3-Retire` 组合——纯 CLI 参数校验不再与降级档并存。

## 行为类与解析速查（v5.2.12）

- **行为类权威通道**：`rtvm.json` 行内显式 `behavior`（`true` / `false`）；语义通道降级为仅对无 `rtvm` 行的 REQ 生效；缺字段、非法取值与防低报一律 fail-closed；`rtvm import` 往返保 `behavior`。
- **RTVM 解析按全表头名定位**（`REQ` / `DES` / `TASK` 或 `T` / `TC` / `验证状态` 或 `状态` / `行为类` 或 `behavior` 或 `行为`），不按列序；v5、legacy、entry 三形态统一可解析；表头缺 `行为类` 列 → `rtvm import` / `check` fail-closed（旧 5 列表须补列）。
- **TC→断言映射机检**：`03-verify` / `04` 的每条 TC 须带 `cmd:` + 期望断言 + 实跑记录，并在 `## TC 落点清单` 声明恰好一条 `新增断言 <文件路径>` 或 `由既有断言 <文件:行号> 承担（断言名：<名>）`；`rtvm.json` 的 `status` 由机器回填；「计划声明了不存在的 TC」为机器可检。
- **双名唯一权威 `dp`**：按布局判定——v5 名仅在 `01-brief.md` 非空且 `00-intent.md` 不存在时命中；混合目录（v5 与 legacy 件并存）取 legacy 名（fail-closed）；`_ui_dp` 委托 `dp`，缺失即致命退出而非静默空转。
- **空 / 歧义变更目录**跑 `agent-gate fix` 直接 `rc=2` 拒绝（不再静默落 legacy 骨架），须先 `scripts/new-change`。
- **谓词写法**：gate lib 一律用进程替换 `<(…)`，不再用「生产者接管道再 `grep -q`」（管道形态实测 33/40 竞态失败，进程替换 0/40）。
