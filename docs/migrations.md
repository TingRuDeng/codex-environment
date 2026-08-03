# 状态迁移策略

## 版本轴

`codex-environment` 区分：

1. `VERSION` / `contract_version`：工具发布版本；
2. 每个 JSON 文档自己的 `schema_version`；
3. 本机状态的 `state_schema_version`。

工具从 v0.2 升到 v1.0、从 v1.0 升到 v1.1、从 v1.1 升到 v1.2、从 v1.2
升到 v1.3、从 v1.3 升到 v1.4、从 v1.4 升到 v1.5、从 v1.5 升到 v1.6、
从 v1.6 升到 v1.6.1、从 v1.6.1 升到 v1.7、从 v1.7.0 升到 v1.7.1，
从 v1.7.1 升到 v1.7.2，或从 v1.7.2 升到 v1.8.0，都不代表状态布局必须从
1 升到 2。v1.8.0 的
`manifests/compatibility.json` 仍声明：

```text
minimum=1 current=1 maximum=1
```

已有 v0.2 run/backups/last-success 且没有 metadata 的状态会被识别为 `legacy-v0.2`、state schema 1。下一次成功 apply 会原子写入 `state-metadata.json`，不重写旧 run 或 backup。

## 检查

```sh
./scripts/codex-environment migrate --check
./scripts/codex-environment migrate --check --json
```

检查不创建 state 目录。以下情况直接 `Blocked`：

- state 根或 metadata 是符号链接；
- state 根不是目录；
- metadata 损坏；
- legacy state 含未知顶层条目；
- observed schema 高于当前工具；
- 需要迁移但 registry 没有声明路径。

## 新增真实迁移的要求

只有状态结构确实变化时，才在 `migrations/registry.json` 增加迁移。每个迁移必须：

- 使用单调递增的 `from` / `to`；
- 指向仓库内脚本；
- 绑定脚本 SHA-256；
- 在同一个 XDG exclusive lock 下运行；
- 写入前备份受影响的 state 文件；
- 使用临时文件和原子 rename；
- 校验迁移后 schema 与 digest；
- 在 rollback 前检查迁移后文件没有漂移；
- 具备成功、幂等、写入失败回滚、损坏输入和未知版本测试。

当前 registry 为空，因为 schema 1 仍是 v1.8.0 的稳定受管目标状态格式。可选
advisor-runtime 使用独立的请求账本 schema，不改变该 state schema。空 registry
是“无需迁移”的事实，不是缺失实现。v1.2 引入的用户 source 只存在于 XDG config，
不会写入 state；materializer 与 ownership 的环境契约变化也不重写历史 run。

## 不支持

- 隐式迁移未知 state；
- 自动降级或 reverse migration；
- 修改任意用户文件来修复 state；
- 把本机 state 提交到 Git；
- 对任意目录做通用备份/恢复。
