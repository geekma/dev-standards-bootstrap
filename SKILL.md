---
name: dev-standards-bootstrap
version: 4.18.1
description: 在任意代码仓库中一键初始化"全局软件开发与变更规范"体系（AGENTS.md 唯一入口 + 五道门禁 + 风险分级 + Agent 独立性矩阵 + PR/CI 兜底）。当用户说"给这个项目接入开发规范"、"初始化 dev standards"、"这个仓库还没有 AGENTS.md，帮我加上"、或新建项目/新仓库首次配置时使用。当前携带规范版本 v4.18.1，低于此版本即需升级。
---

# dev-standards-bootstrap

> **当前携带版本：v4.18.1**（与 `resources/DEVELOPMENT_STANDARDS.md` 页脚、`resources/STANDARDS_CHANGELOG.md` 顶部条目同源）
>
> **自查是不是最新版**：在本 Skill 目录执行 `git fetch --quiet && git log -1 --date=short --format='%h %ad %s'` 看本地副本是否落后；或比对仓库 README 的 `Standards Version` 徽章。低于上方版本号就该升级——对已接入的目标仓库说"更新 dev-standards-bootstrap"（步骤 4.5）。也可直接 `bash scripts/bootstrap.sh --check <目标仓库>` 看三处版本比对。

## 这个 Skill 做什么

把一套团队开发治理规范（文档先行、测试先行、五道门禁、四维追踪矩阵、Agent 角色独立性、分阶段专家评审（§2.2 九专家）、风险分级、防遗漏防跳过）**一次性**接入任意代码仓库。自 v3.67.0 起含**用户体验体系**：阶段 1 项目上下文包（10 域）+ UJ 用户任务、阶段 3 条件产物 `03.6-ui-spec.md`（`ui_change: true` 时必需）、阶段 4 用户旅程 E2E 阈值、阶段 8 产品可用性专家 UAT 阻塞门。自本版起含**评审智能**：评审必须装载项目背景与专业能力、先探测目标仓被打开的 Agent 客户端再选执行体、高成本模型必须由用户确认（`scripts/agent-gate review-plan`；契约=`resources/methodologies/review-intelligence.md`）。

`AGENTS.md` 是向 Agent 提供统一上下文的**上下文层**；可选的 `agent-gate` 在支持 Hook 的客户端写入前阻断，并由 Git / CI 对所有客户端兜底。装一次，以后每个新项目只需说一句"用 dev-standards-bootstrap 初始化这个仓库"。

## 何时触发

- 用户明确要求初始化/接入开发规范、AGENTS.md、变更管理流程
- 新建仓库、新项目第一次做工程化配置
- 用户提到"这个仓库还没有门禁 / 追踪矩阵 / Agent 分工机制"

## 执行步骤（两步交互式安装与升级，全场景通用）

1. **自动探测与推荐（只读零写入）**：用户只需提供仓库链接/本地路径，或直接说"帮我接入/升级规范"。Agent 先确认目标仓库路径（默认当前工作目录），再执行只读探测命令（绝不先改磁盘）：
   - 运行 `bash scripts/install.sh --from <Skill目录> --recommend <目标仓库>`（若本地尚无 Skill 副本，先按下方可验证路径克隆并 `--verify-sha256`）及 `--dry-run`。
   - **自动识别 3 类仓场景 + 3 档 Profile 默认推荐**：
     - **全新项目**（未接入且源码 ≤15 / 提交 ≤5）→ 默认推荐 **`solo-fast`**（`advisory` 模式，仅明文密钥 `GATE-E164` 与参数错强阻断，零摩擦试跑）；
     - **存量项目新装**（未接入且已有业务代码）→ 默认推荐 **`startup`**（`ratchet` 模式：存量历史仅告警、新变更严格阻断，复杂/合规仓则推荐 **`enterprise-audit`**）；
     - **老项目升级 Skill**（目标仓已有 `<docs>/DEVELOPMENT_STANDARDS.md`）→ 自动识别为 `--upgrade`（更新治理自有文件，原样保留用户 live 记录与既有 `profile` / `.agent-governance.yml`；先确认目标仓工作树干净，脏树拒绝升级）。
   - 同时执行 `scripts/install-hook-adapter --detect` 实时探测当前正在运行的 Agent 运行时（不针对单一 Agent 写死）。
   - 向用户输出一屏建议卡：**识别场景 + 推荐 Profile（三选一，标明默认推荐）+ 目标文件预览 + 检测到的运行时 Hook 方案**，等待用户一句确认（如"按推荐安装"或指定改用某档）。
2. **检测已有文件，避免覆盖**：目标已存在 `AGENTS.md` 或 `<docs>/DEVELOPMENT_STANDARDS.md` 时，先展示版本 / diff 差异，再询问是合并、追加新增章节，还是保留原文件仅追加一行引用。
3. **一键执行写入与运行时动态接线**——用安装器，不要手工逐条复制：

   ```bash
   # 全新/存量新装与老项目升级同一条命令（默认自动分析仓场景并推荐/应用最佳 Profile，无需手传参数）
   bash scripts/install.sh --from <Skill目录> --verify-sha256 <目标仓库>
   # 如用户确认覆盖推荐档位，可显式追加 --profile solo-fast|startup|enterprise-audit
   ```

   - 若当前运行中的 AI 客户端**不默认读取根目录 `AGENTS.md`**（例如使用独立入口/规则文件如 `GEMINI.md`、`.cursor/rules/dev-standards.mdc`、`.windsurfrules`、`.github/copilot-instructions.md` 等），安装或升级时传入 `--entry-file <相对路径>`（或由运行时环境变量自动识别），安装器会动态生成/同步带标记的薄指针文件（`@AGENTS.md`），后续 `--upgrade` 自动跟随更新、`uninstall-standards` 自动清理，且**绝不覆盖**用户自写内容。

   - 安装后由当前运行的 Agent 实时执行 `scripts/install-hook-adapter --print-contract` 并对照自身运行时动态创建/更新薄接线，再跑 `scripts/install-hook-adapter --verify-wiring <path>` 自证（确无仓级 Hook 能力时自动保留 Git hooks + CI 兜底）。
   - **可验证安装路径（推荐）**：先克隆或钉住 tag 后核验 `SHA256SUMS` 并用 `--dry-run` 预览，确认后再落盘：
     `git clone https://github.com/geekma/dev-standards-bootstrap.git && bash dev-standards-bootstrap/scripts/install.sh --from ./dev-standards-bootstrap --verify-sha256 --dry-run <目标仓库>`（确认预览无误后去掉 `--dry-run` 执行安装；支持 `--profile solo-fast|startup|enterprise-audit|auto`；目标仓已接入时自动转为升级）。如确需在线拉取，可显式钉住 `--ref vX.Y.Z` 与 `--verify-sha256`（不推荐无校验直接 `curl | bash`）。要把 **Skill 本体**装进 AI 客户端（而非装进目标仓）：`scripts/install.sh --as-skill <客户端|all|落点路径>`——以 symlink 注册进客户端技能目录（fail-closed；与安装/升级模式互斥），装完重载或重开会话生效；也可不跑命令，直接对 Agent 说"从 geekma/dev-standards-bootstrap 把本 Skill 装进你的技能目录"；或走通用 store `npx skills add geekma/dev-standards-bootstrap -g`、Claude Code 插件（`claude plugin marketplace add geekma/dev-standards-bootstrap` + `claude plugin install dev-standards-bootstrap@geekma-dev-standards`）——路由清单以 README 快速开始为唯一权威。
   - `--all` 是"用户说初始化"的**一条完成路径**（默认全量自动注入）；`--dry-run` 可在 `--all`/`--upgrade` 下做无副作用预览（零落盘输出 `[dry-run]` 计划）。分层 flag（`--core` / `--claude` / `--ci` / `--guard` / `--pipeline`）**只在用户明确要求最小化安装或排障时**使用。
   - **各层的精确文件清单以 `bash scripts/bootstrap.sh --help` 为唯一权威源**，本文件不复制——同一份清单维护两处必然腐烂。
   - 安装器**幂等**、**失败即拒绝（fail-closed）**、目标已有不同内容时展示 diff 并要求 `--force` 才覆盖——这是"检测已有文件、绝不静默覆盖"红线的机器化兜底。`--all` 还会**自动接线**（`core.hooksPath` / 客户端适配器 / 验证命令探测），零手工。
   - **核心层**：跨文档审计 `<tests>/audit-docs-consistency.sh`（**G1–G16** + A 组盖章互证；逐组定义以脚本头注释为唯一权威、`resources/AGENTS.md` 锚点表为人类索引；`--only-fail` 只打 FAIL 与空转声明）、`03.6-ui-spec.md` 为条件产物（`ui_change: true` 时必需，v3.67.0）、`METHODOLOGY.md` + `methodologies/`（6 册：`development` / `data-structures` / `state-trigger-audit` / `expert-capabilities` / `project-masters` / `review-intelligence`）、项目总册骨架 `<docs>/templates/project/`、阶段手册 `<docs>/STAGE_PLAYBOOK.md`、文档地图 `<docs>/README.md`、条款注册表 `<docs>/CLAUSE_REGISTRY.md`。
   - **强制包层**：Git Hook 三闸门（`pre-commit`/`pre-push`/`commit-msg`）、`<scripts>/agent-gate`（含 `preflight` 预检、`start`/`advance`/`next [--json]`/`fix`/`record-red`/`record-green`/`escape`/`mutation-spot`/`doctor [--live --arm|--verify] [--json]`、`runtime-profile`、`seed-context`/`confirm-context`/`brief`/`dispatch --pack`/`docs-snapshot`、`review-models --draft|--verify`、`metrics [--summary] [--json]` 度量；支持 `.agent-governance.yml` `enforcement.mode: strict|ratchet|advisory` 渐进执法，其中 `GATE-E164` 明文密钥拦截与 CLI 参数错永不降级，L2/L3 受 `GATE-E163` Git DAG 因果序门约束，`AI-LAZY` 发非阻断软告警）、`<scripts>/session-gate.sh` + `<scripts>/install-hook-adapter`（按客户端自适应接线）+ `<scripts>/install-ci-adapter`（非 GitHub CI 与分支保护动态契约）、`<scripts>/behavior-extract.sh` + `<scripts>/ui-probe.sh` + `<scripts>/evidence-round.sh` + `<scripts>/shard-sum.sh`、评测资产（`eval-cases`/`eval-rescore`，实验性）、阅读包生成器 `<scripts>/generate-reading-pack.sh`（按变更类型从条款注册表生成阅读切片，v3.46.0）、`.agent-governance.yml`、`.github/workflows/agent-governance.yml`、治理自测 `<tests>/run-tests.sh`、轻量冒烟 `<tests>/governance-smoke.sh`、G-ENV 环境等价检查 `<tests>/fresh-clone-check.sh`（E153 的执行件；`lib-json.sh` + `lib-gate-cold.sh` 随 `agent-gate` 同层下发）。**精确清单与版本标记以 `bash scripts/bootstrap.sh --help` 为唯一权威**，本节只给能力地图。
   - **缺陷文档组**模板为**六件套**（`bug-diagnosis.md` / `bug-impact.md` / `bug-test-plan.md` / `bug-matrix.md` / `bug-config.md` / `bug-tasks.md`），落 `<docs>/bugs/_templates/`；编码记录模板 `coding-record.md` 在变更起编时落 `<docs>/changes/<变更号>/04.5-coding-record.md`。
   - **变更起编时**（非安装期）再从模板生成 per-change 产物：`00-intent.md` → `<docs>/changes/<变更号>/00-intent.md`、`governance-state.json` → `00-governance.json`（须由用户/编排者填真实风险等级与执行主体）。同一天的多个 L0/L1 变更可改落 `<docs>/changes/BATCH-YYYYMMDD/`（见「变更批次」节）。00-intent 必填目录落位声明（GATE-E86），非 L0 的 00.5 沟通稿须含五要素锚点（v3.60.0，权威见 DS §1.1/§2.17.2d）。入口八件之外，**`01.5-rtvm-matrix.md` 由 `new-change` 脚手架一并生成**（占位行不豁免填写：spec/design/tasks/testplan 各自交付时回填对应维度，阶段门机检），**`03.6-ui-spec.md` 为条件产物**——`01-spec` 声明 `ui_change: true` 时必需（v3.67.0）；**形状件 05/07/09**（v3.70.0 CHG-045）同落 `templates/entry/`——DS 对应节的模板形状唯一权威，作者按交付阶段复制。
4. **仍需用户在托管平台完成的事**（安装器会打印指引，但改不了平台设置）：把 `agent-governance` 与项目测试设为 Required Check、禁止直推受保护分支、为 L3 配置 CODEOWNERS / 人工审批。本地 Hook 可被绕过——**受保护分支的 CI 才是跨客户端的最终信任边界**。

4.5 **Skill 版本更新**（用户说"更新 / 升级 dev-standards-bootstrap"，或检测到目标仓规范页脚版本低于本 Skill 携带版本）：

   - 先确认目标仓库工作区干净：**有未提交改动时 `--upgrade` 直接拒绝**（`--force` 可强制；git history 即升级备份）。
   - 执行 `bash scripts/bootstrap.sh --upgrade <目标仓库>`：治理自有文件（规范 / 方法论 / 模板 / 脚本 / hooks / workflows / tests）更新到携带版本（含存量 `v3.90.0+` 仓库平滑升级，自动生成 `.agent-state/runtime-profile.json`，支持 `--dry-run` 预览与 `--rollback` 回滚 `.agent-state/upgrade-snapshots/<id>`）并打印版本迁移摘要；**live / 用户文件不动**（`bugfix-log.md`、`06-delivery-summary.md`、`06.5-deployment-config.md` 的累积记录与 `.agent-governance.yml` 的用户配置原样保留）；随后自动接线重跑。
   - 回执：版本迁移 + 实际更新文件清单 + live 未动清单 + 新版本 CHANGELOG 要点（`<docs>/STANDARDS_CHANGELOG.md` 顶部条目）。
   - **"这一版升级后要补什么"以 `MAINTAINER.md` §7 为准**（源仓维护者文件，不随 Skill 下发——目标仓以 `STANDARDS_CHANGELOG.md` 各行「回填义务」列为准，随规范下发）；本文件**不列举**历史版本的补复制动作——那是会过时的信息，列举即违反官方"正文不得含时效性信息"。

5. **初始化第一个功能目录骨架**（可选，询问用户是否现在就开始第一个变更）：若用户已有具体功能，按规范 §1.1 在 `<docs>/<feature>/` 下创建空的 `01-spec.md` 骨架（仅标题与章节占位，**不臆造需求内容**）；变更管线入口 `00-intent.md`（§2.17）同样只创建骨架。

6. **完成后回执**：列出本次实际写入 / 跳过的文件清单、启用的客户端适配器、以及仍需用户在托管平台配置的 Required Checks。**不得声称"所有工具均在改前强制受控"**——应说明 `AGENTS.md` 是上下文层，受保护分支的 CI 才是最终信任边界。若装了管线自动化，提示 `scripts/agent-gate metrics [--summary] [--json]` 可输出管线度量（§2.17.5，仅作观察，不替代 DoD）、`scripts/agent-gate doctor [--json]` 可一键只读自诊、`scripts/friction-report.sh` 可统计摩擦趋势，且 `scripts/mcp-governance-server.sh` 提供零依赖只读 MCP stdio 包装；按需可用 `scripts/agent-gate baseline <变更号> [--write]`（P0-0 五数基线）与 `tc-index <变更号> [--write]`（P1-2 三源 TC 索引）。**自适应判定默认在 `begin` 自动产出**（`scripts/agent-gate plan <变更号> [--explain|--dry-run]`，结果写 `00-governance.json` 的 `decision` 并由 `stop/preflight` 消费）；**判定默认不是判决**：AI 必须把判定卡（建议节 / 预计秒数 / 覆盖缺口 / 风险）展示给用户并给三选一（采纳 / 升档 / 降档），用户选定后以 `AGENT_GUARD_SCOPE_CONFIRM='<用户>@<ISO>'` 重新 plan 落 `scope_confirmed`；AI 不得代替用户决定耗时动作。`status` 打印生效执法层与当前模型/窗口，换挡后用 `resume <变更号>` 从 handoff 续接，日常推进可用 `start` / `advance` / `next` / `fix`。模型与上下文窗口不由安装器写死：安装结束会按检测到的客户端打印该用的变量名（`AGENT_GUARD_MODEL_<RUNTIME>` / `AGENT_GUARD_CONTEXT_WINDOW_<RUNTIME>`），回执里提示用户按实际使用的模型自行声明；通用变量 `AGENT_GUARD_MODEL` / `AGENT_GUARD_CONTEXT_WINDOW` 优先，未声明时按保守窗口并告警。

## 路径根可配置

安装时可用 `--docs-dir <path>`（另有 `--scripts-dir` / `--tests-dir` / `--githooks-dir`）改目录根，如 `bash scripts/bootstrap.sh --all --docs-dir doc <目标仓库>`。**不传即默认**（`docs`/`scripts`/`tests`/`.githooks`，零回归）；解析优先级：CLI flag > `AGENT_GUARD_<KEY>_DIR` > `.agent-governance.yml` 的 `paths:` > 内置默认。**四个根键只在 `paths:` 块内解析**——扁平同名键（如 `profile.tests`）是画像元数据，不当作根。非默认根会同步写入 yml `paths.*`（`change_root`/`bugs_root` 仅当仍是内置默认才派生，显式 pin 打 NOTE）并**改写模板内部路径引用**——门禁按配置找文件，落点错位即静默假绿。**只有目录根可配置**：契约名（AGENTS.md 文件名、gate 落点名、变更 15 件产物名、缺陷六件套名、required-check 名）与 `.github/` 位置刻意不可配。

## Agent 自进化契约

本 Skill **允许派生**面向特定项目/Agent 优化的 Skill，**独立演进、不回收到本仓库**（源仓出现其副本或引用=第二份权威源，即缺陷）。派生方在 `SKILL.md` frontmatter 声明：

```yaml
agent_created: true
derived_from: dev-standards-bootstrap
derived_from_version: <派生时本 Skill 携带版本>
```

本 Skill 升级的**每一条**写入路径跳过携带 `derived_from` 的目录并打印 `derived (skip)`，**`--force` 不越过**（其语义是"覆盖内容不同的既有文件"，不是"覆盖别人派生的资产"）；`bash scripts/bootstrap.sh --derived-report` 只读盘点派生资产。完整机制见 DS §1.1。

## 文件溯源

**强制范围＝变更目录全部 `*.md`（`00-governance.json` 刻意不盖）＋缺陷六件套**，交付前：`scripts/stamp-provenance.sh --all <变更号>` + 对 `bug_ref` 绑定组 `--bug <BUG-id>`（命中扁平批次时块为 `bug: <BATCH-id>`+`batch_changes:`）；gate stop 逐一校验，缺一件不可交付。溯源块从运行环境读真值（git config/log、hostname、uname、date -u），**手写块过不了 `generated_by` 指向校验**；形状校验=块存在+四字段非空+ISO 时间。**不追溯既往**：只校验当前活跃变更，历史产物不得回填（六件套 `--bug` 存量补盖为用户裁定的例外）。写入幂等；`provenance.include_email: false` 脱敏；工具缺失降级 `unknown` 不编造。

## 会话内执法

执法点不只锚 commit：产物长期停在工作区时 pre-commit/CI 永不点火（本 Skill 源仓实证：CHG-071/BUG-040~055）。`scripts/session-gate.sh` 由客户端**会话事件**调用——`start` 默认跑增量审计（`--incremental`，支持 `--full` / `AGENT_GUARD_SESSION_AUDIT_FULL=1` 全量）亮存量红灯（落 `.agent-state/session-gate-last.md`）；`idle` 跑 stop 等价检查（软执法，`AGENT_GUARD_SKIP_VERIFY=1` 跳全量回归；无活跃变更但有源码改动=红灯"修完不留痕"）。**能力驱动动态适配（CHG-149/150/151/152，不穷举、不写死）**：在安装、升级或首次运行本 Skill 时，`scripts/install-hook-adapter` 按「当前进程环境 > 仓内配置（含 `.agents/hooks.json`）> PATH 回退」识别运行时（防止全局 PATH CLI 抢占；支持 `--offline`/`AGENT_GUARD_OFFLINE=1` 离线与 `--reprobe` 重探，带仲裁探测缓存）；对任意当前运行的 Agent，先执行 `scripts/install-hook-adapter --print-contract` 获取标准三事件契约（`SessionStart` / `PreToolUse` / `Stop`），由当前 Agent 对照自身客户端官方 Hook 文档动态生成薄接线，再用 `scripts/install-hook-adapter --verify-wiring <path>` 完成语法（含零依赖 JSON 校验）与实际 `scripts/` 脚本在位自证；跨工作区场景另提供 `--print-global-contract` 输出用户级路由 Hook 契约（按目标仓 `.agent-governance.yml` `paths.scripts` 路由到对应 `agent-gate`）；确无仓库级 Hook 能力时才降级为 Git hooks + CI。非 GitHub CI（GitLab/Gitea/Woodpecker/Jenkins 等）通过 `scripts/install-ci-adapter --detect / --print-contract / --print-branch-protection-contract / --verify-wiring` 动态生成并自证；技术栈扩展名、Monorepo `scopes:` 与 `.agent-review-models.json` 分别通过 `bootstrap --print-profile-contract / --verify-profile` 与 `scripts/agent-gate review-models --discover / --verify` 动态配置与零依赖校验。**适配器契约（探测→文档→候选→真加载验证、失败码 ADAPTER-E11/E12/E13/E14）的唯一权威是 `resources/templates/install-hook-adapter` 头注释**。

## 变更批次（同日合并）

**同一天**的多个 **L0/L1** 变更**默认共用** `<docs>/changes/BATCH-YYYYMMDD/`（v3.24.0 默认化）：

- **只有目录被放宽**，产物文件名一字不改；同批变更用 `## <变更号>` 小节锚点分开；**L2/L3 不得入批**（门禁按治理记录逐条拒绝）。
- **解析顺序与变更集合口径**（独立目录优先 → `AGENT_GUARD_CHANGE_DIR` → 批次；集合从 `00-governance.json` 的 `change_id` 读，**不从标题反推**）**唯一权威 = DS §1.1**。
- **闭环判定**（"文件存在"≠"本变更已关闭"，改为本变更自己的锚点小节；`metrics` 每变更一行；记录 ⊆ 锚点、风险 ∈ {L0,L1}、跨批次唯一）**唯一权威 = 审计 G7**。
- **治理记录格式无关**（任意合法 JSON 写法等价；读取器先压平再按顶层对象切分；记录须扁平）**唯一权威 = DS §1.1 与 `governance-state.json` 模板**。

## 治理自测怎么跑

`<tests>/run-tests.sh` 支持按变更选节（`-T auto` / `-T <节>`）、并行（`-j N`）、列节（`-l`）。**跑法分层的唯一权威**：目标仓见 `<docs>/AGENTS.md` 纪律 7，源仓见 `MAINTAINER.md` §3。一句话：改文档/模板/单脚本用 `-T auto`，只有改被测核心（`agent-gate` / `run-tests.sh` / `.agent-governance.yml`）才全量且收口一次。

## 红线

- **不覆盖**用户已有的、内容不同的 `AGENTS.md` 或 `DEVELOPMENT_STANDARDS.md`，一律先展示差异再询问。（`--upgrade` 模式例外：目标仓已确认干净树后，治理自有文件更新到携带版本；live 文件清单永远跳过。）
- **不臆造项目特定内容**（技术栈、构建命令等）——`resources/AGENTS.md` 是通用治理规范，不含具体项目的构建 / 测试命令。如需补充，写入后提示用户自行在 `AGENTS.md` 末尾补"项目速览"小节（Dev environment / Build & Test 命令；可选补"方法论偏好"与"专家扩展"行，供 §2.2 专家能力卡自适应，本 Skill 不代为编造）。
- **不在多个工具专属文件里复制规范正文**；工具专属文件只允许引用同一个 `scripts/agent-gate`，不得分叉校验逻辑。
- 写入本仓库或目标仓库的任何文件后，**必须用 shell 级磁盘验证**（`grep -c` / `wc -l` / `git diff --stat`）确认落盘——禁信编辑工具的"成功"返回、禁用 Read 工具验证落盘（缓存）；上下文被压缩后以磁盘与 git 状态为唯一权威。细则与依据同 `resources/AGENTS.md` 红线。

## 版本同步

- **当前携带版本 v4.18.1**（见规范页脚，页脚是唯一权威源）。
- **版本号三载体**：frontmatter `version:`、`description` 尾注、正文顶部横幅——升级规范时**页脚 + 三处一起改**，漏改即审计红；平台事实论证（frontmatter 无 `version` 字段等）以 `MAINTAINER.md` §6 为权威（源仓维护者文件，不随 Skill 下发，目标仓无此文件），本文件不复述。
- **改本 Skill 本身的人**（改脚本 / 改规范 / 改模板 / 动断言）请读 **`MAINTAINER.md`**（源仓维护者文件，不随 Skill 下发，目标仓无此文件）：文件角色表、改哪里必须同时改哪里的联动表、两道自测试的用法与顺序、断言数生成器、审计的 PART A/B 分区、逐版本升级推送清单。**装规范的人不需要读它。**
