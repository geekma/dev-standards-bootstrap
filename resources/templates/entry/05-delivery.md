# 05-delivery：__CHANGE_ID__（__RISK__）
> 交付触发点：验证与独立评审通过后生成（已闭环 CHG 不可变锁生效） | 背景输入：01-brief ~ 04-review

## 1. 最终变更摘要与关键决策
- **摘要**：<一句话总结交付成果>
- **未验证项 / 豁免**：<无 或 逐项列出>

## 2. 遗留项（FU）
- 无（或 `FU-xxx | 描述 | owner | 期限`）

## 3. 发布与回滚记录
- **回滚方式**：`git revert <commit>`（或配置开关）
- **静态规则棘轮**：<本次是否向 `.agent-governance.yml` `static_checks` 沉淀了防回归规则>
