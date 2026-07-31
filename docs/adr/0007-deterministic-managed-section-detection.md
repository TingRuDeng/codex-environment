# ADR-0007：为 global-agents 引入确定性托管区段识别

- 状态：Accepted
- 日期：2026-07-31
- 决策所有者：codex-environment maintainers
- Amends：ADR-0001 中 `merged` 资源只能整体阻断的阶段性限制

## 背景

`~/.codex/AGENTS.md` 同时可能包含用户全局规则和本项目希望提供的可移植规则，
不能采用完整文件替换。通用 Markdown/LLM 合并无法稳定证明内容归属，也不能把
用户编辑和工具编辑可靠分开。

在实现写入前，计划器需要先以确定、可测试、与模型无关的方式识别一个明确的
工具所有区段，同时继续把目标视为用户所有。

## 决策

v1.3 第一阶段为 `global-agents` 声明 `managed-section-v1`、`detect-only` 合并
契约。识别器只接受以下两行完全匹配的边界：

```markdown
<!-- codex-environment:global-agents:managed-section-v1 BEGIN -->
<!-- codex-environment:global-agents:managed-section-v1 END -->
```

识别结果固定为：

- `absent`：两个边界均不存在；
- `valid`：恰好一个开始边界和一个结束边界，且顺序正确；
- `missing-begin` / `missing-end`：只有一侧边界；
- `duplicate`：存在多个非嵌套边界；
- `nested`：区段内部再次出现开始边界；
- `reversed`：结束边界先于开始边界。

Plan 对缺失目标报告 `Missing`，对无边界或非法边界报告 `Conflict`，对有效边界
报告 `Blocked`。所有结果的 `write_allowed` 都是 `false`，`apply` 不获得新的
写入路径，`--adopt global-agents` 继续被拒绝。

契约同时定义未来 ownership proof 的 XDG 逻辑引用和 JSON Schema。该 sidecar
计划记录资源、目标、driver、marker、托管区段摘要、source 摘要和实际输出摘要，
但本阶段不创建、不读取、不更新该文件。它不能单独授权写入。

## 后果

### 正面

- 标记识别可在离线 POSIX shell 中复现，不依赖 ChatGPT、LLM 或 Markdown parser；
- 未标记内容和标记外内容保持用户所有；
- marker 异常会明确 fail closed，而不是猜测修复；
- 后续写入阶段已有独立 ownership proof 契约可供审查。

### 负面

- 有效标记暂时仍不能应用 desired 内容；
- exact-line 规则不容忍缩进、尾随字符或其他近似写法；
- marker 只能证明边界结构，不能证明区段内容由哪个版本写入。

## 后续写入门禁

只有同时实现并验证以下能力后，才可把 mode 从 `detect-only` 升级为可写：

1. 只替换唯一有效边界内的内容，并逐字节保留边界外内容；
2. 以 source、observed、desired 和 applied digest 绑定批准计划；
3. 校验已有 ownership proof，首次认领使用独立且明确的授权；
4. 在锁内重检目标、备份完整文件、原子替换、验证和回滚；
5. 覆盖标记漂移、用户并发编辑、陈旧计划和 sidecar 损坏测试。

完成这些条件需要新的 ADR 或对本 ADR 的明确修订，不能由 manifest 字段变化隐式
开放写入。

## 未采用的方案

- **整体替换 AGENTS.md。** 拒绝，因为会覆盖用户规则。
- **通用 Markdown AST 合并。** 暂不采用，因为归属和 round-trip 边界不明确。
- **由 LLM 判断合并位置。** 拒绝，因为结果不可确定、不可离线复核。
- **检测到有效 marker 即允许写入。** 拒绝，因为 marker 不是 ownership proof。
