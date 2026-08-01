# ADR-0010：定义 managed-section ownership proof v2 与首次认领边界

- 状态：Accepted
- 日期：2026-08-01
- 决策所有者：codex-environment maintainers
- Amends：ADR-0007 的后续写入门禁
- 阶段边界：启用显式认领、proof-gated 区段更新与目标/proof 补偿事务

## 背景

ADR-0007 为 `global-agents` 建立了 exact-line `managed-section-v1` 检测器，
同时预留了 ownership proof 的逻辑引用。v1 proof schema 能表达区段、source 和
输出摘要，但没有表达首次认领依据，也容易让 `applied_output_digest` 被误解为对
整份用户文件的长期所有权声明。

`~/.codex/AGENTS.md` 的 marker 外内容始终由用户所有。持久 proof 只能证明工具
获准管理唯一 marker 对之间的字节，不能让整份文件摘要成为长期写入门禁，也不能
由 marker 的存在自动推导所有权。

## 决策

### 1. 保留 v1，新增严格的 proof v2

仓库继续分发并校验 v1 schema，以保持已发布文档契约可读取；新契约使用
`schemas/managed-section-ownership-v2.schema.json`，manifest 的
`proof_schema` 指向 v2。该引用只声明未来 sidecar 的格式，不表示 sidecar 已存在，
manifest 只在目标/proof 事务、恢复路径和负向测试闭环后把
`merge.mode` 切换为 `proof-gated-write`。

proof v2 使用 `additionalProperties: false`，并记录：

- 资源、逻辑目标、driver、marker 和 marker-bounded ownership scope；
- `active` 状态；不存在 proof 表示尚未认领，损坏或不匹配的 proof 必须阻断；
- 首次认领依据、显式批准的 plan digest 与批准时间；
- 从 `0` 开始、每次批准更新递增的 `revision`；
- 当前 managed region 与 desired source 的摘要；
- canonical UTC 秒级创建/更新时间和对应工具版本。

proof 不保存凭据、绝对路径、区段内容或整份目标文件摘要。

### 2. 首次认领只接受两个无歧义状态

认领计划必须先确认目标是普通非符号链接文件，并且存在唯一、顺序正确、
完全匹配的 marker 对。工具绝不自动插入、修复或移动 marker。

边界内逐字节内容只允许：

1. `empty-region`：区段为空；schema 将 observed digest 固定为 SHA-256 空字节
   摘要，并单独记录 desired region digest；
2. `matching-region`：区段已逐字节等于本次 rendered desired region；proof 只
   记录一个 `matching_region_digest`，从结构上表示 observed 与 desired 相等。

非空且不等于 desired 的区段、近似 marker、重复、嵌套、缺边、逆序、非普通文件
和符号链接均为冲突。它们不能通过确认提示或默认值转成所有权。

两个状态都必须经过独立的 `explicit-adoption-plan` 批准。proof 不能授权自身，
已有 proof 也不能替代首次认领计划的精确批准。

`approved_plan_digest` 只记录首次认领授权所对应的计划身份；后续更新不得用它比较
当前整份目标文件，也不得由它推导 marker 外内容的所有权。

`adoption` 对象是不可变的首次认领历史。proof 创建时，顶层
`managed_region_digest` 必须等于 empty adoption 的 `desired_region_digest` 或
matching adoption 的 `matching_region_digest`；之后经过批准的区段更新可以改变
顶层 `managed_region_digest` 与 `source_digest`，但不得改写 `adoption`，并且必须把
`revision` 精确递增一次。

标准 JSON Schema 不能比较两个字段的运行时值，因此 schema 负责拒绝未知字段并
区分两种认领结构，proof 运行时校验必须在 `revision == 0` 时验证认领基线一致性，
更新代码必须保留 adoption、递增 revision，并校验当前 region/source。结构校验通过
不能单独证明 proof 可用。

### 3. 整份文件摘要只用于瞬时 TOCTOU 门禁

plan 必须观察整份目标文件摘要并把它纳入获批 plan；apply 取得独占锁后必须
重新观察整份文件，摘要不同即把计划视为 stale。该摘要只属于 plan/apply 的并发
编辑检测，不写入持久 ownership proof。

成功写入必须只替换唯一 marker 对以内的字节，并逐字节证明 marker 与其外部前后
缀均未变化。proof 中的 `managed_region_digest` 必须等于实际写后区段，且与本次
rendered desired region 一致。

### 4. 计划器以 proof 状态决定写权限

选中且存在有效 marker 的 `merged` resource 会增加 `merge_evidence`，记录 driver、
marker、ownership scope、observed region、rendered desired region、替换后整份目标的
摘要，以及 proof 的逻辑引用、状态、摘要和当前 region/source 绑定。整份 observed
target 摘要继续记录在 resource 的 `observed.digest`；plan digest 同时绑定这些证据。
`desired_digest` 等于 `rendered_target_digest`，该跨字段一致性由计划器、apply 和测试
共同保证，JSON Schema 不把两个字段的相等关系伪装成可静态验证。
计划器从摘要匹配的临时快照提取和渲染，并在证据生成后重新检查目标与 source，
任一输入在生成期间变化都会使计划失败，而不是输出互相矛盾的摘要。

proof 不存在时，计划器只把空区段和逐字节匹配区段标为可认领；未带 `--adopt` 时
仍报告 `Blocked`，带显式认领的 apply plan 才报告 `Drifted` 并开放该资源写权限。
非空且不匹配的区段报告 `Conflict`。proof 已存在时，只有 proof 结构、manifest
identity 和当前 region baseline 全部有效，后续 desired region 或 source provenance
变化才可写；region 漂移、proof 损坏和不安全路径全部报告 `Conflict`。首次认领授权
不能在 active proof 上重放。

managed-section driver 同时提供纯区段提取与渲染函数。它们只接受 NUL-free、CR-free、
LF-terminated 的普通非符号链接文本，输出到调用者预先创建的独立普通文件，不修改
目标文件。它们不会获取锁、写 proof、备份或更新 run state；这些副作用只由 apply
事务层编排。

### 5. 目标与 proof 使用有序补偿事务

跨 `~/.codex` 与 XDG state 的两个 rename 不是文件系统级原子操作。本项目不宣称
两文件原子提交，而是使用同一独占锁、同一 run 和 backup manifest v2 实现固定顺序
与补偿恢复：

1. 锁内重建并比较完整 plan digest；
2. 在任何目标写入前持久化目标与 proof 的完整 pre-state、applied digest 和顺序；
3. apply 固定先写或确认目标已是 desired，再写 proof；proof 绝不先于不匹配的目标；
4. 每个实际写入成员立即记录到进程内 applied set，并逐个校验摘要；
5. proof 写入失败、后置 Doctor 失败或可捕获信号触发逆序补偿：先恢复/删除 proof，
   再恢复目标；
6. 成功后再次提取实际 region，并校验它、proof 和本次 source 的三方摘要一致。

backup manifest v2 用 `role` 和逻辑 `reference` 区分 managed target、managed-section
target 与 ownership proof；旧 backup manifest v1 继续可读和可回滚。全局 run-state 与
state-metadata schema 不升级，因为它们已经能引用版本化 backup manifest。

run state 在写前已经持久化 `backed_up`，写入期间记录 `applying`/`verifying`。若进程
被 SIGKILL 或机器掉电，遗留 lock 仍需人工确认后清理；随后 rollback 可以从这些可恢复
的中间状态读取已持久化 manifest，以 strict digest 检查恢复完整事务。新 apply 不会把
中间状态误当成功，也不会绕过 stale plan 门禁。

所有路径继续 fail closed：marker 缺失或非法、文本契约非法、未知非空区段、proof
缺失但未显式认领、proof 损坏/漂移/不安全、source 或目标 TOCTOU 变化均不写入。

## 后果

### 正面

- 首次认领依据是可序列化、可审查的显式授权，不再由 marker 推断；
- proof 只绑定工具拥有的区段，用户修改 marker 外内容不会使长期 proof 失效；
- 整份文件仍通过每次 plan/apply 摘要重检抵御陈旧计划和并发编辑；
- v1 proof 与 backup schema 保留，契约演进不要求伪造全局 state migration；
- 崩溃中间态由既有 run/backup 记录恢复，不增加第二套 journal 真相。

### 负面

- proof 与整份文件不能独立消除同一用户恶意进程的文件系统竞争；
- matching 与 empty 两种认领结构增加了计划器和事务测试数量；
- 跨目录目标/proof 只有补偿原子性，SIGKILL 后需要人工处理 stale lock 并执行恢复；
- proof-only 更新也会产生完整 run 和备份记录，以保持统一恢复语义。

## 未采用的方案

- **自动插入 marker 后认领。** 拒绝，因为会在没有边界所有权时修改用户文件。
- **把整份文件 digest 永久写入 proof。** 拒绝，因为会把 marker 外用户内容错误地
  纳入工具的长期所有权，并把正常用户编辑变成永久 proof 漂移。
- **允许非空未知区段在确认后覆盖。** 拒绝，因为通用确认无法证明内容归属。
- **直接把 v1 schema 改为 v2。** 拒绝，因为严格 v1 文档会失去可识别的 schema。
- **先写 proof 再写目标。** 拒绝，因为会短暂产生可用 proof 指向尚未落地的 desired
  region；apply 必须 target-first，rollback 必须 proof-first。
- **为两文件提交新增独立 journal。** 拒绝，因为持久化的 run state 与 backup manifest
  已覆盖顺序、pre/applied digest 和恢复入口；第二套 journal 会制造状态真相冲突。
