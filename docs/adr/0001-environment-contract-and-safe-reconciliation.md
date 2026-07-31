# ADR-0001：采用环境契约与安全对账模型

## 状态

Accepted

## 日期

2026-07-30

## 背景

项目需要把一套个人 macOS Codex 工作环境整理成任何用户都能安全采用的开源产品。公开仓库不能成为维护者个人 dotfiles，也不能复制认证、会话、记忆、运行数据库、浏览器状态或机器路径。

环境管理同时存在四类事实：

- Git 中的 desired contract；
- 用户自行维护的 profile；
- 本机 observed state；
- 仓库外的 secrets 和 runtime state。

既有 `chezmoi`、Homebrew Bundle 和只读 Doctor 已覆盖文件物化、依赖集合与诊断，但缺少统一的 ownership、plan、condition、provenance 和拒绝解释契约。

## 决策驱动因素

- 默认不得破坏已有环境；
- 核心能力不能依赖 ChatGPT Pro 或其他在线顾问；
- 写入前必须可以审查和复核；
- 本机事实不能进入公开 Git；
- 依赖和维护成本必须保持较低；
- 第三方用户不应 fork 核心源码才能维护个人配置。

## 考虑过的方案

### 方案一：公开完整 dotfiles

优点是实现直接。缺点是所有权冲突、隐私泄露和升级覆盖风险无法可靠解决。

### 方案二：采用 Nix、Ansible 或完整基础设施平台

它们具备更强的系统复现或 fleet 管理能力，但当前目标只是少量 macOS 主机上的 Codex 环境，复杂度和依赖超过收益。

### 方案三：保留轻量底座并吸收成熟工程契约

继续使用 Git、chezmoi 和 Homebrew Bundle；借鉴 Terraform/OpenTofu 的 plan/apply/state、Argo CD/Kubebuilder 的 desired/observed/conditions、OPA 的可解释策略以及 in-toto/SLSA 的 provenance 字段。

## 决策

采用方案三。

`codex-environment` 定位为：

```text
environment contract + safe reconciliation layer
```

而不是 dotfiles framework、任务平台、AI 工作流编排器或开发工作站操作系统。

以下五项成为稳定产品契约：

1. 每次 mutation 必须绑定可复核 plan。
2. 没有显式 ownership 就不得覆盖。
3. 每个受管资产必须保留来源证据。
4. observed state 是本机事实，不进入公开 Git。
5. 每个拒绝必须说明 what、why、risk 和 remediation。

v0.1 只实现 Safe Observer；`apply` 在锁、备份、过期计划检测和 rollback 可验证之前保持关闭。该阶段性限制已由 [ADR-0002](0002-controlled-managed-target-transactions.md) 中的 managed-only transaction 决策满足并替代。

## 后果

### 正面

- 新用户可以先观察和评估，不会被静默接管；
- 个人配置、机器状态与公开工具边界清晰；
- 后续 apply、迁移和发布可以围绕稳定契约逐步实现；
- ChatGPT Pro、Repomix、mise 等能力可以作为可选适配器而非核心依赖。

### 负面

- v0.1 不能一键完成新机器配置；
- `AGENTS.md` 的语义合并仍需单独设计；
- Homebrew 只能保证依赖集合，不能保证 bottle 或精确版本一致；
- 既有 unmanaged Skills 的 provenance 需要用户逐项认领。

## 重新评估条件

- 目标扩展到企业 fleet 或大量 Mac；
- OS 级复现成为核心目标；
- 策略规则数量和合规要求使内置规则不可维护；
- POSIX shell 无法可靠承载受控写入和迁移模型。

## 参考

- [OpenTofu](https://github.com/opentofu/opentofu)
- [Argo CD](https://github.com/argoproj/argo-cd)
- [Kubebuilder](https://github.com/kubernetes-sigs/kubebuilder)
- [Open Policy Agent](https://github.com/open-policy-agent/opa)
- [in-toto](https://github.com/in-toto/in-toto)
