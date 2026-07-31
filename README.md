# codex-environment

面向 macOS 的开源 Codex 环境契约与安全协调工具。它把公开工具、用户选择、本机状态和敏感信息分层管理，使环境可以先观察、再计划、经明确批准后只修改已认领的目标。

当前版本为 v1.1 Safe Ownership Boundary：

- `inventory`、`init`、`import`、`plan`、`update --check` 和 `migrate --check` 只读；
- `apply` 只写 profile 显式选择且 ownership 为 `managed` 的目标；
- 既有文件必须逐项 `--adopt`，再批准精确 plan digest；
- 每次写入都有独占锁、stale-plan 校验、备份、原子替换、Doctor 和回滚状态；
- `merged`、`imported`、`ignored`、凭据、运行态和机器专属配置不会被覆盖；
- tag 发布会生成确定性源码归档和 `SHA256SUMS`。

ChatGPT Pro、需求顾问、Deep Research、浏览器登录态或任何在线 AI 服务都不是运行依赖。无法使用这些服务的用户仍可使用全部本地核心能力；在线顾问只属于可选的外部复核层，Deep Research 只属于可选的外部证据层。

## 核心模型

```text
Public Tool
  + User-owned Desired Profile
  + Local Observed State
  + External Secrets
```

稳定契约：

1. 每次写入必须绑定未过期的 plan。
2. 没有明确 ownership 就不得覆盖。
3. 每个受管资产必须保留 provenance。
4. observed state 只属于本机，不进入公开 Git。
5. 每个拒绝都必须说明 what、why、risk 和 remediation。

## 可选外部研究

当一个决策同时需要外部、当前或冷门信息，多步骤研究和多个来源时，可以
显式使用 ChatGPT Deep Research。快速事实查询使用 Search；本地代码、日志、
测试和运行态继续由本地工具核验。

研究请求必须先脱敏，结果必须带来源并由 Codex 或维护者复核。研究报告不能
直接成为 profile、plan 或 apply 输入，也不能授权本机修改、Git 或发布。
具体边界见 [可选外部研究层](docs/research.md)。

## 快速开始

运行环境诊断和只读发现：

```sh
./scripts/codex-environment doctor
./scripts/codex-environment inventory
./scripts/codex-environment plan
./scripts/codex-environment audit
./scripts/codex-environment migrate --check
./scripts/codex-environment update --check
./tests/run.sh
```

`inventory` 还会以只读方式报告可选工具（mise、direnv、Repomix、
pre-commit/Lefthook、just/Task）的可用性，以及当前工作区是否已有项目级
AGENTS、`.codegraph/` 索引和 Stop Hook opt-in marker。它不会安装工具、启用 Hook
或初始化 CodeGraph，工作区 marker 检测也不会输出工作区根路径。核心工具的
版本字符串仍来自对应命令的 `--version` 输出：

```sh
./scripts/codex-environment inventory --json
```

检查另一个已下载到本地的候选版本：

```sh
./scripts/codex-environment update --check \
  --candidate /path/to/codex-environment \
  --json
```

`update` 不联网、不执行 `git pull`、不切分支，也不替换当前 checkout。安装新版本是显式的外部动作；先验证 GitHub Release 中的 `SHA256SUMS`。

## 受控写入

v1.1 不提供可写的内置 portable-policy 目标。默认 profile 不选择任何目标；
`global-agents` 因缺少语义合并器保持 `merged`，`default-agent` 因公开模板不能
无损保留用户的模型固定、未知 TOML 键和自定义 instructions，保持
`imported + observe-only`。

即使 profile 选择 `default-agent`，plan 也只记录观测证据：

```text
action=import
write_allowed=false
```

`--adopt default-agent` 和对应 apply 都会 fail closed。受控事务引擎仍保留并由
隔离测试契约覆盖，但只有未来通过 ADR 引入无损 desired-source 或 overlay
机制后，才会重新开放内置 managed 目标。

v1.0 已成功写入的 `default-agent` run 仍可在目标未漂移、plan digest 与备份
manifest 均有效时使用 v1.1 rollback 撤销。该兼容路径只恢复历史写入，不会让
imported 目标获得新的写权限。

不要把 `plan.json` 或个人 profile 默认提交到公开仓库。兼容旧入口的
`scripts/bootstrap --dry-run` 永远只读。

## 本机状态

受控写入状态位于：

```text
${XDG_STATE_HOME:-$HOME/.local/state}/codex-environment/
```

其中保存 run state、备份 manifest、目标备份、state schema 元数据和 `last-success`。公开输出只使用逻辑引用：

```text
xdg:codex-environment
```

本机状态不进入 Git。未知 state schema、符号链接状态目录和损坏的 manifest 均 fail closed。

若进程在清理前崩溃，`lock/` 会故意保留并阻断后续写入。Doctor 会报告该锁；维护者必须先核对 `lock/owner.json` 中的 PID、确认对应进程已不存在并保存现场，再人工处理 stale lock。本项目不自动猜测或删除锁。

## 组件职责

- `Brewfile`：声明期望工具集合，不承诺精确版本锁定。
- `manifests/`：声明产品边界、ownership、兼容范围、Skill 来源和研究边界。
- `profiles/`：提供 fail-closed 默认 profile；个人 profile 应留在私有位置。
- `schemas/`：定义公共 JSON 契约。
- `migrations/`：登记 state schema 迁移；v1.1 当前 schema 仍为 1，无需伪造迁移。
- `chezmoi/`：渲染被显式选择的 portable policy，不直接接管整个目录。
- `templates/`：提供不含个人数据的可复制请求模板。
- `scripts/`：提供发现、计划、受控协调、兼容检查与发布门禁。
- `docs/adr/`：记录关键架构与兼容决策。

## 明确不纳管

本仓库不提交、同步或迁移：

- 认证材料、私钥、Token、Cookie 和密码；
- 会话、历史、记忆、日志、缓存和运行数据库；
- 浏览器状态、插件缓存、worktree 和项目 trust 数据；
- 本机 inventory、plan、备份和锁；
- 原始研究对话、上传材料和会话标识；
- 个人绝对路径；
- 整个 `~/.codex`。

`~/.codex/config.toml` 当前 ownership 为 `ignored`。`~/.codex/AGENTS.md` 为
`merged`，在语义合并驱动完成前保持 `Blocked`。
`~/.codex/agents/default.toml` 为 `imported + observe-only`；v1.1 没有可写的
内置目标。

## 文档

- [架构](docs/architecture.md)
- [支持矩阵](docs/support-matrix.md)
- [状态迁移策略](docs/migrations.md)
- [发布流程](docs/releases.md)
- [可选外部研究层](docs/research.md)
- [变更记录](CHANGELOG.md)
- [贡献指南](CONTRIBUTING.md)
- [安全策略](SECURITY.md)

本项目采用 [MIT License](LICENSE)。
