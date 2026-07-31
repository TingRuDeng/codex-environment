# Deep Research 请求模板

> 仅提交完成脱敏检查后的必要上下文。不要附带账号材料、会话记录、
> 私有源码、原始日志或个人绝对路径。

## 研究目标

- OBJECTIVE：
- DECISION_CONTEXT：
- TIMEFRAME_OR_AS_OF：

## 已知边界

- KNOWN_FACTS：
- ASSUMPTIONS：
- OPEN_QUESTIONS：
- EXCLUSIONS：

## 来源策略

- SOURCE_POLICY：
  - 优先使用官方文档、官方源码仓库、官方发布说明和一手研究；
  - 为会影响决策的当前事实提供可直接打开的来源链接；
  - 区分事实、来源中的观点和研究者推论；
  - 报告相互矛盾的证据、信息缺口和时效边界；
  - 快速、单一事实查询改用 Search，不启动 Deep Research。

## 隐私检查

- [ ] 问题描述已最小化并脱敏。
- [ ] 不包含凭据、访问令牌、Cookie、私钥或账号标识。
- [ ] 不包含原始私有源码、原始日志、会话数据或个人绝对路径。
- [ ] 所有附加文件均为用户明确批准的非敏感材料。
- [ ] 不要求保存原始研究对话、上传材料或会话标识。

## 期望输出

请按以下结构返回：

1. SUMMARY
2. FINDINGS
3. CITATIONS
4. UNCERTAINTY
5. LIMITATIONS
6. RESEARCH_STATUS：`READY`、`NEED_EVIDENCE` 或 `BLOCKED`

每项关键结论应能追溯到来源。研究结果只作为外部证据，不得授权修改本机
文件、执行 Git 操作或发布；Codex 或维护者会独立复核后再作决定。
