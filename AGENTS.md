# Project agent rules (dev-standards-bootstrap)

本仓库自身的 agent 门禁规范见 `SKILL.md` 与 `resources/`（本文件为源仓本地入口指针：源仓 `docs/` 按用户裁定不入库（CHG-017），本文件刻意保持 git 跟踪供克隆即见——与 .gitignore 无关；目标仓的 AGENTS.md 才是 bootstrap 生成的托管入口）。

维护者的私人 AI 交互偏好不入库、不发布——由维护者全局配置与本仓 `.opencode/`（gitignored）承载；本文件只承载与本项目相关的规则，也不承载此类偏好的名称与内容。


## 本仓写前硬红线（跨 IDE / Agent / CLI 通用）

- 修改任何源码/测试/发布文件前，**必须先**读取 `resources/AGENTS.md`、执行 `bash scripts/session-gate.sh start`、建单（`bash resources/templates/new-change.sh <CHG> --risk Lx`）、落 `01-brief.md` 获用户整体确认，并执行 `bash scripts/agent-gate begin <CHG>`；无活跃变更禁止改代码（`GATE-E125`/`E163`）。
- L2/L3 变更必须派发独立只读评审子代理产出 `04-review.md` 并修复发现后方可发布；任何宿主未加载写前 Hook 时仍须自觉执行并由 `.githooks/pre-commit` + CI 硬兜底。

## 本仓变更与修 Bug 强制原则（减法优先）

每次处理本仓库（`dev-standards-bootstrap`）自身的需求、问题或修 Bug 时，**必须先整体理解既有架构与同类实现，优先通过调整、替换、优化、重构与补漏洞解决，禁止习惯性往上叠加新条款、新脚本、新字段或冗余开关导致项目持续膨胀臃肿**；除非确有必要且无法通过复用或重构承载，否则不得增量扩编（与 `.complexity-budget` 只减不增棘轮配套执行）。
