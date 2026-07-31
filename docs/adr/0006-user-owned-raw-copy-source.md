# ADR-0006：使用受限 XDG 用户源物化完整默认子代理配置

- 状态：Accepted
- 日期：2026-07-31
- 决策所有者：codex-environment maintainers
- Supersedes：ADR-0005 中对 `default-agent` 只能观测的阶段性限制
- Amends：ADR-0002 中所有 managed 目标都由 chezmoi 渲染的约束

## 背景

v1.1 将 `~/.codex/agents/default.toml` 降级为只观测，因为公开模板不能无损
表达用户的模型固定、未知 TOML 键和任意多行 instructions。备份不能把有损覆盖
变成安全行为，但永久保持只读又使新机器无法通过受控事务恢复这项配置。

结构化 overlay 需要项目自行维护 TOML 字段、escaping、优先级和未来版本兼容，
仍不能自然保留未知键。公开仓库保存完整个人配置则违反隐私和可移植边界。

## 决策

v1.2 允许 `default-agent` 使用用户自有完整 desired file：

```text
xdg-config:codex-environment/sources/default-agent.toml
```

该逻辑引用固定解析为：

```text
${XDG_CONFIG_HOME:-$HOME/.config}/codex-environment/sources/default-agent.toml
```

具体约束如下：

1. 公开 manifest 将目标声明为 `managed + opt-in + raw-copy`；默认 profile 仍不
   选择任何目标。
2. 用户源不进入 profile、state、公开 Git 或发布归档。Plan 只记录逻辑引用、
   SHA-256、字节数和权限，不记录绝对路径或内容。
3. 只有固定 source root 下的单个普通文件可用。相对 XDG root、路径穿越、
   source root/父目录/文件符号链接、不可读文件、可被其他账号读取的源文件以及
   group/world writable 路径全部 fail closed。源文件权限只接受 `0400/0600`。
4. raw-copy 不解析、渲染或规范化 TOML；完整字节是 desired truth，因而未知键和
   多行 instructions 可以无损保留。
5. 既有目标仍要求逐项 `--adopt`，所有写入仍要求精确 plan digest、独占锁、
   备份、原子替换、Doctor 和可验证回滚。
6. Apply 拿锁后重建计划，再把已验证源复制到权限受限的临时快照。快照和实时源
   都必须与批准摘要一致，之后只从快照安装，避免计划后源漂移进入目标。
7. Profile schema 和 state schema 保持 1；不新增 ownership 模式，也不需要状态
   迁移。

## 后果

### 正面

- 用户可以开源工具而不公开自己的模型、指令或未来 TOML 字段；
- 新机器能够通过现有 plan/apply/backup/rollback 契约恢复完整默认子代理；
- 核心能力仍不依赖 ChatGPT Pro、网络或 chezmoi；
- 公开升级不会读取未选择目标的私人 source。

### 负面

- 工具只验证路径、权限、摘要和事务，不验证 TOML 业务语义；无效 TOML 可能被
  精确复制，最终由 Codex 自身报告；
- raw-copy 是完整替换语义，源文件必须由用户自行维护；
- 同用户恶意进程的竞争风险无法由 POSIX shell 完全消除，但受控快照把安装内容
  约束为批准的字节摘要。

## 未采用的方案

- **把个人文件放进公开 chezmoi source。** 拒绝，因为会泄露个人配置并迫使
  第三方 fork 核心仓库。
- **TOML overlay。** 暂缓，因为未知字段和任意 instructions 无法可靠 round-trip。
- **允许 profile 指定任意本机路径。** 拒绝，因为会扩大路径越界、隐私泄露和
  审查面；固定逻辑源已经满足当前需求。
- **只依赖备份继续覆盖公开模板。** 拒绝，因为备份不证明语义无损。

## 重新评估条件

- Codex 提供稳定的配置校验或分层合并接口；
- 需要管理多个用户源或嵌套 source tree；
- POSIX shell 无法继续可靠表达 source snapshot 与目标事务。
