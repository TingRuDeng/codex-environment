# 通用化架构

## 产品定位

`codex-environment` 是面向 macOS 的环境契约与安全协调层：

```text
Public Tool
  + User-owned Desired Inputs (Profile + Source)
  + Local Observed State
  + External Secrets
```

它不是公开 dotfiles、开发工作站操作系统、任务平台或 AI 工作流编排器。核心能力不依赖 ChatGPT Pro、Deep Research、浏览器登录态或其他在线服务。

## 目标与保证级别

目标是在新 macOS 主机或既有 Codex 环境中，以可审查、可重复执行、默认不破坏现有状态的方式发现和重建基础工作环境。

系统追求“声明级可复现”，不声称逐字节复现：

- macOS 与系统设置；
- Homebrew bottle 或精确版本；
- 在线模型和插件服务；
- Codex 会话、记忆、缓存与运行数据库；
- 浏览器、账号和项目 trust 状态。

## 组件决策

1. Git 保存公开工具、环境契约、schema、默认模板、测试和 ADR。
2. 受控 materializer 只处理经过 ownership 与 profile 共同授权的 portable
   policy；chezmoi 渲染公开模板，raw-copy 复制用户自有完整 desired file。
3. Homebrew Bundle 只表达依赖集合和满足性检查。
4. Skill manifest 分开记录 desired source 与 provenance evidence。
5. POSIX shell 命令层实现发现、计划、受控协调、兼容检查和发布门禁。
6. 用户 profile、observed state 与 secrets 不属于公开仓库。
7. 外部研究只通过版本化 contract 和脱敏模板交换证据，不进入运行时。
8. 可选顾问可靠性控制面只协调哈希账本和状态转换，不包含 provider 传输。
9. 可选资源准入面只读报告子代理压力；静态线程上限负责硬边界，Hook 第一阶段只
   追加审计上下文。
10. 可选根会话 MCP 启动包装器用原子 PID 租约限制显式包装的高成本 stdio MCP；
    ChatGPT App code-mode host 内置 `node_repl` 仅观测，仓库不自动改写用户配置，
    也不主动终止既有进程。

项目不引入 Terraform/OpenTofu、OPA、Argo CD、Kubernetes controller、Ansible、Nix 或自研模板语言，只吸收它们已经验证的工程契约。

## 五个稳定契约

### Plan Contract

每次 mutation 必须绑定输入、渲染结果和本机观察都未过期的 plan digest。执行器拿锁后必须重建计划；digest 不同即拒绝。

### Ownership Contract

- `managed`：用户显式选择；既有文件还必须逐项 adopt。
- `merged`：必须经过保留用户内容的语义合并。
- `imported`：只记录证据，不自动转移所有权。
- `ignored`：只观察或完全忽略，绝不写入。

没有 ownership 就不得覆盖。

### Condition Contract

对账结果统一使用 `Ready`、`Drifted`、`Conflict`、`Missing` 和 `Blocked`。Condition 描述事实，不暗示工具已修复。

### Provenance Contract

受管 Skill 声明 source、ref、version、digest 和 license；实际证据保留 resolved ref、实际 digest、实际 license、验证时间和 `verified/unknown/conflict` 状态。未知与冲突不得被默认值掩盖。

### Explain Contract

每个计划资源都说明 `what`、`why`、`risk` 和 `remediation`。

## 状态分层

### 公开工具仓库

允许进入 Git：

- CLI、脚本、测试和 fixture；
- schema、contract、迁移 registry 与安全默认 profile；
- portable policy 模板；
- CI、发布配置和 ADR。

### 用户 desired profile

个人机器选择、Skill 认领和策略覆盖应位于 XDG config、私有仓库或其他用户控制的位置。升级公开工具不要求 fork 核心源码。

### 本机 observed state

受控写入后，本机状态位于：

```text
${XDG_STATE_HOME:-$HOME/.local/state}/codex-environment/
```

内部包含：

```text
state-metadata.json
last-success.json
runs/<run-id>/state.json
backups/<run-id>/manifest.json
backups/<run-id>/files/<resource-id>
lock/owner.json                 # 只在运行期间存在
ownership/<resource-id>.json    # marker-bounded ownership proof
advisor-runtime/requests/<request-id>.json
advisor-runtime/lock/owner.json # 只在运行时 mutation 期间存在
mcp-admission/leases/lease-<pid>.json
mcp-admission/lock/owner.json   # 只在启动准入期间存在
```

公开输出只使用 `xdg:codex-environment`。state 不进入 Git。

### Secrets 与 runtime

认证文件、Token、Cookie、私钥和密码永不进入仓库。日志、session、缓存、socket、数据库、记忆、worktree、浏览器状态和插件缓存也不由本项目迁移。

## 当前资源边界

### `~/.codex/AGENTS.md`

ownership 为 `merged`。v1.2 发布版仍因缺少语义合并器而统一报告 `Blocked`。
v1.3 第一阶段加入 exact-line `managed-section-v1` 只读识别：缺失目标为
`Missing`，未标记或非法标记为 `Conflict`。v1.6 把该资源升级为显式 opt-in 的
`proof-gated-write`：首次只接受空区段或逐字节等于 desired 的区段，并要求
`--adopt global-agents` 绑定精确 plan digest；后续更新要求 active proof 与当前
region baseline 一致。proof 从 `revision: 0` 开始，每次批准更新精确递增，并永久
保留首次 adoption。工具只替换 marker 内字节，marker 和外部前后缀逐字节保留。

目标文件与 XDG proof 在同一锁、run 和 backup manifest v2 中按“目标后 proof”顺序
写入，失败按“proof 后目标”逆序恢复。这是可审计的补偿事务，不宣称跨目录 rename
具有文件系统级原子性。旧 backup manifest v1 保持可读；全局 state schema 不因新增
事务成员而升级。

### `~/.codex/agents/default.toml`

ownership 为 `managed`，management strategy 为 `replace-after-adoption`，
materializer 为 `raw-copy`。默认 profile 不选择它；选择后只从固定逻辑源
`xdg-config:codex-environment/sources/default-agent.toml` 读取完整 desired file。
公开仓库、profile、plan 和 state 都不保存源内容或绝对路径。既有目标仍要求
`--adopt`，不安全源或目标 fail closed。

### `~/.codex/config.toml`

ownership 为 `ignored`。它混合稳定偏好、机器绝对路径、项目 trust、插件/MCP 状态和 Codex 动态字段。只有出现官方分层配置，或经过 schema 与 round-trip 验证的 merge 策略后，才重新评估。

### 子代理资源边界

公共契约把会话拓扑限制为一个 root 加最多两个子代理。默认子代理的用户自管
raw-copy source 对 `node_repl` 与 CodeGraph MCP 进行隔离时，必须为每个覆盖项同时
重申完整的 `command` 或 `url` 并设置 `enabled=false`；只有 enabled 的 MCP 表无法通过
Codex agent 配置解析。公开模板因此不携带机器路径或半配置。root 仍可在任务确有
需要时使用这些工具；本阶段不建立共享 MCP gateway，也不批量迁移其他项目的
CodeGraph root。

`resource-admission` 用无状态探针输出 `GREEN`、`YELLOW`、`RED` 或 `UNKNOWN`。
必需探针缺失时是 `UNKNOWN`；可选的 swap 和进程探针缺失不会单独使结果未知。
高成本 MCP 进程只按实际服务命令计数，不因沙箱权限、配置或父命令参数中出现
`node_repl`/CodeGraph 名称而增加。
精确的 `PreToolUse` Hook 只在准备调用 `spawn_agent|Agent` 时执行，并且只追加
`additionalContext`。它不发出 permission decision，因此动态结果当前不是执法门禁。
详见 ADR-0011。

### 根会话 MCP 资源边界

`mcp-admission` 只约束明确经包装器启动的根会话 `node_repl` 与 CodeGraph。它先读取
`resource-admission` 的整体资源状态，再在共享 XDG state 的短时 `mkdir` 锁内校验
PID 租约并执行以下上限：`GREEN` 为 2/1，`YELLOW` 为 1/0，`RED` 与 `UNKNOWN`
为 0/0（顺序均为 `node_repl`/CodeGraph）。交换空间只保留诊断作用；未包装的真实
高成本服务进程仍通过精确命令计数影响资源状态，但不伪装成精确租约。

`status` 完全只读，并在进程探针可用时分别报告观测总数与未受管数量；`run` 才创建
私有状态，并在写入最小元数据租约后用 `exec` 替换包装器。ChatGPT App code-mode
host 内置 `node_repl` 不经过用户配置的 stdio transport，因此属于 `observe-only`，
不受租约上限约束。死亡 PID 租约在下一次启动时回收，格式异常或无法安全取得锁时
失败关闭。本项目不自动修改 `~/.codex/config.toml`、不终止进程、不重启 Codex，
也不声称解决上游 MCP 生命周期问题。详见 ADR-0012。

## Desired、observed 与 plan

```text
desired inputs + local observation + rendered result
                         |
                         v
                 explainable plan
```

- desired 回答“需要什么”；
- observed 回答“这台机器现在有什么”；
- plan 回答“差异是什么、为何能改或必须拒绝”。

它们不能压缩成一个同时代表愿望与现实的伪锁文件。

## 受控事务

v1.2 引入且 v1.3 沿用的 target mutation 顺序：

```text
validate contract and approved plan
  -> inspect state compatibility
  -> acquire exclusive XDG lock
  -> reconstruct plan and deny stale input
  -> materialize selected managed targets
  -> snapshot and verify user-owned raw-copy sources
  -> verify observations again
  -> persist checksummed backup manifest
  -> atomic same-directory replace
  -> verify applied digest
  -> run post-apply Doctor
  -> record state metadata and last-success
```

失败时只回滚已经由本次 run 写入、且当前 digest 仍等于 applied digest 的 managed 目标。手工 rollback 也要求原 plan digest 和未漂移目标，因此不会覆盖 apply 后的用户编辑。

POSIX shell 事务不是文件系统级 ACID。它不能消除恶意同用户进程在路径检查与
rename 之间制造的竞争，也不能让多个文件同时提交。独占工具锁、重复检查、
raw-copy 受控快照、原子单文件替换、run journal 和不可变备份用于缩小并暴露
这一风险。

v1.0 已成功写入、且尚未回滚的 `default-agent` run 可以通过 v1.2 及后续兼容 rollback
恢复。兼容检查仍要求当前 manifest 中存在同 ID、同路径的 managed 目标，且原
plan digest、备份 manifest 和未漂移目标全部有效。

回滚允许从 `rollback_failed` 重试，并把已经恢复到 pre-digest/pre-mode 的资源视为幂等完成。工具不会自动清除进程崩溃后遗留的 lock；`owner.json` 记录 PID、run 和时间，必须人工确认进程已退出后再处置。

## 版本、更新与迁移

版本有三个独立轴：

- tool/contract version：语义化版本，当前 `1.8.1`；
- JSON document `schema_version`：某一文档结构的版本；
- local `state_schema_version`：本机状态布局，当前为 1。

`manifests/compatibility.json` 声明某个 release 可读取的 state 范围。`migrations/registry.json` 只登记真实存在、带 digest 的迁移。v1.0 沿用 state schema 1，因此不制造无意义的 `1 -> 2` 迁移。

`update --check` 只比较显式本地候选；不联网、不 `git pull`、不切分支、不替换
checkout。当前与候选的行为相关公开输入分别生成摘要；版本相同但摘要不同视为
不可变发布冲突并阻断。`migrate --check` 只读取本机状态；未知、损坏、符号链接或
更高 schema 均 fail closed。

## 发布

`vX.Y.Z` tag 必须与 `VERSION`、environment contract、compatibility manifest、
research contract、advisor contract、advisor runtime contract 和 resource
admission contract、MCP admission contract 一致，并指向干净的当前 HEAD。发布门禁
执行 shell/JSON 检查、测试和 Doctor，然后从 tag tree 生成：

- `codex-environment-X.Y.Z.tar.gz`
- `SHA256SUMS`

GitHub workflow 使用固定 commit SHA 的官方 checkout action，并只在 tag 触发后把已验证资产发布。纯 shell/JSON 源码版暂不声称提供二进制 SBOM、artifact attestation 或签名；若未来出现编译产物或不可忽略的供应链依赖，再通过 ADR 引入。

## 演进历史

- v0.1：Safe Observer，建立 plan/ownership/condition/provenance/explain 契约。
- v0.2：Controlled Reconciler，开放 managed-only apply、backup 和 rollback。
- v1.0：稳定公共契约、state 兼容检查、只读 update 检查和可验证发布工程。
- v1.1：将不能无损通用化的 `default-agent` 降级为只观测，并保留 v1.0 历史
  run 的受限 rollback 兼容路径。
- v1.2：以固定 XDG 用户源和摘要绑定快照重新开放 `default-agent` 的显式
  raw-copy 物化，不把个人内容带入公开 Git。
- v1.3：为 `global-agents` 加入确定性托管区段契约和只读 marker
  识别；写入、首次认领和 ownership proof 仍未启用。
- v1.4：加入 provider-neutral 外部顾问契约，以项目 label 精确绑定需求与架构、
  疑难排障和发布前独立复核，provider 执行仍留在核心仓库之外。
- v1.5：加入可选顾问可靠性控制面，以本机哈希账本、single-flight、严格状态机和
  `UNKNOWN` 对账门禁协调外部适配器；不引入网络、浏览器、凭据或远端会话状态。
- v1.6：为 `global-agents` 开放显式认领的 proof-gated managed-section 写入；新增
  ownership proof v2、backup manifest v2、有序目标/proof 补偿事务、崩溃恢复入口和
  release archive 隔离消费者烟测。
- v1.6.1：补充 `global-agents` 的 exact marker、复杂既有规则 opt-out 和显式认领
  onboarding，并让计划中的冲突修复提示直接区分“保持用户自管”与“安全 opt-in”。
- v1.7：加入会话线程上限 3、需要完整 transport 的默认子代理高成本 MCP 隔离、
  audit-only 子代理资源建议，以及带原子 PID 租约的根会话 MCP 启动准入。
- v1.7.1：明确准入只覆盖显式包装的 stdio 启动；ChatGPT App 内置 `node_repl`
  仅以只读进程观测呈现，不计入受管租约。
- v1.7.2：高成本 MCP 进程探针改为精确服务命令匹配，避免沙箱、配置和父命令参数
  中的名称造成重复计数与错误降级。
- v1.8.0：把首批可共享 Codex skills 作为脱敏源码纳入公开 release input，并用
  `manifests/skills.json` 绑定本地 source tree SHA-256，`skill-audit` 与
  `update --check` 均拒绝摘要漂移。
- v1.8.1：把系统化排障与完成前验证 skills 纳入共享清单，并拒绝共享 skill 中的
  旧 `superpowers:` 命名空间引用。

## 项目级工具策略

mise、direnv、Repomix、pre-commit/Lefthook 和 just/Task 都不是核心运行时。它们只能作为可选检测、证据打包或仓库局部开发工具，不能形成第二套环境真相。

`inventory` 只报告这些可选命令是否可用，并报告当前工作区根目录是否已有
AGENTS、`.codegraph/` 和 Stop Hook opt-in marker。检测结果不包含绝对路径，
不会安装工具、启用 Hook 或自动执行 `codegraph init`。CodeGraph 的 MCP/runtime
可用性仍由宿主会话决定，不能从 `.codegraph/` 目录单独推断。可选工具探测只
查询命令是否存在，不执行这些命令；核心工具版本仍通过既有 `--version` 探针
采集，因此 inventory 应只在用户信任的 PATH 中运行。

项目上下文继续由 `AGENTS.md` 层级和既有 project-context-bootstrap 管理。

## 可选外部证据边界

`manifests/advisor.json` 定义 provider-neutral 的顾问交换边界。顾问标题必须按
唯一精确的项目 label 绑定，外部回复保持 `advisory-only`，provider 适配器、
账号、会话和浏览器状态不进入核心。详见 `docs/advisors.md` 和 ADR-0008。

`manifests/advisor-runtime.json` 定义可选的可靠性控制面。它用项目 label 与顾问
类型的摘要建立 single-flight，只持久化请求/回复摘要和有界状态。发送、读取、
模型检查和 Chrome 兜底仍由外部适配器执行；详见 `docs/advisor-runtime.md` 和
ADR-0009。

`manifests/research.json` 定义 provider-neutral 的证据交换边界，ChatGPT Deep
Research 是当前参考实现。只有外部证据缺口同时需要多步骤和多来源时才显式
使用；快速事实查询使用 Search，本地代码与运行态不向外部路由。

研究请求必须脱敏，输出必须带引用、时效、矛盾证据和限制，并保持
`advisory-only`。架构取舍可以再交给可选的需求/架构顾问；实际决定进入 ADR，
实现和验证仍由 Codex 与维护者在本地完成。研究输出不得直接驱动 profile、
plan、apply、Git、迁移或发布。详见 `docs/research.md` 和 ADR-0004。

## 重新评估触发条件

- 需要管理约二十台以上 Mac 或企业 fleet；
- OS 级复现成为核心目标；
- 合规规则使内置 explain policy 不可维护；
- 多语言 runtime 复现成为产品主要职责；
- POSIX shell 无法安全表达新的多资源事务或真实迁移；
- Codex 提供稳定的分层配置或 config merge 接口。

关键架构决定记录在 `docs/adr/`。
