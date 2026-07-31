# 可选外部研究层

ChatGPT Deep Research 被纳入本项目的方式是“外部证据工作流”，不是运行时
依赖、第四个固定顾问或自动执行代理。没有 ChatGPT 账号、Pro 套餐、浏览器
登录态或网络时，Doctor、plan、apply、rollback、update 和 migration 等本地
核心能力仍照常工作。

机器可读边界由 `manifests/research.json` 和
`schemas/research-contract.schema.json` 定义；可复制的脱敏请求位于
`templates/deep-research-request.md`。

## 什么时候使用

只有同时满足以下条件，才适合显式启动 Deep Research：

1. 决策缺少外部、当前或较冷门的事实；
2. 需要多步骤研究；
3. 需要比较多个来源。

快速事实或单一当前信息优先使用 Search。本地代码调用链、当前工作树、运行
日志和测试结果应由本地工具直接核验；需要暴露敏感上下文才能研究的问题不得
路由到外部服务。

OpenAI 的说明将 Deep Research 定位为多步骤研究能力，可使用公开网页、用户
上传文件和已启用的应用，并生成带引用和来源链接的结构化报告。可用性和使用
额度会随套餐、地区和工作区而变化：

- [Deep Research in ChatGPT](https://help.openai.com/en/articles/10500283-deep-research-in-chatgpt)
- [Search and Deep Research](https://openai.com/academy/search-and-deep-research/)
- [Introducing deep research](https://openai.com/index/introducing-deep-research/)

这些产品事实只描述当前参考实现，不构成本项目的可用性承诺。
本项目 v1 的默认允许输入仍只限脱敏问题、公共仓库证据和用户明确批准的
非敏感文件；账号内应用数据不因产品支持而自动获得发送授权。

## 工作流

```text
local evidence
  -> identify an external evidence gap
  -> choose Search, Deep Research, or no network
  -> sanitize the minimum request
  -> explicitly run the external research
  -> verify material citations and freshness
  -> optionally ask the architecture advisor for a project-specific tradeoff
  -> record a decision in an ADR when needed
  -> implement and validate locally
```

Deep Research 回答“外部世界有哪些证据”。需求/架构顾问回答“这些证据对
本项目意味着什么”。Codex 和维护者决定“是否以及如何实现”。只有涉及架构
取舍时，研究报告才需要可选地交给顾问；事实查询和普通实现问题不强制经过
顾问。

## 隐私与存储

外部请求必须先完成模板中的隐私检查。禁止发送：

- 凭据、访问令牌、Cookie、私钥或账号标识；
- 原始私有源码、原始日志、会话数据和个人绝对路径；
- 未经用户明确批准的本机文件；
- 为完成研究并不必要的浏览历史、记忆或运行态。

公共 Git 最多保存脱敏摘要、引用列表和 ADR 引用。原始研究对话、上传材料、
会话标识和账号状态不进入仓库，也不由本工具同步或迁移。

## 证据质量

研究输出必须包含来源链接、关键主张到来源的可追溯关系、时间范围、矛盾
证据、信息缺口和限制。来源优先级为：

1. 官方文档；
2. 官方源码仓库；
3. 官方发布说明；
4. 一手研究；
5. 可信二手来源。

报告状态只能是 `READY`、`NEED_EVIDENCE` 或 `BLOCKED`。`READY` 表示证据
足以进入本地复核，不表示建议已经获批。

## 权限边界

外部研究输出始终是 `advisory-only`：

- 不能直接成为 profile、plan 或 apply 输入；
- 不能授权修改本机状态；
- 不能授权 Git、合并、发布或迁移；
- 不能替代源码、编译器、测试、Doctor 或人工确认。

v1 不提供 `codex-env research`、ChatGPT API 集成、自动浏览器控制或研究报告
索引。若未来确有大量可复用研究工件需要管理，必须通过新的 ADR 重新评估。
