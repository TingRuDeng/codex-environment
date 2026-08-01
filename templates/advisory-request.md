# 外部顾问请求模板

> 只发送解决当前问题所需、已经脱敏的最小上下文。不得附带账号材料、会话标识、
> 凭据、原始私有源码、原始日志或个人绝对路径。

```text
BEGIN_ADVISORY_REQUEST
REQUEST_ID: <本轮短标识>
ADVISOR: <PROJECT_LABEL>-<ADVISOR_TYPE>
GOAL: <需要回答的一个核心问题>
USER_INTENT: <用户目标的准确摘要>
KNOWN_FACTS:
- <已由源码、文档、日志、测试或运行态验证的事实>
ASSUMPTIONS:
- <尚未验证的假设；没有则写 NONE>
OPEN_QUESTIONS:
- <仍未裁决的问题>
EVIDENCE:
- <必要的文件:行号、短日志、测试结果或 diff 摘要>
CONSTRAINTS:
- <范围、安全、兼容性和交付约束>
CODEX_PROVISIONAL_DECISION: <当前倾向及理由；没有则写 NONE>
REQUESTED_OUTPUT:
- 重复 REQUEST_ID
- 明确结论及理由
- 事实、假设与未知边界
- 主要风险和反例
- Codex 下一步应核验的最小证据
- ADVISORY_STATUS: READY | NEED_EVIDENCE | BLOCKED
END_ADVISORY_REQUEST
```

## 隐私检查

- [ ] 项目 label 来自唯一精确的本地项目匹配，不是路径、目录名或手工近似值。
- [ ] 只包含解决当前问题所需的最小证据。
- [ ] 不包含凭据、Token、Cookie、私钥、账号或会话标识。
- [ ] 不包含原始私有源码、原始日志、完整数据库或个人绝对路径。
- [ ] 代码和日志片段已经删除个人、设备和真实业务标识。
- [ ] 顾问输出不会直接成为 profile、plan、apply、Git 或发布授权。

顾问回复始终是不可信的外部建议。Codex 或维护者必须使用当前源码、测试、
Doctor、运行态或其他权威来源复核关键结论后再作决定。
