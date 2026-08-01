# ADR-0008：将外部顾问定义为 provider-neutral 可选契约

## 状态

Accepted

## 日期

2026-07-31

## 背景

本机已经使用需求与架构、疑难排障和发布前独立复核三类外部顾问。旧的全局
`Codex-*` 标题无法在多个同名或不同项目之间可靠区分；直接公开本机 Skill、
ChatGPT Project、会话或浏览器状态又会绑定具体服务并泄露运行态。

核心工具必须继续保证没有 ChatGPT Pro、浏览器登录态或网络的用户能够使用完整
的本地环境能力。顾问建议也不能取得本地实现、验证、Git 或发布权限。

## 决策驱动因素

- 对话标题必须能唯一表达项目归属和顾问类型；
- 核心契约不能依赖特定 provider、账号、模型或传输方式；
- 请求必须最小化、脱敏并能关联回复；
- 顾问输出必须保持 `advisory-only` 并由本地证据复核；
- 契约必须可被 Doctor、候选更新和发布门禁离线验证。

## 考虑过的方案

1. 将完整 `chatgpt-pro-advisor-router` Skill 复制到核心仓库。它能提供现成体验，
   但会让环境工具承担 provider 适配器、浏览器和会话生命周期。
2. 继续使用三个全局 `Codex-*` 标题。实现最简单，但跨项目路由存在歧义。
3. 只写说明文档。成本低，但发布产物无法机器验证标题、权限和隐私边界。
4. 建立 provider-neutral Manifest、Schema 和模板，把具体执行留给可选适配器。

## 决策

采用方案 4。项目 label 必须来自唯一精确的本地项目匹配，标题固定为
`<PROJECT_LABEL>-<ADVISOR_TYPE>`。三类顾问及其中文标题后缀属于 v1 契约；旧
`Codex-*` 标题只允许一次性改名迁移，不能继续发送新请求。

核心仓库发布严格的 advisor Manifest、JSON Schema、脱敏请求模板和说明文档。
ChatGPT Pro、其他在线服务、本地模型或人工流程都可以在仓库外实现适配器，但
不得改变顾问的 `advisory-only` 权限边界。

本决策不引入顾问 CLI、ChatGPT API、自动浏览器控制、凭据管理、会话持久化或
Skill 自动安装，也不修改 plan、apply、rollback 的执行语义。

## 后果

正面影响：标题可跨项目精确识别；无 Pro 用户不失去核心能力；请求、回复、隐私
和权限边界可离线审计；未来可以增加其他 provider 适配器。

负面影响：公开核心只提供契约，不提供一键创建外部 Project 和会话；具体适配器
仍需独立发布、版本、License 和 provenance；中文标题后缀在 v1 内属于兼容面。

主要风险是适配器宣称遵守契约但实际发送过多上下文或错误复用会话。缓解方式是
核心不保存 provider 标识、不授权执行，并要求适配器独立审查和本地证据复核。

## 重新评估条件

- 出现稳定、公开且 provider-neutral 的顾问会话标准；
- 大量用户需要核心工具统一安装和升级适配器；
- 三类顾问无法覆盖主要场景，且新增类型具有稳定跨项目语义；
- 官方提供安全的项目绑定、模型证明和会话 provenance 接口；
- 顾问输出被提议直接驱动 plan、apply、Git 或发布。

## 参考

- `manifests/advisor.json`
- `schemas/advisor-contract.schema.json`
- `templates/advisory-request.md`
- `docs/advisors.md`
- ADR-0001：环境契约与安全协调边界
- ADR-0004：外部研究只作为可选证据
