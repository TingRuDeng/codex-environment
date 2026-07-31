# 贡献指南

感谢参与 `codex-environment`。本项目优先保证安全边界、可解释计划和最小依赖。

## 开始之前

- 不要提交凭据、个人配置、机器清单、日志或运行态。
- 不要把 XDG 用户 desired source、其副本或含个人 instructions 的 fixture 提交
  到仓库；测试只使用明确的合成内容。
- 不要让工具静默接管既有文件。
- 新的写操作必须先定义 plan、ownership、backup、rollback 和验证行为。
- 重大架构、公共契约或迁移决策应在 `docs/adr/` 中记录。

## 本地验证

```sh
find scripts -type f -exec sh -n {} +
find manifests migrations profiles schemas chezmoi -type f -name '*.json' -exec jq empty {} +
./tests/run.sh
./scripts/doctor
```

文档改动至少执行：

```sh
git diff --check
```

## 变更原则

- 保持 POSIX shell 兼容，除非已有 ADR 决定更换实现语言。
- 优先扩展现有契约，不引入第二套任务、上下文或环境管理系统。
- 行为变更必须补充 fixture 或回归测试。
- 可选项目工具只做检测和建议，不默认接管用户仓库。
- Pull Request 应说明改动目的、影响范围、验证证据和剩余风险。
- state schema 只有在布局真实变化时才升级；每个真实迁移必须登记脚本 digest、备份、验证和回滚测试。
- 发布变更应核对 `VERSION`、environment contract、compatibility manifest、
  research contract、CHANGELOG 和 tag 规则。
