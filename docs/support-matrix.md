# 支持矩阵

## 平台

| 能力 | v1.5 支持状态 |
|---|---|
| macOS arm64 | 支持 |
| macOS x86_64 | 支持 |
| Linux / Windows | 可做只读源码检查，但不属于受支持运行平台 |
| 企业 fleet | 不支持；当前定位为单机/少量 Mac |

## 命令与写入边界

| 命令 | 是否写入 | 依赖 |
|---|---|---|
| `doctor` | 否 | `jq` 可选；缺失时使用有限的 `plutil` fallback |
| `inventory` | 否 | 系统命令；可选工具和工作区 marker 仅检测，不安装或启用 |
| `init` / `import` / `plan` | 否 | `jq`；只有选择 chezmoi managed 目标时才需要 `chezmoi` |
| `audit` | 否 | `jq` |
| `advisor-runtime capabilities/status/active/doctor` | 否 | `jq`；不创建状态、不联网 |
| `advisor-runtime` mutation | 是，仅 XDG 哈希账本 | `jq`；不发送 provider 请求或控制浏览器 |
| `update --check` | 否 | `jq`；候选必须是显式本地目录 |
| `migrate --check` | 否 | `jq` |
| `apply` | 是，仅 selected `managed` target 与 XDG state | `jq`；chezmoi 依赖按所选 materializer 决定 |
| `rollback` | 是，仅对应 run 的 managed target、符合历史降级例外的 imported target 与 XDG state | `jq` |
| `bootstrap --dry-run` | 否 | jq 缺失时仅提供部分诊断 |

Homebrew 只用于声明和检查工具集合；核心命令不会自动安装、升级或删除 Homebrew 软件。

v1.5 的 `default-agent` 是默认关闭的 `managed + raw-copy` 目标。安全固定 XDG
用户源、个人 profile、既有文件 adopt 和精确 plan digest 必须同时满足；v1.0
历史 run 仍可在摘要、路径和未漂移检查全部通过时撤销。

v1.5 的 `global-agents` 托管区段能力仅提供 exact-line marker 检测。
缺失、无标记、非法标记和有效标记均不产生写权限，不改变上表的 v1.5 发布支持
边界。

## Codex 与在线服务

| 能力 | 核心依赖 | 说明 |
|---|---|---|
| Codex CLI | 否 | Doctor 会报告是否存在，但环境契约可独立检查 |
| ChatGPT Pro | 否 | 仅可作为需求、架构或发布前独立顾问 |
| ChatGPT Deep Research | 否 | 仅可作为显式外部证据研究；可用性由外部服务决定 |
| 浏览器登录态 | 否 | 不读取、不迁移、不进入仓库 |
| Advisor runtime | 否 | 可选本机控制面；只保存摘要与状态，不包含在线传输 |
| 插件/MCP 服务 | 否 | 运行态与账号态不属于本项目 |

因此，无法使用 ChatGPT Pro 或 Deep Research 的用户不会失去本项目的计划、对账、受控写入、回滚、兼容检查或发布校验能力。

## 稳定契约

v1.x 内保持兼容的公共面：

- ownership：`managed`、`merged`、`imported`、`ignored`；
- condition：`Ready`、`Drifted`、`Conflict`、`Missing`、`Blocked`；
- plan、profile、environment、inventory、Skill provenance、run state 和 backup manifest schema v1；
- plan 中可选的逻辑 source evidence；不含源内容和绝对路径；
- optional research contract schema v1 及其 `advisory-only` 权限边界；
- optional advisor contract schema v1、精确项目标题绑定及其 `advisory-only` 权限边界；
- optional advisor runtime protocol/schema v1、send-once 与 `UNKNOWN` 对账门禁；
- XDG state 逻辑引用 `xdg:codex-environment`；
- 精确 plan digest 批准与 stale-plan deny；
- 未知 state schema fail closed。

新增可选字段或新 schema 不自动扩大写入范围。破坏这些契约需要新的 major version、迁移说明和 ADR。
