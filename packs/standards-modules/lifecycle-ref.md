<!-- dev-standards-bootstrap:standards-module -->
# 专项规范扩展包：生命周期细则、总册与检查清单参考（lifecycle-ref）

> 归属：`packs/standards-modules/lifecycle-ref.md`（由 `DEVELOPMENT_STANDARDS.md` 微内核按需挂接；未启用时不落盘目标仓）

## 1. 编号、目录与总册详则（§1 / §1.3 / §2.14 / §2.15）

- **路径根与不可配置项**：`docs/`、`scripts/`、`tests/`、`.githooks/` 可在 `.agent-governance.yml` `paths:` 段配置（`AGENT_GUARD_<KEY>_DIR` > `paths:` > 默认）；`.github/` 与契约文件名（`AGENTS.md`、`scripts/agent-gate`、变更产物名、缺陷六件套、`agent-governance`）不可改名。
- **标准升级日志与派生资产**：`STANDARDS_CHANGELOG.md` 归 Skill 所有，目标仓本地历史写 `09-changelog.md` 与 `bugfix-log.md`；派生 Skill 须在 `SKILL.md` frontmatter 声明 `agent_created: true` 与 `derived_from: dev-standards-bootstrap`，安装/升级均自动跳过（`derived (skip)`）。
- **文件溯源**：变更目录全部 `*.md`（`00-governance.json` 除外）与缺陷六件套必须由 `stamp-provenance.sh --all <CHG>` 盖章（禁手写，时间戳幂等不动点）。
- **变更与缺陷批次**：当天首个 L0/L1 建 `BATCH-YYYYMMDD/`，后续同日 L0/L1 以 `## <ID>` 锚点并入（UTC 日）；L2/L3 必须独立目录（GATE-E86）；缺陷六件套同样按天扁平入批（`docs/bugs/BATCH-YYYYMMDD/`）。
- **项目级总册（P00–P12）**：核心默认保留 3 核活索引（`P02`/`P10`/`P11`），全量 13 册见 `--pack enterprise-masters`；`09` 逐册勾选 P00–P12 十三行（P10 无条件 `[x]`），实文修改处追加 `> 变更注记 CHG-xxx（日期）：<摘要>` 并在 `docs/project/reviews/` 留逐册配对评审。
- **防生长元规则**：新增条款入册须同步声明归属机制、主责环节、合并或取代的既有条款，L2+ 评审执行同机制+同触发面合拢审计，正文写规范句而不堆出生证明。

## 2. 分阶段产物与管线扩展细则（§2.5 / §2.16 / §2.17）

- **阶段 1–10 详表**：阶段 1（`01-spec.md` + `00.5` 沟通确认）→ 阶段 2（`02` 三维影响 + 延伸发现 + 历史相似检索 + 隐式链路三向遍历）→ 阶段 3（`03` DES/≥2 候选对比/既有范式关系 + `03.5` 任务与派发五标签 + 条件 `03.6`）→ 阶段 4（`04` 十一类覆盖维度矩阵 + SC≥80%/L3≥90% + 否定测试抽查）→ 阶段 5（源码 `CHG-xxx`/WHY + `04.5`）→ 阶段 6（缺陷六件套 + 根因七要素 + 同族推演 + `bugfix-log.md` 双登记）→ 阶段 7（`05` 新批次四要素 + `run-and-stamp.sh` 签名回执）→ 阶段 8（`07` 发现处置/来源/超限 + 五方验收）→ 阶段 9/9.5/9.6/10（`09` + `01.5`/`rtvm.json` + 总册 + `06` + `handoff.md`）。
- **防遗漏七红线（§2.16.6）**：①逐项引用核对；②缺失即未完成；③禁止静默降级/跳过；④禁止「部分执行当全部执行」；⑤预算不足显式声明；⑥完成声明三要素（风险+DoD+未完成后续）；⑦复核义务。
- **管线自动化与五道交付门**：`new-change` 两段式骨架派发；无状态 `--stage spec|design|testplan` 与 `session-gate check` 无账拦截；`G-ENV`（`fresh-clone-check.sh`，E153）、`G-CORE`（`red_repro:`/`green_after:`，E150）、`G-IND`（`verification_owner != implementation_owner`，E151）、`G-SCOPE`（E152）、未验证 REQ 清单（E154）；`agent-gate metrics` / `plan-check` / `policy` / `rtvm` / `doctor` / `review-plan`。

## 3. 文档更新语义（§2.15）与反模式全表（§5）

- **四类更新语义**：只追加（`00-intent`/`00.5`/`01`/`04.5`/`05` 批次/`06.5` 配置行/`07` 追加节/`bugfix-log`）；活文档改状态或正文并可追溯（`01.5`/`03`/`03.5`/`06`/`P00–P12`）；时点快照不可改写（`02`）；创建后/闭合后完全不可变（`00-governance.json`、已闭合 `09-changelog.md` 条目、已登记 `BUG` 目录）。
- **完整检查清单与反模式**：唯一权威在微内核 `DEVELOPMENT_STANDARDS.md` §3（归档逐字复制至 `09`）与 §5 核心反模式表。
