# ADR-0011：先审计后执法的资源准入

- 状态：Accepted
- 日期：2026-08-01
- 探针修订：2026-08-02（v1.7.2）

## 背景

Codex 同时运行多个任务和子代理时，每个会话可能独立拉起 MCP 进程。固定的高并发
上限无法反映内存、负载、交换空间和高成本 MCP 进程的实时压力；上游子代理或 MCP
生命周期异常还可能把一次峰值放大为持续卡顿和代理超时。

## 决策

第一阶段采用两层止血和一个只读观测面：

1. MultiAgentV2 的会话线程硬上限设为 3，即一个 root 加最多两个子代理。
2. 默认子代理的用户自管 raw-copy source 为 `node_repl` 与 CodeGraph MCP 重申完整
   `command` 或 `url`，再设置 `enabled=false`，避免继承主会话的高成本服务。公开
   模板不携带机器路径，也不发布无法解析的 enabled-only MCP 表。
3. `resource-admission` 只读采集内存空闲比例、归一化一分钟负载，并在可用时采集
   swap/物理内存比例与高成本 MCP 进程数，输出 `GREEN`、`YELLOW`、`RED` 或
   `UNKNOWN` 建议。进程计数只匹配实际 `node_repl` 可执行命令和由 Node 启动的
   `node_modules/.bin/codegraph serve --mcp` 服务；名称仅出现在其他命令参数中不算
   一个服务实例。
4. `PreToolUse` Hook 只精确匹配 `spawn_agent|Agent`，仅追加审计上下文，不发出
   permission decision，不阻断工具。

`GREEN` 建议最多再开两个子代理，`YELLOW` 只建议串行一个，`RED` 和
`UNKNOWN` 都建议不再创建。静态线程上限始终是硬边界；本阶段的动态结果只是可观察
建议，不伪装成已经实现的全局调度器。

## 边界

- 命令不联网、不写本机状态、不终止进程，也不重启 Codex、代理、Chrome 或 MCP。
- 缺少必需探针时返回 `UNKNOWN`，但 audit-only Hook 仍以成功状态退出。
- 进程探针是 exact-command best-effort 观测；未识别的新启动形态不会通过宽泛子串
  猜测补计，需在取得真实命令证据后更新匹配和回归测试。
- 不建立跨 Codex 任务的租约、令牌桶或共享 MCP gateway，也不声称能修复上游进程
  生命周期泄漏。
- CodeGraph 是否初始化仍由各项目显式决定；本 ADR 不批量修改其他仓库。

## 后续触发条件

只有在收集到足够审计样本、证明误报率可接受，并设计出带 TTL、进程存活校验和崩溃
回收的跨任务租约后，才通过新 ADR 评估 deny 执法。共享 MCP gateway 或项目级
CodeGraph root 迁移同样需要独立评估，不能由本阶段隐式启用。
