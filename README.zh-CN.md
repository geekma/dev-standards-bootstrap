<!-- markdownlint-disable MD033 MD041 MD013 -->
<div align="center">

# dev-standards-bootstrap

### 一条指令，为任意仓库接入「不靠 AI 记忆」的可验证工程治理与质量门禁

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![CI](https://github.com/geekma/dev-standards-bootstrap/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/geekma/dev-standards-bootstrap/actions/workflows/ci.yml)
[![Standards Version](https://img.shields.io/badge/规范版本-v4.21.0-green.svg)](resources/DEVELOPMENT_STANDARDS.md)
[![AGENTS.md](https://img.shields.io/badge/Entry_Point-AGENTS.md-orange.svg)](resources/AGENTS.md)
[![PRs Welcome](https://img.shields.io/badge/PRs-welcome-brightgreen.svg)](../../pulls)

[English](README.md) | [中文](README.zh-CN.md) | [5 分钟上手](LITE_START.md) | [速查卡](QUICK-REFERENCE.md) | [更新日志](resources/STANDARDS_CHANGELOG.md)

</div>

`dev-standards-bootstrap` 是一个 **Agent 技能**（也是零外部依赖的普通 Git 仓库，兼容任意 AI 编程客户端）：将所有 Agent 必读的 `AGENTS.md` 唯一入口、五道硬质量门禁、RTVM 全链路追踪与 Git/CI 兜底注入任意项目——**把约束落到磁盘与确定性门禁上，而不是赌模型上下文记忆**。

---

## 为什么需要它

生产实测表明（[arXiv:2608.22752](https://arxiv.org/abs/2608.22752)）：对话压缩一轮后安全规则仅存 **53%**，五轮后跌至 **10%**；[AgentRx](https://arxiv.org/abs/2602.02475) 也证明只有互斥分类与证据锚定才能让根因分析可靠。基于 11 个真实工作会话（单日最高 93.9M tokens）的交叉核对（[完整分析](能力对比分析.md)），本体系带来可衡量的工程收益：

| 痛点场景 | 无治理（靠 Prompt / 记忆） | 接入 `dev-standards-bootstrap` 后 |
|---|---|---|
| **需求与设计对齐** | 边聊边改，上下文一压缩就丢意图 | 文档先行门禁（`begin`），未落盘意图/规格禁止写源码 |
| **测试真实性** | AI 口头宣称“测试已过”或偷偷删断言 | 先红后绿证据闭环 + `GATE-E160` 拦截测试弱化 |
| **跨会话 / 多人交接** | 换个会话从零失忆重启 | 状态落盘 `docs/changes/` 与总册（3 核 + 10 册 `--pack enterprise-masters`），SDLC 贡献平均 **44%** |
| **缺陷复发** | 同类 Bug 反复修六次 | `bugfix-log.md` + **同族推演**强制扫查，达标率 **~59% → 100%** |

> **证据与数据边界**：上表基于 11 个真实工作会话的分析师编码核对（非对照实验）；所有遥测仅本地写入 `.agent-state/` 或由本地 git 历史派生，**零外发**。

<p align="center">
  <img src="screenshots/token-counter-93m-per-day.png" alt="Token 计数器：单日 93.9M tokens，七天 192.6M" width="360">
  <img src="screenshots/standards-bloated-879-lines.png" alt="Agent 接到任务后先 wc -l docs/DEVELOPMENT_STANDARDS.md 并 ls docs/" width="480">
  <br>
  <sub>实战记录：单日近亿 Token 产出下，代码生成已不是瓶颈，流程失控才是；规范必须活在磁盘上而不是对话上下文里。</sub>
</p>

---

## 快速开始

覆盖 **安装 → 升级 → 卸载** 完整生命周期，兼容 macOS / Linux / Windows Git Bash，且**运行时动态适配当前 Agent（不写死单一客户端）**。

### 安装

以下 **3 种方式彼此独立、任选其一**，均自动识别「全新项目 / 存量项目新装 / 老项目升级」：

#### 方式 1：直接丢链接给任意 AI（推荐，零命令、全场景智能交互）

在目标仓库打开你的 AI 编程工具，直接发送：

> "用 `https://github.com/geekma/dev-standards-bootstrap` 初始化或升级这个仓库：先分析项目复杂度并推荐一档 Profile，用 `--dry-run` 预览后按当前运行时动态配置 Hook。"

AI 会先运行只读分析并给你一屏建议，**你只需确认一句**即可自动完成落盘与当前客户端实时接线。

#### 方式 2：通过 `npx` 通用 Skill Store 注册（一次注册，多仓复用）

```bash
npx skills add geekma/dev-standards-bootstrap -g
```

注册后，在任意新/老仓库对当前 AI 说一句：*"用 dev-standards-bootstrap 初始化/升级这个仓库"* 即可。

#### 方式 3：本地可验证脚本直装（无需注册 Skill，适合 CI 与离线）

```bash
git clone https://github.com/geekma/dev-standards-bootstrap.git ~/.dev-standards-bootstrap/dev-standards-bootstrap

# 1) 只读分析当前仓复杂度 + 零写盘预览
bash ~/.dev-standards-bootstrap/dev-standards-bootstrap/scripts/install.sh --from ~/.dev-standards-bootstrap/dev-standards-bootstrap --recommend --dry-run .

# 2) 校验 SHA256SUMS 后一键安装或升级（默认自动分析当前仓并匹配最佳 Profile）
bash ~/.dev-standards-bootstrap/dev-standards-bootstrap/scripts/install.sh --from ~/.dev-standards-bootstrap/dev-standards-bootstrap --verify-sha256 .
```

**3 档预设 Profile 自动识别规则**（默认自动分析当前项目并应用，**无需手动传参**；仅需覆盖时用 `--profile` 或改 `.agent-governance.yml` 的 `governance_profile:`）：

| 档位 | 等价执法模式 | 自动推荐场景与说明 |
|---|---|---|
| `solo-fast` | `advisory` | **全新项目 / 个人试点**（≤15 源码且 ≤5 提交）：非安全门仅告警并记入摩擦日志；`GATE-E164` 明文密钥仍硬阻断 |
| `startup` | `ratchet` | **存量项目新装**（默认中大型业务仓）：自动写入 `ratchet_since` 日期，存量历史告警、新建变更严格阻断 |
| `enterprise-audit` | `strict` | **大型 / 高合规仓库**（≥150 文件、含 `CODEOWNERS` 或 ≥3 个 CI）：全量 5 道门禁 + 独立复核 + L3 人类授权 |

> 更多上手细节见 [`LITE_START.md`](LITE_START.md)（5 分钟速通）与 [`QUICK-REFERENCE.md`](QUICK-REFERENCE.md)（Top-15 门禁修复与核心环境变量）。

### 升级

| 升级对象 | 命令 | 行为说明 |
|---|---|---|
| **已接入的目标仓库** | `bash ~/.dev-standards-bootstrap/dev-standards-bootstrap/scripts/install.sh --verify-sha256 .` | 自动探测并转为 `--upgrade`；脏工作树安全拒绝；**原样保留** `bugfix-log.md`、`.agent-governance.yml`、`docs/changes/**` 与本地改过的文件，支持 `--rollback` 回滚 |
| **本地 Skill 本体** | `npx skills update geekma/dev-standards-bootstrap -g` 或 `bash ~/.dev-standards-bootstrap/dev-standards-bootstrap/scripts/bootstrap.sh --self-update` | 仅更新本机 Skill 副本，不触碰任何业务仓库 |

### 卸载

随 `--guard` 下发一键卸载器（需在**目标 git 仓库内**执行；建议先加 `--dry-run` 预览，正式执行后卸载器会自删）：

```bash
scripts/uninstall-standards --dry-run   # 先预览将清理的文件
scripts/uninstall-standards             # 正式卸载
```

| 资产分级 | 卸载行为 |
|---|---|
| **可执行运行时件**（`agent-gate`、Hooks、`.agent-state/`、`governance.manifest.json`、`.dev-standards-manifest`） | **一律直接删除，含被改动者**（避免残留篡改门禁形成安全风险） |
| **托管模板件**（规范、模板、workflows、tests） | 安装器标记完好时删除；本地修改过的保留并提示 |
| **用户知识资产**（`AGENTS.md`、`docs/` 历史、`bugfix-log.md`） | **默认保留**；加 `--force` 时备份移动至 `.uninstall-backup-<时间戳>/` |

<details>
<summary>高级参数、自定义目录根、多客户端 `--as-skill` 与供应链说明（低频配置，按需展开）</summary>

- **自定义目录根**：默认 `docs/`、`scripts/`、`tests/`、`.githooks/`（`.github/` 平台强制固定）；可通过 `--docs-dir`、`--scripts-dir`、`--tests-dir`、`--githooks-dir` 覆盖。四个根键仅在 `.agent-governance.yml` 的 `paths:` 块内解析（扁平键如 `profile.tests` 仅作画像元数据）。`AGENTS.md`、门禁落点名、变更产物与缺陷六件套等契约名刻意不可配置。
- **分层、来源与显式覆盖**：支持 `--layer core|claude|ci|guard|pipeline` 按层安装（省略即 `--all`）、`--pack <名|all>`（如 `enterprise-masters`、`standards-modules`）、`--extras`、`--adapt-agent`、`--rules-dir <路径>`、`--skill-dir <路径>`、`--from <本地>`、`--repo <url>`、`--ref <分支或tag>`、`--profile solo-fast|startup|enterprise-audit|auto`、`--model-tier high|mid|low`、`--wizard [--answers t,c,m]`、`--entry-file <路径>`（非原生读 `AGENTS.md` 客户端动态桥接）；`--check` 做只读版本比对（有漂移退出 1）；你本地改过的文件会原样保留并报告或经 `--upgrade --merge` 安全三路合并（`--force` 可显式覆盖或越过脏树）；`--rollback [<id>]` 回退最近升级快照。
- **客户端技能目录手动链接（`--as-skill`）**：除 `npx skills` 外，可执行 `install.sh --as-skill <all|/path/to/skills/dev-standards-bootstrap>` 传入含 skill 名的完整链接路径创建 symlink（Windows 自动回退安全拷贝，含 `.dev-standards-skill-copy`），或通过插件市场配置（`claude plugin marketplace add geekma/dev-standards-bootstrap` / `claude plugin install dev-standards-bootstrap@geekma-dev-standards`）。检查版本可执行 `bootstrap.sh --check <目标仓>`。
- **供应链安全**：不建议未校验直接 `curl | bash` 拉取 `main`；远程拉取请钉住发布 tag 并开启校验：`curl -fsSL https://raw.githubusercontent.com/geekma/dev-standards-bootstrap/vX.Y.Z/scripts/install.sh | bash -s -- . --ref vX.Y.Z --verify-sha256`。根目录 [`SHA256SUMS`](SHA256SUMS) 由 `scripts/release.sh checksums [--check]` 维护。

</details>

---

## 兼容性与支持矩阵

### 支持的 AI 编码工具

`AGENTS.md` 是跨客户端通用的上下文层，而运行时 Hook 由 `install-hook-adapter --detect` 实时探测并动态适配，**永不对单一 Agent 写死**：

| 客户端类型 | 代表工具 | 接入机制 | 运行时动态适配方式 |
|---|---|---|---|
| **支持仓级 Hook 的 Agent** | Claude Code、OpenCode、Cursor 等 | `AGENTS.md` + 仓级 Hook + Git/CI | `install-hook-adapter --print-contract` 动态生成薄接线并 `--verify-wiring` 自证 |
| **原生读 `AGENTS.md` 的 Agent** | Codex、Windsurf、Gemini CLI、Antigravity、Qoder、Trae | `AGENTS.md` + Git Hooks + CI | 不伪造客户端私有配置，自动由 `pre-commit`/`commit-msg`/CI 强校验 |
| **使用独立入口文件的 Agent（非原生读 `AGENTS.md`）** | `CLAUDE.md`、`GEMINI.md`、`.cursor/rules/*.mdc`、`.windsurfrules`、`.github/copilot-instructions.md` 等 | 动态薄入口桥接 → `AGENTS.md` | 安装/升级按当前运行时或 `--entry-file <路径>` 动态生成/同步 `@AGENTS.md` 指针；用户自写文件绝不覆盖，卸载自动清理 |
| **无客户端 / CI-only** | GitHub Actions、GitLab/Gitea/Jenkins 等 | Git Hooks + CI 适配器 | `install-ci-adapter --detect` 动态输出 CI 与分支保护契约 |

### Windows 支持矩阵

| 环境 | 支持级别 | 说明 |
|---|---|---|
| macOS / Linux（Bash 3.2+） | 完整支持 | 主参考运行时（`/bin/bash 3.2.57` + POSIX 工具链） |
| Windows WSL2 | 完整支持 | WSL2 内原生 Linux Bash |
| Windows Git Bash / MSYS2 | 支持（`windows-latest` CI 冒烟） | `.gitattributes` 强制 LF；自动导出 `MSYS_NO_PATHCONV=1`；`--as-skill` 自动回退安全拷贝；`has_real_python3` 规避商店占位 `python3.exe`（注意 MSYS2 `fork()` 慢于 POSIX） |
| Windows CMD / PowerShell | 不直接支持 | 请在 Git Bash 或 WSL2 中执行 |

---

## 工作原理与核心能力

### 核心能力一览

| 能力域 | 核心机制 |
|---|---|
| **交付与质量门** | `E153` 新鲜克隆收据、`E150` 先红后绿、`E151` 验证人≠实现人、`E152` 范围预算、`E154` 未验证 REQ 清单、`GATE-E163` 因果 DAG 序、`GATE-E164` 明文密钥拦截（永不降级） |
| **RTVM + 一次变更一组文档** | `REQ→DES→TASK→TC` 全链路闭环；每次变更新开 `docs/changes/<CHG>/`（满足**最低文档集八类映射**，含 `04.5-coding-record.md`），携带全局唯一 `change_uid` |
| **缺陷六件套与同族推演** | `bugfix-log.md` 索引 + `docs/bugs/BATCH-YYYYMMDD/`；强制**同族推演**与互斥根因分类，未做同族扫描直接拒绝 |
| **渐进执法与模型分级** | `enforcement.mode`（`strict\|ratchet\|advisory`）、`init --wizard`（3 问题 + 默认 7 天 `advisory` 观察期）、`model_tier`（`high\|mid\|low`——`low` 自动切 `AGENTS.lite.md` 与 ≤2 KB 单步 `next --json`）、`agent-gate fix` 6 规则、`doctor [--live] [--json]`、`metrics [--summary] [--json]` |
| **生态分工与证据导出** | 工具链定位：`BMAD / Spec Kit`（规格/任务真源）→ `Superpowers`（执行引擎）→ `dev-standards-bootstrap`（门禁/证据/RTVM/豁免）；`install-ci-adapter --diagnose-github \| --fix-pr`（Actions/CODEOWNERS/Rulesets）；`agent-gate export --format sarif\|json\|csv`（聚合 SBOM/SAST/Secret 信号） |
| **可观测与标准扩展** | `scripts/friction-report.sh`（摩擦趋势 + Top-3 占比）、零依赖只读 `extras/mcp-governance-server.sh`（`--extras` 安装）、`ui-probe`、`mutation-spot`、L3 `release_authorized_by` 人类授权、`commit-msg attribution gate` |
| **方法论与跨文档审计** | `METHODOLOGY.md` + `methodologies/`（含 `state-trigger-audit` 三向遍历）；`audit-docs-consistency.sh` 运行 **G1–G16** 一致性审计 |

### 事件驱动自动化与手动边界

装好之后门禁由事件自动触发，**日常无需手工调用**：

| 触发时机 | 自动执行内容 |
|---|---|
| Agent 修改源码前 | 客户端 pre-write Hook 校验活跃变更与治理状态 |
| 本地提交时 | `pre-commit` / `commit-msg` 校验暂存产物、密钥（`GATE-E164`）与变更归因，并自动加盖环境溯源块（`stamp-provenance.sh`） |
| 源码改动后回合结束 | stop Hook 校验 `04.5-coding-record.md` 溯源、真实测试输出与含 ReAct Observation 的 `09-changelog.md` |
| 会话开始 / 空闲 | `session-gate.sh` 跑增量审计并提示存量缺陷处理选项 |
| 打开 PR 时 | GitHub Actions / CI 重跑产物校验与**项目真实验证命令**（从项目布局自动探测，防 PR 内篡改 yml） |
| **唯一手动步骤** | 在托管平台将 `agent-governance` 设为受保护分支的 **Required Check**（脚本无法代改平台权限） |

<details>
<summary>常用手动排查命令与治理细节（按需展开）</summary>

- **日常命令**：`scripts/agent-gate init --wizard|start|advance|next --json|fix --dry-run|status --json|doctor|metrics --summary|policy|rtvm|plan-check|export --format sarif|plan|resume|baseline|tc-index|review-models --draft` + `scripts/run-and-stamp.sh`
- **同日变更批次（v3.18.0+）**：当天**首个 L0/L1** 变更/缺陷**即建** `BATCH-YYYYMMDD/`，后续同日 L0/L1 以锚段并入；**L2/L3 必须独立目录**。缺陷六件套默认按天入扁平批次。
- **执行侧纪律 & 自进化**：`AGENTS.md` 内置**十五条**资源纪律；声明 `derived_from: dev-standards-bootstrap` 的派生 Skill 在升级时自动跳过（`bootstrap.sh --derived-report` 可盘点）。

</details>

### 五道质量门禁与风险分级

```
[ 门禁 1: 文档先行 ] ─▶ [ 门禁 2: 测试先行 ] ─▶ [ 门禁 3: 证据闭环 ] ─▶ [ 门禁 4: RTVM 追踪 ] ─▶ [ 门禁 5: 独立验证 ]
```

| 风险等级 | 判定依据 | 独立性要求 | 跨模型厂商 | 人类授权 |
|---|---|---|---|---|
| **L0** 极低 | 文档、注释、格式化等无逻辑改动 | 角色可合并 | 不要求 | 无 |
| **L1** 低 | 非核心模块、无对外接口 | 独立子任务 | 不要求 | 无 |
| **L2** 中（默认） | 核心业务逻辑、P0/P1 优先级 | 独立执行主体 | 建议 | 无 |
| **L3** 高 | PII/鉴权/生产 DB/模型 Prompt/破坏性接口/热修复 | 强制跨平台/跨模型 | **强制**（≥2 厂商） | **强制** |

<p align="center">
  <img src="screenshots/change-artifacts-required-set.png" alt="00-governance.json、01-spec.md、03-modification-plan.md 与 04-test-scripts.md 作为新文件暂存" width="460">
  <img src="screenshots/defect-fix-loop-cross-vendor-review.png" alt="跨厂商独立评审闭环实战" width="460">
  <br>
  <sub>门禁实战：无入口文档集拒绝激活（左）；缺陷修复后由不同主体与模型厂商执行独立复核（右）。</sub>
</p>

---

## 仓库结构

**三层边界，刻意不混（CHG-113）**：**A. 公共能力**（`SKILL.md`、`resources/**`、安装器与 `--guard` 测试套，精确下发清单见 `bash scripts/bootstrap.sh --manifest`）随安装进入目标仓；**B. 源仓公开件**（本 README、`MAINTAINER.md`、`scripts/dev/**`、`SHA256SUMS` 等）仅服务本仓与 CI；**C. 仓库私有件**（`docs/**` 按 CHG-017 忽略、`.agent-state/**`）绝不入库。

```
dev-standards-bootstrap/
├── SKILL.md                                # Skill 清单（触发、执行步骤、红线）
├── README.md                               # 英文文档
├── README.zh-CN.md                         # 中文文档（本文件）
├── LICENSE                                 # MIT 许可证
├── AGENTS.md                               # 源仓防膨胀与减法优先入口（不下发）
├── LITE_START.md                           # 5 分钟极简上手指南
├── QUICK-REFERENCE.md                      # 一页 Top-15 GATE-E 修复与核心环境变量速查
├── .complexity-budget                      # 6 项核心指标只减不增复杂度棘轮
├── .gitattributes                          # 强制脚本、Hook、模板、配置与 Markdown 使用 LF 行尾
├── SHA256SUMS                              # 核心交付物 SHA-256 校验和（由 scripts/release.sh checksums [--check] 生成与校验）
├── MAINTAINER.md                           # 维护者须知（不随 Skill 分发）：文件角色 / 变更联动表 / 两道自测试与顺序 / 版本载体 / 逐版本升级动作
├── CAPABILITY-COMPARISON.md                # 三方能力贡献分析（模型/Harness/治理）——「为什么需要它」章节数据来源
├── 能力对比分析.md                          # 能力对比分析中文版
├── .github/
│   ├── workflows/ci.yml                    # 本仓自身的 CI（非模板下发）：每次 PR 与 push main 各跑一遍两套自测试，并把入库套件基线与本次运行收据硬对齐
│   └── workflows/complexity-budget.yml     # CI 复杂度预算棘轮检查 workflow
├── .claude-plugin/
│   ├── plugin.json                         # Claude Code 插件清单——本仓库即插件（根级 SKILL.md 被发现）
│   └── marketplace.json                    # 市场条目：claude plugin marketplace add geekma/dev-standards-bootstrap
├── scripts/
│   ├── bootstrap.sh                        # 清单驱动安装器（不下发）：按层复制 resources/ 到目标仓，幂等、防覆盖
│   ├── install.sh                          # 一键安装器（不下发）：克隆 + 安装/升级一步完成
│   ├── dev/                                # 源层专用（不下发）：CHG-160 起的维护者 / CI 工具——bootstrap 从不复制
│   │   ├── update-assertion-count.sh       # 源层专用（不下发）：再生成 README 断言计数声称 + 审计执行数基线
│   │   ├── selfcheck.sh                    # 源层专用（不下发）：单一 dogfood 入口——委托 verify-all（载体/台账/审计/套件）+ 评测用例
│   │   ├── facts.sh                        # 源层专用（不下发）：一次只读 JSON 快照（HEAD、版本、基线、套件收据新鲜度）——<1s，绝不跑套件
│   │   ├── verify-all.sh                   # 源层专用（不下发）：单串验证入口（发布载体 → 私有台账 → 源码审计 → golden 套件 → 基线硬门），失败全收集，新鲜同树收据直接复用
│   │   ├── pre-review-check.sh             # 源层专用（不下发）：把"可评审"里可机检的那一半检查完（FILL 残留、确认行、执行证据、责任人独立、溯源戳、计数一致）
│   │   ├── pre-round-check.sh              # 源层专用（不下发）：证据轮起跑前门禁预检
│   │   ├── shard-plan.sh                   # 源层专用（不下发）：读取 tests/.shard-plan-costs.tsv 的 6 分片 LPT 成本均衡规划器 -> tests/run-tests.sh
│   │   ├── mutation-check.sh               # 源层专用（不下发）：检查器自证——四类固定变异必须让快检查器变红，且只发生在一次性副本里
│   │   ├── ci-summary.sh                   # 源层专用（不下发）：渲染 CI 运行汇总，并把 tests/.suite-baseline 与收据 passed 数硬对齐
│   │   ├── complexity-budget.sh            # 源层专用（不下发）：执行 6 项 .complexity-budget 只减不增棘轮检查
│   │   ├── batch-metrics.sh                # 源层专用（不下发）：每批次成本台账（轮次 / 编辑 / 轮询 / 整跑 / 墙钟）落到 .agent-state
│   │   ├── replay-plan.sh                  # 源层专用（不下发）：只读回放历史变更 diff 过今天的 `-T auto` 解析器，对照 05 记录的实测节——报 FULL 回落率与假阴
│   │   ├── lib-source-facts.sh             # 源层专用（不下发）：上述 `scripts/dev/` 工具共用的只读事实助手
│   │   ├── sync-local-wrappers.sh          # 源层专用（不下发）：维护 7 份单源 3 行 exec 包装器 -> resources/templates/*
│   │   └── setup-branch-protection.sh      # 源层专用（不下发）：打印必需检查的 gh api 载荷（默认 dry-run）；`--apply` 才改远端
│   ├── release.sh                          # 源层专用（不下发）：发布载体核对 / 机械升版 / 本地附注 tag；不生成 CHANGELOG 正文
│   ├── friction-report.sh                  # 零依赖摩擦账本趋势分析工具（5/2 列 gate-friction.tsv + Top-3 占比 -> 报表 / --json）
│   ├── lib-suite-tree-fingerprint.sh       # 共享库：套件树指纹，收据键控用（由 --guard 随 tests/run-tests.sh 安装）
│   ├── lib-suite-lock.sh                   # 共享库：工作区套件锁——同一时刻只允许一次全量运行，死锁主可回收（随 --guard 安装）
│   ├── shard-sum.sh                        # 共享库：汇总多分片日志与收据为统一 PASS/FAIL 计数（随 --guard 安装）
│   ├── evidence-round.sh                   # 并行 6 分片证据轮执行器：带冻结写保护与树指纹收据（随 --guard 安装）
│   ├── eval-cases                          # 评测用例派生执行器（实验性；源层包装 extras/eval-cases.sh）
│   └── eval-rescore                        # 评测重打分执行器（实验性；源层包装 extras/eval-rescore.sh）
├── packs/                                  # 可选扩展包（传 --pack <包名> 或 --profile enterprise-audit 安装）
│   ├── enterprise-masters/                 # 扩展 10 册总册（P00/P01/P03–P09/P12），补齐默认 3 核总册
│   └── standards-modules/                  # 按需加载规范扩展模块（ux-ui / ops-release / ai-review / lifecycle-ref）
├── extras/                                 # 可选实验资产（仅传 --extras 安装；默认 --all 不含）
│   ├── behavior-extract.sh, eval-cases.sh, eval-rescore.sh, github-reviewer-rescore.yml, mcp-governance-server.sh
├── archive/                                # 源层专用（不下发）：规范升级历史归档 v1.0.0–v4.14.2（ITEM-40；CHG-160 起移出 resources/）
│   └── STANDARDS_CHANGELOG_ARCHIVE.md
├── screenshots/                            # README 截图（动机、门禁拦截、产物、门禁5评审）
├── tests/
│   ├── run-tests.sh                        # 治理模板 golden case 回归套件调度器（复制到目标 tests/ ——目标仓自适应：不下发/未装层的用例自动跳过）
│   ├── lib/test-harness.sh                 # 共享 golden 套件仓与断言助手（由 --guard 复制到目标 tests/lib/）
│   ├── suites/suite-01..08                 # 8 个域测试套件（core/install/session/gates/adapter/runner/adapt/infra；随 --guard 复制）
│   ├── fresh-clone-check.sh                # G-ENV 环境等价检查：tracked-only 快照 → 审计 + 受影响节 → .agent-state/fresh-clone-receipt.json（由 --guard 复制到目标 tests/；目标仓回退 audit-docs-consistency.sh）
│   ├── audit-docs-consistency.sh           # 单源 3 行 exec 包装器 -> resources/templates/audit-docs-consistency.sh；CI 用它审计本仓私有台账
│   ├── audit-standards-src.sh              # 源层专用（不下发）：审计规范文本自身——版本链 / 关键词矩阵 / 清单唯一性 / 编号 / 防恒真 grep
│   ├── .suite-baseline                     # 源层专用（不下发）：上一次真实绿跑 golden 套件的入库计数——A3、双 README 与 CI 硬门都拿它比对
│   └── .audit-baseline                     # 源层专用（不下发）：审计执行断言数的入库基线（断言 A10 对漂移判红）
└── resources/
    ├── AGENTS.md                           # AI Agent 入口（复制到目标仓根）
    ├── CLAUSE_REGISTRY.md                  # 条款注册表：规范条款机器索引（Rxx 行号 ID + 文件名::锚点 + 类型封闭词表）；DS 仍是正文唯一权威；供阅读包生成器消费（v3.46.0）
    ├── DEVELOPMENT_STANDARDS.md             # 完整规范文档 v4.21.0（复制到 docs/）
    ├── STANDARDS_CHANGELOG.md              # 规范升级历史（§2.14 升级日志唯一落点，v3.8.0 起；复制到 docs/）
    ├── METHODOLOGY.md                       # 方法论选型指南：M0-M3 分级 + 阶段×方法论×适用/不适用表（复制到 docs/）
    ├── STAGE_PLAYBOOK.md                    # 阶段执行手册：DS §2.5/§2.16.6 叙事细则载体（条款权威仍在 DS，复制到 docs/）
    ├── methodologies/
    │   ├── development.md                   # 代码规范：SOLID/DRY/KISS/YAGNI 适用与豁免 + 7 个工程维度
    │   ├── data-structures.md               # 数据结构规范：六类模型 + 弱类型禁令 + LLM 输入输出专项
    │   ├── state-trigger-audit.md           # 状态/触发链路审计：6 条教训 + 6 步清单 + 3 个反模式（v3.4.0）
    │   ├── expert-capabilities.md           # 专家能力卡：9 核心 + 产品可用性专家 + 3 条件命中专家（理论工具箱/广度/经验/自适应；v3.67.0 加 UX/UAT 卡）
    │   ├── project-masters.md               # 项目级总册细节层：13 册清单/必含章节/回填注记语义（v3.35.0；v3.67.0 加 P12 产品上下文册）
    │   └── review-intelligence.md           # AI 评审契约：项目背景/专业能力/运行时探测/模型成本确认/独立性
    └── templates/
        ├── docs-readme.md                  # 一页文档地图（v3.37.0）：五层职责+更新时机（→ <docs>/README.md）
        ├── communication.md                 # 沟通先行门产物（v3.52.0）：Round-1 沟通稿+用户整体确认记录（→ docs/changes/<id>/00.5-communication.md）
        ├── project                           # 核心 3 册活总册（P02/P10/P11）+ 评审记录模板（v3.67.0+；全量 13 册见 --pack enterprise-masters，→ docs/templates/project/）
        ├── entry                             # 变更入口骨架（v3.67.0+）：八件入口模板 + L1 spec-delta.md + 条件件 03.6-ui-spec.md + 形状件 01.5/05/07/09（→ docs/templates/entry/）
        ├── new-change.sh                   # 变更入口脚手架（支持 --spec-delta 生成 L1 三件套，→ scripts/new-change）
        ├── CLAUDE.md                       # Claude Code 一行导入
        ├── AGENTS.lite.md                  # 极简（<3KB）与客户端无关的轻量入口模板
        ├── PULL_REQUEST_TEMPLATE.md        # 带门禁自检的 GitHub PR 模板
        ├── PULL_REQUEST_SUMMARY_LITE.md    # 一屏式人类 PR 摘要模板
        ├── check-standards-compliance.sh   # CI 合规检查脚本
        ├── agent-gate.sh                   # pre-write / commit-msg / Git / CI 共享校验器（+ metrics、+ plan-check、+ 变更批次解析）
        ├── lib-json.sh                     # 零依赖 JSON 与标量 YAML 共享助手库（ITEM-44，由 gate/bootstrap/ci-adapter 加载）
        ├── lib-fastpath.py                 # 可选纯 Python3 标准库 fastpath（加速 metrics/friction/plan-check/json 并保持逐字节回退等价，P3-3a）
        ├── lib-gov-paths.sh                # 单一真源 .agent-governance.yml paths.* 路径解析共享库（P1-1，由 gate/bootstrap/适配器/审计加载）
        ├── lib-gate-staged.sh              # agent-gate 温路径校验总调度与公共助手入口（CHG-158/CHG-173）
        ├── lib-gate-docs.sh                # staged 域子库：阶段门/产物/三维/缺陷/主册文档校验（P3-3b）
        ├── lib-gate-evidence.sh            # staged 域子库：验证通道/决策计划/交付/stop 证据门校验（P3-3b）
        ├── lib-gate-review.sh              # staged 域子库：评审轮次/发现处置/授权检查（P3-3b）
        ├── lib-gate-ui.sh                  # staged 域子库：ui_change 声明与 UX 条件门校验（P3-3b）
        ├── lib-gate-cold.sh                # agent-gate 冷路径子命令懒加载模块（ITEM-45）
        ├── gate-policy.tsv                 # 162 条 GATE-E 规则与 12 域族单一声明式策略表（P2-1）
        ├── governance-smoke.sh             # 目标仓治理配置轻量冒烟自检（ITEM-41，→ tests/）
        ├── ui-probe.sh                     # 可选 Node+Playwright DOM 几何探针（批 F，缺依赖退出码 3，CHG-166）
        ├── uninstall-standards.sh          # 一键卸载：三层分类 + 标记核验删除 + 共享资产备份移动（v3.43.0）
        ├── stamp-provenance.sh             # 溯源盖章脚本：从运行环境读作者/主机/时间（v3.17.0；批感知 v3.18.0；--all v3.22.0）
        ├── run-and-stamp.sh                # 运行时证据自动签名：执行命令、凭据脱敏、绑定退出码/UTC/树指纹与 CI 关联（P2-4）
        ├── bugfix-log.md                   # 仓库级缺陷修复索引模板（复制到 docs/bugfix-log.md）
        ├── bug-diagnosis.md、bug-impact.md、bug-test-plan.md、bug-matrix.md、bug-config.md、bug-tasks.md  # 缺陷文档组六件套（→ docs/bugs/_templates/）
        ├── 06.5-deployment-config.md       # 部署/配置/DB 记录模板（→ docs/；未命中须显式声明"未命中，不适用"）
        ├── 06-delivery-summary.md          # 交付总结 + FU 台账模板（→ docs/；§2.5 阶段 9.5 四个必含节）
        ├── review-models.json              # 评审模型清单示例（→ .agent-review-models.example.json；改名 .agent-review-models.json 后启用档位/确认）
        ├── audit-docs-consistency.sh       # 跨文档一致性审计（支持 --incremental / --recent N）：版本链 / 编号连续 / 清单同步 / 缺陷双登记 / RTVM 回填 / 变更批次自洽（复制到 tests/）
        ├── governance-state.json           # 每次变更 00-governance.json 的模板（不下发——由 Agent 按变更生成）
        ├── agent-governance.yml            # 团队可复核的治理配置记录（复制到 .agent-governance.yml）
        ├── pre-commit、pre-push、commit-msg  # Git Hook 模板（commit-msg：归因闸门）
        ├── install-hook-adapter.sh         # 探测本地 AI 客户端（进程环境 > 仓配置 > PATH），输出动态/全局路由契约（支持 --offline / --reprobe 与探测缓存）并自证接线（--verify-wiring）
        ├── install-ci-adapter.sh           # CI 与分支保护动态适配器（--detect / --print-contract / --print-branch-protection-contract / --verify-wiring / --diagnose-github / --fix-pr）
        ├── session-gate.sh                  # 会话内执法：start [--full]=默认增量审计亮红灯+缺陷信号交互三选项，idle=stop 等价检查 + SHIFT-GUARD
        ├── bug-autointent.sh               # 缺陷发现入口：信号 -> 完整六件套骨架 + 指纹频控（v3.43.0）
        ├── generate-reading-pack.sh        # 阅读包生成器：条款注册表 -> 按类型切片，锚点 fail-closed 防漂移（v3.46.0）
        ├── github-agent-governance.yml     # 必需检查 workflow 模板（动态默认分支 + 基线分支 verify 回退）
        ├── github-artifact-pipeline.yml    # 产物管线：spec 合入 -> 单源复制 templates/entry/ 开骨架 PR；changelog 合入 -> 发布检查单 issue
        ├── github-incident-to-intent.yml   # 事故回路：告警派发 -> BUG-<ts> 意图骨架 PR
        └── github-regression-to-bug.yml    # 回归回路：主干测试红 -> 六件套缺陷骨架 PR（频控，v3.43.0）
```

---

## FAQ

- **会改我的业务代码吗？** 不会。本体系只写入治理模板、Hook 与校验配置；门禁只拦截不合规提交，绝不修改业务源码。
- **支持 GitHub 之外的平台吗？** 支持。核心执法依靠标准 Git Hook 与零依赖脚本，自带 `install-ci-adapter` 适配 GitLab / Gitea / Jenkins 等平台。
- **老项目历史包袱重怎么平稳接入？** 安装时用 `--profile startup`（或 `--profile auto` 自动识别），仅对新变更严格阻断，存量变更走告警并逐步收敛。
- **会上传代码或遥测数据吗？** 不会。100% 本地运行，`install.sh` 仅用于拉取本公开仓库。

---

## CI、贡献与许可证

### 本仓库 CI 与自测

本仓 CI（`.github/workflows/ci.yml`）在每次 PR 与 push `main` 时并行执行源码审计与测试套件（**CI 内不再软门、不再双跑**，受 `timeout-minutes: 15` 约束；聚合必需检查 `agent-governance` 5 分钟）：

| Job | 命令与职责 |
|---|---|
| **Source-layer audit** | `tests/audit-standards-src.sh` —— 校验版本链、关键词矩阵与防恒真断言（断言：841） |
| **Golden-case self-tests** | `tests/run-tests.sh` —— 在一次性临时仓回归门禁与安装器（2627 条 golden-case 断言，bash + git 零依赖） |
| **Complexity budget** | `scripts/dev/complexity-budget.sh` —— 只减不增复杂度棘轮 |

```bash
bash scripts/dev/verify-all.sh       # 本地一键串行验证全部门禁与基线
bash tests/run-tests.sh -j 4         # 并行跑全量回归套件
bash scripts/dev/setup-branch-protection.sh --repo <owner>/<repo>  # 预览分支保护载荷（--apply 应用）
```

### 参与贡献

欢迎 PR！请先读 [MAINTAINER.md](MAINTAINER.md)，遵循五道门禁并使用 [PR 模板](resources/templates/PULL_REQUEST_TEMPLATE.md)；版本变更写入 [`resources/STANDARDS_CHANGELOG.md`](resources/STANDARDS_CHANGELOG.md)。

### 许可证

本项目基于 [MIT License](LICENSE) 开源。

---

<div align="center">

**规范版本：** v4.21.0 | **最后更新：** 2026-12-07 | **维护者：** [geekma](https://x.com/geekma) | **邮箱：** geekma@gmail.com

[报告缺陷](../../issues) | [功能建议](../../issues) | [阅读规范](resources/DEVELOPMENT_STANDARDS.md) | [更新日志](resources/STANDARDS_CHANGELOG.md)

</div>
