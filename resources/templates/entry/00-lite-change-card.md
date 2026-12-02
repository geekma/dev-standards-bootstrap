# 轻量变更卡（00-lite-change-card）

> 交付触发点：L0/L1 或小团队常规变更起编与交付收口时填写
> 背景输入：项目需求/缺陷描述 + `.agent-governance.yml`

risk: L1
intent: <一句话说明为什么改及完成判据（含不做/替代评估）>
scope: <修改文件列表；明确不改范围>
verification: <实测命令与真实退出码/关键输出>
status: open
owner: <作者 / 客户端 / 会话标识>
review: <不同于 owner 的独立复核标识>

## 1. 变更意图与不做替代（No-op）

- <为什么现在必须做？为什么不用更小改动或不改方案替代？>

## 2. 改动范围与回滚方式

- 改动：`<file1>`, `<file2>` | 回滚：`git revert <commit>`

## 3. 机器实测输出与独立复核结论

- 命令：`<test_cmd>` -> `exit 0` | 复核：`PASS`（交付前将上方 `status:` 改为 `done` 或 `已交付`）
