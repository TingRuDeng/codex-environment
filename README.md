# codex-environment

面向 macOS 的开源 Codex 环境契约与安全协调工具。它把公开工具、用户选择、本机状态和敏感信息分层管理，使环境可以先观察、再计划、经明确批准后只修改已认领的目标。

当前版本为 v1.8.1 Shared Debugging Skills：

- `inventory`、`init`、`import`、`plan`、`update --check` 和 `migrate --check` 只读；
- `apply` 只写 profile 显式选择的 `managed` 目标，或显式首次认领/已有 active
  proof 的 `merged` 区段；
- 首次接管既有目标或区段必须逐项 `--adopt`，再批准精确 plan digest；
- 每次写入都有独占锁、stale-plan 校验、备份、原子替换、Doctor 和回滚状态；
- 未认领的 `merged`、marker 外用户内容、`imported`、`ignored`、凭据、运行态和
  机器专属配置不会被覆盖；
- `default-agent` 可从固定 XDG 用户源逐字节物化，私人内容不进入公开仓库；
- 可共享 Codex skills 以仓库源码分发，`manifests/skills.json` 绑定本地
  source tree SHA-256，`skill-audit` 会拒绝摘要漂移和旧 `superpowers:` 引用；
- 外部顾问按精确项目 label 和固定顾问类型绑定，核心不依赖具体 provider；
- 可选顾问运行时用哈希账本、single-flight 和 `UNKNOWN` 对账门禁阻止重复发送；
- 可选资源准入命令只读评估子代理压力，第一阶段仅审计、不自动阻断；
- 可选 MCP 启动包装器按资源状态为显式包装的 stdio MCP 提供跨任务原子实例上限；
- ChatGPT App code-mode host 内置的 `node_repl` 仅做只读观测，不伪装成受管租约；
- tag 发布会生成确定性源码归档和 `SHA256SUMS`。

ChatGPT Pro、需求顾问、Deep Research、浏览器登录态或任何在线 AI 服务都不是运行依赖。无法使用这些服务的用户仍可使用全部本地核心能力；在线顾问只属于可选的外部复核层，Deep Research 只属于可选的外部证据层。

## 核心模型

```text
Public Tool
  + User-owned Desired Inputs (Profile + Source)
  + Local Observed State
  + External Secrets
```

稳定契约：

1. 每次写入必须绑定未过期的 plan。
2. 没有明确 ownership 就不得覆盖。
3. 每个受管资产必须保留 provenance。
4. observed state 只属于本机，不进入公开 Git。
5. 每个拒绝都必须说明 what、why、risk 和 remediation。

## 子代理资源准入

本仓库提供只读的 `resource-admission`，把内存空闲比例、按逻辑 CPU 归一化的一分钟
负载，以及可用时的 swap/物理内存比例和高成本 MCP 进程数归纳为四种状态：

- `GREEN`：建议最多再并行两个子代理；
- `YELLOW`：建议只串行一个子代理；
- `RED` 或 `UNKNOWN`：建议不再创建子代理。

高成本 MCP 进程探针只匹配实际 `node_repl` 可执行命令，以及由 Node 启动的
`node_modules/.bin/codegraph serve --mcp` 服务；沙箱权限、配置或父命令参数中仅出现
这些名称不会增加计数。

MultiAgentV2 的预期会话硬上限仍为 3（一个 root 加两个子代理）。本机若要让默认
子代理禁用 `node_repl` 和 CodeGraph MCP，用户自管 raw-copy source 必须为每个服务
同时重申完整的 `command` 或 `url` 并设置 `enabled=false`；公开模板不携带机器路径，
也不发布会触发 `invalid transport` 的 enabled-only 表。`PreToolUse` Hook 只精确匹配
`spawn_agent|Agent` 并附加审计上下文，不发出 deny；它不会在普通项目启动时自动运行。
该命令不联网、不写状态、不终止进程，也不重启 Codex、网络代理、Chrome 或 MCP。
详见 [ADR-0011](docs/adr/0011-audit-only-resource-admission.md)。

## 根会话 MCP 准入

`mcp-admission` 是可选的本地启动包装器，只限制明确通过它启动的根会话 stdio
`node_repl` 和 CodeGraph。`GREEN` 最多允许两个 `node_repl` 和一个 CodeGraph，
`YELLOW` 只允许一个 `node_repl`，`RED` 与 `UNKNOWN` 均拒绝新的受管启动。并发决定
在短时原子锁内完成，租约只保存服务类型、PID 和时间，不保存命令、参数、项目路径、
环境或凭据。

只读查看不会创建状态；输出会分别报告 PID 租约中的受管实例，以及进程探针可用时
观测到的总实例和未受管实例：

```sh
./scripts/codex-environment mcp-admission status --json
```

仓库不会自动修改 `~/.codex/config.toml`。用户决定启用后，才把原 MCP 命令显式包在
以下入口之后：

```sh
./scripts/codex-environment mcp-admission run \
  --server node_repl -- your-node-repl-command
```

ChatGPT App 的 code-mode host 可直接启动内置 `node_repl`，不会经过用户配置的 stdio
包装命令。该路径属于 `observe-only`：状态可报告它，但不能为它创建租约或执行实例
上限。死亡 PID 租约只在下一次受管启动时回收；包装器不终止进程、不重启 Codex，
也不回收启用前的旧实例。资源状态在每次新启动时重新采样，不对已经运行的服务做
持续重平衡。
详见 [ADR-0012](docs/adr/0012-bounded-root-mcp-admission.md)。

## 可选外部顾问

需求与架构、疑难排障和发布前独立复核采用统一的 provider-neutral 契约。顾问
标题必须精确匹配 `<PROJECT_LABEL>-<ADVISOR_TYPE>`；旧 `Codex-*` 标题只用于
保留历史的一次性改名，不再接收新请求。

请求必须先建立本地证据并只发送已脱敏的最小上下文。回复始终是
`advisory-only`，由 Codex 或维护者在本地复核，不能直接修改文件、Git 或发布。
具体边界见 [可选外部顾问层](docs/advisors.md)。

自 v1.5 起还提供不含 provider 传输的可选可靠性控制面。它只在 XDG state 中保存
请求和回复摘要、状态、错误分类与时间戳；原生发送结果含糊时进入 `UNKNOWN`，必须先按
`REQUEST_ID` 对账，明确未提交后才允许 Chrome 最后兜底。具体协议见
[可选顾问可靠性运行时](docs/advisor-runtime.md)。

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
./scripts/codex-environment advisor-runtime capabilities --json
./scripts/codex-environment resource-admission --json
./scripts/codex-environment mcp-admission status --json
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

`update` 不联网、不执行 `git pull`、不切分支，也不替换当前 checkout。它把会影响
计划与执行的公开 manifest、profile、schema、模板和命令都纳入双侧摘要；同一版本
出现不同内容时 fail closed。安装新版本是显式的外部动作；先验证 GitHub Release
中的 `SHA256SUMS`。

## 受控写入

v1.6 的 portable policy 仍默认关闭。`global-agents` 保持 `merged`，并升级为
`proof-gated-write`：首次只接受空区段或逐字节等于 desired 的区段，且必须显式
`--adopt global-agents`；已有 active proof 时只允许更新与 proof baseline 一致的
marker 内字节。目标与 proof 使用同一 run 和 backup manifest v2 做有序补偿恢复。
`default-agent` 使用用户自有完整 desired file，公开仓库不保存个人模型、未知
TOML 键或 instructions。

### `global-agents` 显式启用

如果现有 `~/.codex/AGENTS.md` 已经包含完整的个人规范，或它与本仓库模板存在
重复、冲突或不确定的覆盖关系，推荐保持用户自管：不要在个人 profile 中选择
`global-agents`，也不要为了消除 `Conflict` 自动添加 marker。这是正常的 opt-out，
不会影响其他本地核心能力。

只有明确希望把本仓库公开模板放入一个专用受管区段时才 opt in。marker 必须各自
独占一行、全文只出现一对，且大小写和空格逐字节如下：

```markdown
<!-- codex-environment:global-agents:managed-section-v1 BEGIN -->
<!-- codex-environment:global-agents:managed-section-v1 END -->
```

marker 之外的全部字节始终由用户管理。由于首次添加或移动 marker 是用户手工编辑，
应先自行备份现有文件并确认受管区段不会与外部规则重复。推荐从空区段开始；非空
区段只有逐字节等于当前 desired 内容时才可认领，未知非空内容始终保持 `Conflict`。

个人 profile 必须显式包含 `global-agents`。随后生成一次带独立认领意图的 apply
plan：

```sh
./scripts/plan --json --for-apply \
  --profile /path/to/private-profile.json \
  --adopt global-agents \
  >"${TMPDIR:-/tmp}/codex-environment-global-agents-plan.json"
```

只在确认 `merge_evidence.adoption.eligible=true`、认领依据、marker 外内容和完整 diff
均符合预期后，才把该计划的精确 `plan_digest` 传给 `apply --approve`。已有 active
proof 的后续更新不得再次使用 `--adopt`。

固定逻辑源为：

```text
xdg-config:codex-environment/sources/default-agent.toml
```

实际解析到：

```text
${XDG_CONFIG_HOME:-$HOME/.config}/codex-environment/sources/default-agent.toml
```

用户需要自行创建并保护该目录和文件，再使用仓库外的个人 profile 显式选择
`default-agent`。若目标已经存在，还必须在生成 apply plan 时逐项传入
`--adopt default-agent`。最终写入仍要求批准精确的 plan digest。

raw-copy 不解析或重写 TOML；源文件的完整字节就是 desired truth。Plan 只记录
逻辑引用、SHA-256、字节数和权限，不记录源内容或本机绝对路径。缺失、不可读、
非普通、符号链接、可被其他账号读取、group/world writable 或位于相对 XDG
root 的源会被阻断；源文件权限只接受 `0400/0600`。
Apply 拿锁并重建计划后先生成权限受限的源快照，快照摘要一致才进入备份和原子
安装。

最小启用流程如下。先把自己审查过的完整配置保存为上述
`default-agent.toml`，将文件权限设为 `0600`，并保证 source root 不允许
group/world 写入。个人
profile 例如：

```json
{
  "schema_version": 1,
  "name": "my-default-agent",
  "codex_policy_enabled": true,
  "portable_policy_targets": ["default-agent"],
  "homebrew_bundle_enabled": true,
  "skills_mode": "audit",
  "observed_state": {
    "kind": "xdg",
    "relative_path": "codex-environment",
    "reference": "xdg:codex-environment"
  }
}
```

随后生成并审查计划：

```sh
./scripts/plan --json --for-apply \
  --profile "${XDG_CONFIG_HOME:-$HOME/.config}/codex-environment/profile.json" \
  >"${TMPDIR:-/tmp}/codex-environment-plan.json"
```

若目标已经存在，在生成计划时追加 `--adopt default-agent`。确认源文件、现有
目标差异、source 摘要和风险说明后，再把计划中的 `plan_digest` 原样传给
`apply --approve`；工具不会把“生成计划”视为写入授权。

v1.0 已成功写入的 `default-agent` run 仍可在目标未漂移、plan digest 与备份
manifest 均有效时使用 v1.2 及后续版本的兼容 rollback 撤销。

不要把 `plan.json` 或个人 profile 默认提交到公开仓库。兼容旧入口的
`scripts/bootstrap --dry-run` 永远只读。

## 本机状态

受控写入状态位于：

```text
${XDG_STATE_HOME:-$HOME/.local/state}/codex-environment/
```

其中保存 run state、备份 manifest、目标备份、state schema 元数据、`last-success`
以及可选顾问运行时的哈希账本。公开输出只使用逻辑引用：

```text
xdg:codex-environment
```

本机状态不进入 Git。未知 state schema、符号链接状态目录和损坏的 manifest 均 fail closed。

若进程在清理前崩溃，`lock/` 会故意保留并阻断后续写入。Doctor 会报告该锁；维护者必须先核对 `lock/owner.json` 中的 PID、确认对应进程已不存在并保存现场，再人工处理 stale lock。本项目不自动猜测或删除锁。

## 组件职责

- `Brewfile`：声明期望工具集合，不承诺精确版本锁定。
- `manifests/`：声明产品边界、ownership、兼容范围、Skill 来源、顾问和研究边界。
- `profiles/`：提供 fail-closed 默认 profile；个人 profile 应留在私有位置。
- `schemas/`：定义公共 JSON 契约。
- `migrations/`：登记 state schema 迁移；v1.8.1 当前 schema 仍为 1，无需伪造迁移。
- `skills/`：保存可共享、脱敏后的 Codex skills 源码；manifest 记录 SHA-256
  和 provenance，安装态仍由目标机器显式采用。
- `chezmoi/`：渲染被显式选择的 portable policy，不直接接管整个目录。
- XDG 用户源：保存用户自有完整 desired file，不属于仓库或发布产物。
- `templates/`：提供不含个人数据的可复制请求模板。
- `scripts/`：提供发现、计划、受控协调、兼容检查与发布门禁。
- `advisor-runtime`：可选的本机顾问请求可靠性账本；不包含 provider 传输。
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
`merged`；`managed-section-v1` 只在 proof 不存在且显式认领条件满足，或 active
proof 与当前区段一致时开放 marker 内写入，其他状态均 fail closed。
`~/.codex/agents/default.toml` 为默认关闭的 `managed + raw-copy`；只有安全用户源、
个人 profile、必要的 adopt 和精确 plan digest 同时满足时才可写。

## 文档

- [架构](docs/architecture.md)
- [支持矩阵](docs/support-matrix.md)
- [状态迁移策略](docs/migrations.md)
- [发布流程](docs/releases.md)
- [可选外部顾问层](docs/advisors.md)
- [可选顾问可靠性运行时](docs/advisor-runtime.md)
- [可选外部研究层](docs/research.md)
- [变更记录](CHANGELOG.md)
- [贡献指南](CONTRIBUTING.md)
- [安全策略](SECURITY.md)

本项目采用 [MIT License](LICENSE)。
