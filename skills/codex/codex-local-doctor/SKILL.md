---
name: codex-local-doctor
description: 当用户要求检查 Codex 本地安装、配置、Goal/Checkpoint 规则、Hooks、multi_agent_v2、默认子代理、资源准入、CodeGraph、项目上下文包、外置盘或日志存储健康状态时使用；默认只读诊断，不自动修复。
---

# Codex 本地 Doctor

## 目标

对这台机器的 Codex 开发环境做可复核的只读检查，并把配置错误、版本漂移和可选能力缺失分开报告。

## 默认执行

运行：

```bash
~/.local/bin/codex-local-doctor
```

如果没有安装本地 wrapper，也可以直接运行：

```bash
python3 ~/.codex/skills/codex-local-doctor/scripts/doctor.py
```

需要机器可读结果时加 `--json`。需要连同原生 `codex doctor --json` 一起检查时加 `--native`；原生检查有 20 秒超时，超时只报告警告，不继续无界等待。

## 检查范围

- 当前 Codex CLI 与常见重复安装的版本。
- `config.toml` 的 TOML 语法、Goal 能力、`multi_agent_v2`、Hooks 和 TUI 状态栏。
- 全局 `AGENTS.md` 的 Goal 启用、Checkpoint、完成、阻塞和恢复规则。
- `agents/default.toml` 的默认模型、推理强度、图像开关，以及通过完整
  `command`/`url` transport 加 `enabled=false` 实现的高成本 MCP 隔离。
- 用户级 `SessionStart`、`Stop` 与精确匹配子代理派发的 audit-only
  `PreToolUse` Hook 是否接线并已信任。
- `resource-admission` 的只读契约、当前状态、会话线程硬上限和建议新增子代理数。
- CodeGraph MCP 二进制、版本，以及当前仓库已有索引的状态。
- 当前仓库是否存在 `project-context-bootstrap` 的 authority pack。
- 内置盘、可选外置盘和 `logs_2.sqlite` 的存储位置。外置盘检查默认关闭；
  需要时通过 `CODEX_LOCAL_DOCTOR_EXTERNAL_VOLUME` 指定本机路径。

## 边界

- 默认不联网、不写日志、不修改配置、不安装或更新软件。
- 不执行 `codegraph init`、`codegraph sync` 或其他索引写操作。
- 不读取或输出认证文件、Token、Cookie、会话 ID 或完整唯一标识。
- 诊断发现问题后，先向用户说明证据和影响；只有用户明确授权才修复。
