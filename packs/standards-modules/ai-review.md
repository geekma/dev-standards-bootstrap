<!-- dev-standards-bootstrap:standards-module -->
# 专项规范扩展包：AI/LLM、专业判断力与评审智能（ai-review）

> 归属：`packs/standards-modules/ai-review.md`（由 `DEVELOPMENT_STANDARDS.md` 微内核按需挂接；未启用时不落盘目标仓）

## 1. 专业判断力六机制（§0.6 详表）

1. **盘点（Inventory）**——治「想不到全集」：沟通/需求期枚举全集与缺格裁决（动作全集矩阵、SC 五维全景、同族推演、邻接面走查）。
2. **参照（Reference）**——治「自造范式」：指认仓内既有实现/约定并说明差异（UI 范式卡、既有范式关系、来源物映射、按仓评审要点）。
3. **自视（Perceive）**——治「没看见成品」：实现期实看成品与运行表现（逐 UJ 运行痕迹、还原度断言、生效配置打印）。
4. **分层断言（Layered Assertion）**——治「断言冒充感知」：测试期匹配感知层级（真实点击链路、视觉证据、反向交互、否定测试）。
5. **见证（Witness）**——治「评审背书」：评审期由独立会话自产证据并异链终审（所见即所评、五方证据、业务合理性终审）。
6. **收口（Closure）**——治「静默丢缺口」：全流程出口逐缺口落盘裁决（未命中声明、RTVM 非 ✅ 清单、总册回填、FU 闭环）。

## 2. Skill 交叉验证与分阶段专家评审矩阵（§2 / §2.1 / §2.2）

- **阶段 Skill 组合**：每个阶段激活 ≥2 个互补 Skill 交叉制衡（阶段 1 `spec-driven-development` + `brainstorming-2`；阶段 2 `understand` + `architecture-review`；阶段 3 `writing-plans-2` + `planning-and-task-breakdown`；阶段 4 `test-driven-development-2`；阶段 5 `incremental-implementation` + `security-and-hardening` + `code-simplification`；阶段 6 `systematic-debugging-2`；阶段 7 `verification-before-completion`；阶段 8 `code-review-and-quality` + `code-reviewer`；阶段 9 `git-workflow-and-versioning` + `documentation-and-adrs`；阶段 10 `Self-Improving Agent`）。
- **角色职责与独立性**：四主体（作者/实现/测试/评审）按 `平台名/模型标识 + 会话或任务ID` 署名；L0/L1 作者≠评审，L2+ 四主体互异，L3 至少覆盖 2 个不同平台/模型厂商+人类书面授权；编排 Agent 不得兼任任何签署或自行裁决对错（连续 2 次退回升级人类仲裁）。
- **专家两批制与分阶段留痕**：生产批≠评审批；阶段 1–5 独立评审结论留痕 `07-review-report.md`「分阶段评审」节（L0/L1 可单行合并声明）；树冻结后可并行派发评审批（前提：树冻结、输入契约互斥、不共写 `.agent-state`）。
- **派发输入契约 v2 & 硬预算**：主 Agent 按 P0–P8 五标签（项目背景/变更上下文/证据包/专业与历史/独立与成本）装配子代理 prompt，并附轮次/cache_read 硬预算（默认 ≤60 轮 / ≤250K）；高成本模型须用户确认；完整契约=`resources/methodologies/review-intelligence.md`。
- **评审收敛与修复批验证**：轮次由 `.agent-state/review-rounds.tsv` 派生，超限（默认 3）亮黄灯且 07 须含「超限处置」行（GATE-E116）；评审修复批仅定向重跑受影响面，禁要求「再跑全量确认全绿」。

## 3. AI/LLM 专项规范（§2.9）

- **模型与端点可用性（§2.9.1）**：模型 ID / endpoint 变更属配置变更（走 §2.6 `06.5` + `CFG` 矩阵），上线前必须在**目标环境实测**存在性与权限/额度（防 endpoint 404）。
- **Prompt 变更门禁（§2.9.2）**：prompt 视为代码，必须走库（禁写死）、升版本（旧行置失效）并记 changelog；prompt/模型/采样参数变更必须维护版本化评估集并全量重跑记 `05`。
- **幻觉防护、PII 脱敏与成本控制（§2.9.3–§2.9.5）**：信息不足引导补充而非臆测；定义模型不可用/解析失败降级路径；用户输入与会话 PII 严禁未脱敏写入日志/Git；高频 LLM 调用在 `03` 说明 token 量级与压缩策略。
- **会话与上下文纪律（§2.9.6）**：单会话单主题；超过 50 轮/主题切换/上下文高位即写 `handoff.md` 并开启干净新会话（GATE-E74/E75/E89/E112）；工具调用批处理与分阶段最小读集细则=`AGENTS.md` 纪律 7/12/13/15。
