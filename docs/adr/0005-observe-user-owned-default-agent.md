# ADR-0005：默认子代理保持用户所有并只观测

- 状态：Superseded by ADR-0006（v1.1 历史决策）
- 日期：2026-07-31
- 决策所有者：codex-environment maintainers

## 背景

v1.0 将 `~/.codex/agents/default.toml` 作为唯一内置 managed 目标。既有文件需要
显式 `--adopt`，但 adopt 后的 apply 会用公开 chezmoi 模板完整替换目标。

真实只读预演证明，公开模板不包含用户已有的 `model`、
`model_reasoning_effort`，也无法无损保留未知 TOML 键和更完整的自定义
instructions。备份和回滚可以恢复文件，却不能让这种预期外的能力退化成为安全
默认值。

## 决策

v1.1 将 `default-agent` 改为：

```text
ownership=imported
management_strategy=observe-only
```

选择该目标时，plan 只记录观测证据，`write_allowed` 始终为 false。
`--adopt default-agent` 必须拒绝，apply 也不能把 imported 资源解释成 mutation。

受控 managed 事务实现继续保留，并在测试临时目录的隔离 manifest 中验证。
公开 release 不提供可写的内置目标，直到存在经过独立 ADR、schema 和
round-trip 测试证明无损的 desired-source 或结构化 overlay 机制。

为避免升级切断恢复通道，v1.1 rollback 允许撤销 v1.0 已写入的同 ID、同路径
`default-agent` run，但当前目标必须仍是 `imported + observe-only`，且既有 plan
digest、备份 manifest、目标未漂移和安全路径检查全部通过。该例外不能生成新的
写入计划。

## 考虑过的方案

### 用户自有 desired source 与 digest

它可以表达完整文件，但会立即增加路径越界、符号链接、模板注入、TOCTOU 和
source provenance 攻击面。当前没有足够需求证明这部分复杂度合理，因此延期。

### profile 结构化 overlay

它对 model 等标准字段较安全，但不能自然保留未知键和任意 instructions，还需
定义 TOML escaping、优先级和版本兼容。作为后续候选保留。

### 保持 managed，仅依赖备份

拒绝。备份是失败恢复机制，不是允许公开模板覆盖用户语义的授权。

## 后果

### 正面

- 公开升级不会静默删除用户的模型固定、未知键或 instructions；
- 不新增用户路径或模板执行入口；
- plan 与 apply 复用既有 fail-closed ownership 门禁；
- v1.0 历史写入仍有受限恢复路径。

### 负面

- v1.1 没有可写的内置 portable-policy 目标；
- 新机器不能由本版本自动物化默认子代理；
- 未来重新开放 managed 需要新的显式契约和测试。
