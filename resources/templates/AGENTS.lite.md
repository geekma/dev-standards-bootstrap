# 项目精简协作规则（AGENTS.lite）

> 交付触发点：Lite 模式初始化或切换至小窗口运行环境时按需加载
> 适用于个人/小团队日常迭代与任意 AI 编程客户端；运行时配置在 `.agent-governance.yml` 动态解析。

## 1. 四步工作流

1. **先立项**：修改源码前，运行 `scripts/agent-gate start <变更号>` 并填写变更卡片意图与范围。
2. **先写测试**：为新增或修复行为先写失败用例（红），再写最小实现让测试变绿。
3. **跑真命令**：运行项目实测命令并贴出真实退出码与关键输出，禁止脑补“已通过”。
4. **收口复核与一键换挡**：完成变更后运行 `scripts/agent-gate --stage staged`，提交前走独立复核；需换挡/handoff 时输出 handoff 文件信息（路径/状态/下一步）及独立代码块可复制换挡话术，方便用户直接复制到新会话续接。

## 2. 三条硬底线

- **先建档后改代码**：未激活变更号时不得直接修改业务源码。
- **绝不泄露密钥**：严禁向代码、配置或提交记录写入明文密钥、Token 或私钥。
- **严禁伪造验证**：不得跳过测试、删除既有断言或未经实测直接宣称通过。

## 3. 常用 4 条命令

| 命令 | 用途 |
|---|---|
| `scripts/agent-gate start <CHG>` | 一键初始化并开启当前变更 |
| `scripts/agent-gate next --json` | 查看当前阶段与下一步唯一指令 |
| `scripts/agent-gate doctor` | 只读自检环境、Hook 与配置状态 |
| `scripts/agent-gate --stage staged` | 提交前校验变更归属、密钥与测试证据 |

## 4. 遇错怎么办

1. 先查看报错末尾的 `fix:` 一行提示，按提示直接执行修复命令。
2. 遇到文档骨架或标签缺失时，先运行 `scripts/agent-gate fix <CHG> --dry-run` 预览并一键补齐。
3. 需降噪试运行时，可在 `.agent-governance.yml` 设置 `governance_profile: solo-fast`（仅安全底线保持强阻断）。
