<!-- dev-standards-bootstrap:standards-module -->
# 专项规范扩展包：部署、发布、监控、热修与供应链（ops-release）

> 归属：`packs/standards-modules/ops-release.md`（由 `DEVELOPMENT_STANDARDS.md` 微内核按需挂接；未启用时不落盘目标仓）

## 1. 部署、配置与数据库变更（§2.6）

- **触发条件**：改动配置文件、新增配置项、调整中间件/缓存/依赖或存在任何数据库变更。禁止「代码改了、配置口口相传」、禁止「直接手改生产库」。
- **适用对象**：项目配置（`application*.yml`、`*.properties`、依赖清单、日志配置）、Nacos/注册中心、Redis、本地缓存、MQ/线程池/第三方 SDK、数据库 DDL/DML/索引/数据订正。
- **必含产物 `06.5-deployment-config.md`**：
  1. 配置变更记录表（key / 变更前值 / 变更后值 / 生效范围与方式 / 变更原因）。
  2. 数据库变更脚本规范：编号 `DB-xxx`，命名 `V{序号}__{描述}.sql`；提供迁移与回滚/前向修复脚本；不可逆变更须显式标注并提供备份校验、灰度窗口与 Release Owner 批准；可重复部署不得掩盖环境漂移。
  3. 第五维度矩阵关联（`CFG`/`DB` ↔ `REQ`/`DES`/`CHG`/`TC`，形状唯一权威=`resources/templates/06.5-deployment-config.md`）。
  4. 验证方式（SQL/命令校验记入 `05-test-results.md`）与敏感信息红线（密码/token/AK-SK 禁明文入 Git/日志）。
  5. 09「方案」节列全部 `CFG`/`DB` 清单并链接 `06.5`，「未动项」声明未改关联配置/库表。

## 2. 发布与上线流程（§2.7）

- **环境顺序**：`dev → test → staging → prod`，禁跨环境跳过（热修复例外见下）。
- **发布检查单**：合入条件齐备（09/RTVM/门禁 5）、全套件通过、配置/DB 目标环境已应用、AI/LLM endpoint 目标环境验证通过、监控/告警/业务度量埋点有数据、回滚预案就绪。发布动作记入 09「发布与回滚记录」。
- **上线冒烟与回滚标准（§2.7.2 / §2.7.3）**：发布后立即冒烟受影响链路（主流程+观测有数据），失败立即回滚（代码 tag + 配置旧值 + DB 回滚脚本）；触发判定（P0 不可用/数据错/性能劣化/安全事件）由 Release Owner 决策，24h 观察期结论回写 changelog。

## 3. 监控告警与测试数据隔离（§2.8 / §2.10）

- **可观测门禁**：新增/修改用户可见链路、异步任务、外部依赖必须接入结构化日志/trace 并验证确有数据（防「观测 0 字节」）；P0 链路未定义告警阈值与接收人禁止上线；声明为成功度量/体验指标者必须真接埋点并观测有数据。
- **测试数据隔离**：测试脚本严禁写生产库；须声明执行环境、影响表、幂等性与清理步骤，集成测试使用独立数据源；含 DB 写入的测试脚本在 `04` 明示并登记 `DB-xxx`。

## 4. 热修复快速通道（§2.11）

- **适用**：生产 P0 事故（服务不可用/数据损坏/安全事件）。允许先修后补文档，但**不可豁免**：24h 内补全 `09-changelog.md`/RTVM/`06.5`、回滚预案与根因复盘（§2.5 阶段 6），并触发 §2.12 遗留项/复盘记录。

## 5. 协作、依赖供应链与接口生命周期（§2.13）

- **分支与 PR**：分支命名 `{yyyyMMdd}-{feature|bugfix}-{简述}`，禁止直接向主分支提交；合入须经独立 Review（`07-review-report.md`）与高风险 Release Owner 授权。
- **依赖供应链**：新增/升级依赖须说明理由（替代对比）、核查许可证与 CVE、锁定精确版本；第三方/AI SDK 升级按 §2.6 记入 `06.5`。
- **接口生命周期与弃用**：对外接口向后兼容（新字段只增不改语义）；破坏性变更须保留 ≥1 版本 `deprecated` 过渡期并在 `01-spec`/`09`/P03 接口索引册登记。
- **检查器规约与渐进执法**：新增门禁须两段式（结构 guard + 三值断言裁决 `CLEAR_FAIL` 才罚，含显式失败路径）；支持 `strict`/`ratchet`/`advisory`（`GATE-E164`/`E163`/CLI 错误永不降级）；返工分治区分重跑证据轮与延后补钉。

## 6. 生态分工与集成边界（Ecosystem Alignment，P3-5）

- **标准研发工具链分工**：`BMAD / Spec Kit`（需求、规格与任务真源）→ `Superpowers`（编码执行与子任务调度）→ `dev-standards-bootstrap`（风险分级、确定性门禁、运行证据、RTVM 追溯、豁免台账、边界诊断与审计导出）。
- **平台合并边界（GitHub）**：通过 `scripts/install-ci-adapter --diagnose-github`（只读离线检查 Actions `permissions:` / `fetch-depth: 0`、`CODEOWNERS`、Ruleset `agent-governance` 必需检查与 SBOM/Secret/SAST 信号）及 `--fix-pr` 生成最小修复包（`CODEOWNERS` / `ruleset-main.json` / `PR_BODY.md`）。
- **多格式证据与安全信号导出**：`scripts/agent-gate export --format sarif|json|csv [--sbom <f>] [--sast <f>] [--secret <f>]` 聚合本地门禁证据与 CycloneDX/SPDX SBOM、SARIF SAST 及脱敏 Secret 扫描结果（严禁输出原始密钥）。
