# 05-delivery：__CHANGE_ID__（__RISK__）
> 交付触发点：验证与独立评审通过后生成（已闭环 CHG 不可变锁生效）
> 背景输入：01-brief ~ 04-review
> 溯源块由 `scripts/stamp-provenance.sh --all <变更号>` 盖章（首个 H1 之后），勿手写。

<!-- 交付完成时在此添加独立的 ## __CHANGE_ID__ 闭合锚；建单时保持注释。 -->

## 1. 最终变更摘要与关键决策
- **摘要**：<一句话总结交付成果>
- **未验证项 / 豁免**：<无 或 逐项列出>

## 2. 遗留项（FU）
- 无（或 `FU-xxx | 描述 | owner | 期限`）

## 3. 发布与回滚记录
- **回滚方式**：`git revert <commit>`（或配置开关）
- **静态规则棘轮**：<本次是否向 `.agent-governance.yml` `static_checks` 沉淀了防回归规则>

## 4. 执行记录（ReAct Observation，§2.16.2）
| 阶段 | Thought 摘要 | Observation（验证命令 + 关键输出与日志落点） |
|---|---|---|
| <阶段> | <…> | `<验证命令>` → <过滤后关键输出与日志落点> |

## 5. 06 / 06.5 语义行（交付摘要 FU / 遗留 + 部署配置 CFG / DB）
| 项 | 记录 |
|---|---|
| 交付摘要 · 遗留项（FU） | <无；命中写 `FU-<数字>` + 描述 / owner / 期限> |
| 部署配置（CFG / DB） | <待填：CFG-xxx / DB-xxx，或不适用声明与证据> |

## 6. 项目总册回填清单（§1.3；每册一行，禁止删行或留空；命中勾选 `[x] 已回填（…）`，否则写不适用理由；P10 无条件 `[x]`）
- [ ] P00 项目章程（P00-project-charter.md）
- [ ] P01 总需求册（P01-requirements-master.md）
- [ ] P02 总架构册（P02-architecture-master.md）
- [ ] P03 接口注册册（P03-interface-registry.md）
- [ ] P04 数据字典（P04-data-dictionary.md）
- [ ] P05 项目计划（P05-project-plan.md）
- [ ] P06 测试主方案（P06-test-master-plan.md）
- [ ] P07 测试质量总览（P07-test-quality-overview.md）
- [ ] P08 环境与配置基线（P08-env-config-baseline.md）
- [ ] P09 风险与遗留（P09-risk-issue-register.md）
- [ ] P10 变更总台账（P10-change-ledger.md，无条件 `[x]`）
- [ ] P11 架构决策日志（P11-decision-log.md）
- [ ] P12 产品上下文（P12-product-context.md）

#### 未验证 REQ 清单

- <!-- 仅当存在非 ✅ REQ 时填写：本变更 `rtvm.json` 中 `status` 非 `verified`/`waived` 的 REQ 逐条列出（原因与去向）；全部已验证则本节写「无」 -->
- `<REQ-xxx>` | <原因> | <去向>
- 全部已验证写：无
