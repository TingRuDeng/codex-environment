# ADR-0009：引入可选的顾问可靠性控制面

## 状态

Accepted

## 日期

2026-07-31

## 背景

ADR-0008 定义了 provider-neutral 的顾问请求、标题绑定、隐私和权限边界，并把
ChatGPT、浏览器、账号及会话状态留在核心之外。实际使用中，Codex App 原生发送或
同步可能暂时失败：一次发送调用返回错误或超时，并不能证明请求没有进入远端会话。
若此时立即用 Chrome 兜底重发，会产生重复咨询；若完全放弃，又无法在后续任务中
安全恢复。

仓库需要提供可测试的 send-once 和恢复语义，同时保持无 ChatGPT Pro 用户能够使用
全部本地核心能力，并避免引入私有 API、浏览器自动化、凭据或原始聊天持久化。

## 决策驱动因素

- 传输结果含糊时必须阻止重复发送；
- 同一项目与顾问类型同时只能有一个未完成请求；
- Codex 任务或进程重启后能够从本机最小状态恢复；
- provider 适配器、浏览器和账号仍是可选外部能力；
- 本地账本不得保存原始问答、项目名、个人路径或远端会话标识；
- 状态写入必须具备明确锁、原子替换、故障可见性和负向测试。

## 考虑过的方案

1. **只保留 Skill 文本规则。** 实现简单，但不能跨任务恢复，也无法通过测试证明
   `UNKNOWN` 状态不会被重发。
2. **实现持久浏览器或私有 ChatGPT API daemon。** 可以统一传输，但会把 UI、登录
   态、凭据和 provider 漂移变成核心依赖，且对无 Pro 用户没有通用价值。
3. **保存 Project、对话和消息 ID 的完整队列。** 有利于远端对账，但扩大敏感状态和
   供应商耦合，也违背 ADR-0008 的隐私边界。
4. **实现 provider-neutral 的本机可靠性控制面。** 只保存哈希与状态，外部适配器
   负责实际发送和按 `REQUEST_ID` 对账。

## 决策

采用方案 4，并新增可选 `advisor-runtime` CLI、运行时契约和请求账本 schema。

每个请求遵循 `PREPARED -> SUBMITTING -> SUBMITTED_CONFIRMED ->
RESPONSE_OBSERVED -> CAPTURED -> VERIFIED`。含糊的发送结果进入 `UNKNOWN`；只有
只读对账明确证明远端不存在该请求，才允许回到 `PREPARED` 并增加 attempt。已找到
请求则进入 `SUBMITTED_CONFIRMED`，不得再次发送。执行 `begin-send` 后出现的鉴权、
限流、超时或连接错误同样不能证明远端未接收，因此必须先进入 `UNKNOWN`，不能直接
恢复到发送态。

每次 mutation 使用独立的 XDG 短时全局锁和原子单文件替换。账本以项目 label 与
advisor type 的规范化摘要作为 single-flight key，不保存 label 本身。请求与回复只
保存 SHA-256；错误只保存固定分类、可重试标记、恢复状态和时间，不保存自由文本。

Codex App 仍是参考 ChatGPT 适配器的首选传输。Chrome 只有在原生能力不可用，并且
相同 `REQUEST_ID` 已明确对账为未提交后，才可作为最后兜底。CLI 本身不联网、不
调用浏览器、不安装 Skill、不管理凭据，也不持久化 provider 对话状态。

`VERIFIED` 只表示本地复核完成，顾问输出仍为 `advisory-only`。运行时不是
apply/rollback 的依赖，不改变任何 managed target 或 state schema 兼容范围。

## 后果

正面影响：重复咨询和并发竞态有机器可执行的门禁；恢复过程可审计；错误分类与
Chrome 兜底顺序可以离线测试；provider 可以替换而不改变核心状态机。

负面影响：适配器必须在发送前后正确调用 CLI，并保证实际发送内容与摘要一致；CLI
无法自行确认远端是否接收，也不能消除 provider UI、认证或服务可用性故障。

风险与缓解：进程崩溃可能遗留短时锁，因此采用 fail-closed 和人工核验；账本数量会
随请求增加，但只含最小元数据，v1.5 不自动删除历史；若适配器绕过运行时，send-once
保证不成立，因此本机 Skill 在探测到 protocol v1 后必须使用它。

## 重新评估条件

- Codex App 提供带幂等键、提交回执和普通 ChatGPT 对话恢复的稳定公开接口；
- 需要支持多进程远端队列、跨机器协调或大规模团队共享状态；
- provider 对账必须依赖远端 ID，且能建立新的隐私与迁移契约；
- XDG 单文件账本规模或锁竞争成为经测量的瓶颈。

## 参考

- [ADR-0008](0008-provider-neutral-external-advisor-contract.md)
- [可选外部顾问层](../advisors.md)
- [可选顾问可靠性运行时](../advisor-runtime.md)
- `manifests/advisor-runtime.json`
- `schemas/advisor-request-state.schema.json`
