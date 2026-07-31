# 安全策略

## 支持范围

安全修复以最新发布版本和 `main` 分支为准。尚未发布的开发版本不承诺向后兼容，但仍接受安全报告。

## 报告方式

请优先使用 GitHub 仓库的 Private vulnerability reporting 或 Security Advisory 私下报告漏洞。不要在公开 Issue 中附带凭据、Token、Cookie、私钥、个人路径、完整配置、日志、会话或机器清单。

报告最好包含：

- 受影响版本或 commit；
- 可脱敏复现步骤；
- 预期与实际行为；
- 影响范围；
- 建议的修复方向（可选）。

## 安全边界

本项目的公开仓库不得保存：

- 认证信息、密钥、Token、Cookie 或密码；
- Codex 会话、历史、记忆、日志、缓存和运行数据库；
- 浏览器状态、插件缓存、worktree 或项目 trust 数据；
- 本机 observed inventory、备份和锁文件；
- 能识别个人机器的绝对路径。

v1.2 的 `init`、`import`、`plan`、`inventory`、`doctor`、`audit`、
`update --check` 和 `migrate --check` 只读。`apply` 只能修改 profile 显式选择且
environment manifest 标记为 `managed` 的目标，以及本机 XDG state。
`default-agent` 的完整 desired file 只能来自固定 XDG config 逻辑源；该源不进入
公开 Git、plan 内容、state 或 Release。既有目标仍要求 adopt，`rollback` 仍要求
有效 plan digest、备份 manifest、未漂移目标和安全路径。

以下行为应作为安全漏洞报告：

- 未经精确 plan digest 批准发生写入；
- stale plan、未 adopt 的既有文件、`merged`/`ignored` 路径或非历史恢复场景的
  `imported` 路径仍被覆盖；
- 符号链接或非普通文件导致 `~/.codex` 或 state 边界外写入；
- raw-copy 接受路径穿越、相对 XDG root、符号链接、非普通文件、可被其他账号
  读取的源文件或 group/world writable 路径，或安装的字节不等于批准摘要；
- 备份未成功持久化即修改目标；
- rollback 覆盖 apply 后已经漂移的用户内容；
- 公开输出或 Release 资产包含凭据、个人绝对路径或本机 state；
- `update --check` 产生网络、Git 或安装状态变更。

POSIX shell 无法防御拥有同一用户权限的恶意进程在路径校验与 rename 之间持续
制造竞争。raw-copy 会先生成摘要绑定快照并只从快照安装，但这不是文件系统级
隔离。该限制属于已记录的威胁边界；可重复触发的越界写入或 fail-open 行为仍
属于漏洞。
