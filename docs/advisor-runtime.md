# 可选顾问可靠性运行时

`advisor-runtime` 是自 v1.5 起提供的本机可靠性控制面。它解决“发送调用报错或超时后，
无法判断请求是否已经进入顾问会话”的问题，但不实现 ChatGPT、浏览器或任何其他
provider 的传输。

没有该运行时、`jq`、网络或在线顾问时，`doctor`、`plan`、`apply`、`rollback`、
`update` 和 migration 等核心能力仍然可用。

## 能力边界

运行时只做四件事：

1. 用请求摘要登记一次咨询；
2. 对同一项目 label 与顾问类型执行 single-flight；
3. 以严格状态机阻止未知结果下的重复发送；
4. 在 XDG state 中原子保存可恢复的最小账本。

它不联网、不控制浏览器、不选择模型、不保存凭据，也不保存 provider Project、
对话或消息 ID。请求、回复、项目 label 和顾问标题都不会写入账本；项目 label 只在
内存中参与生成不可逆的 route-key 摘要。

公开入口为：

```sh
codex-environment advisor-runtime capabilities --json
codex-environment advisor-runtime doctor --json
```

从源码 checkout 使用时也可以运行 `./scripts/codex-environment advisor-runtime ...`。
若需要让外部 Skill 通过 `PATH` 发现它，可以把 `scripts/codex-environment` 加入
`PATH`，或在自己的 `~/.local/bin` 中创建指向该入口的符号链接。本项目不会自动
修改 shell 配置或安装该链接。

## 状态机

正常路径是：

```text
PREPARED
  -> SUBMITTING
  -> SUBMITTED_CONFIRMED
  -> RESPONSE_OBSERVED
  -> CAPTURED
  -> VERIFIED
```

`VERIFIED` 只表示 Codex 或维护者已经完成本地复核，不表示顾问成为事实来源，也不
授权修改项目、Git、PR 或 Release。

发送调用超时、断线或返回含糊结果时必须进入：

```text
SUBMITTING -> UNKNOWN
```

`UNKNOWN` 不能直接执行 `begin-send`。适配器必须使用相同 `REQUEST_ID` 只读检查
具体 turn：

- 已找到请求：`reconcile --outcome accepted`，进入 `SUBMITTED_CONFIRMED`，不得重发；
- 明确确认请求不存在：`reconcile --outcome absent`，回到 `PREPARED` 并增加 attempt；
- 仍无法判断：`reconcile --outcome inconclusive`，保持 `UNKNOWN`。

只有第二种结果允许再次发送。原生 Codex App 传输失败后，Chrome 也必须遵守这条
门禁；Chrome 是确认未提交且原生能力不可用后的最后兜底，不能因列表级
`systemError`、同步延迟或发送调用报错而立即重发。

发送开始前明确发现的鉴权失败和限流分别进入 `AUTH_REQUIRED` 与
`RATE_LIMITED`。一旦已经执行 `begin-send`，包括鉴权、限流、超时和连接错误在内
的任何发送阶段失败都必须进入 `UNKNOWN`，因为错误名称本身不能证明远端未接收。
恢复命令会回到错误发生前记录的安全状态：发送前错误回到 `PREPARED`，已确认提交
后的读取错误回到 `SUBMITTED_CONFIRMED` 或后续状态，因此不会把一次读取故障变成
重复咨询。

## Provider 适配器协议

适配器应按以下顺序使用运行时：

1. 通过 `PATH` 查找 `codex-environment`，并要求 `capabilities --json` 返回
   `protocol_version=1`；不可用时继续既有 provider 流程，不把运行时变成硬依赖。
2. 构造并完成脱敏复核后，计算请求文件的 SHA-256。
3. 调用 `prepare`，传入短 `REQUEST_ID`、精确项目 label、固定 advisor type、摘要和
   `--privacy-reviewed`。
4. 在真正调用一次 provider 发送前调用 `begin-send`，并记录 transport class。
5. 只有读取到包含相同 `REQUEST_ID` 的用户 turn 后才调用 `confirm-submitted`；
   `begin-send` 后任何未获确认的错误都调用 `mark-unknown`，然后只读对账。
6. 回复出现后只保存回复摘要；完成字段与隐私检查后依次调用
   `observe-response` 和 `capture`。
7. Codex 用源码、测试或真实运行证据复核关键结论后才调用 `verify`。

所有 mutation 命令都要求原始 `request-digest`。这会阻止恢复过程把同一个
`REQUEST_ID` 静默绑定到另一份请求，但运行时无法证明 provider 实际发送的字节；
适配器仍必须保证被发送内容与已计算摘要的内容一致。

## 本机状态与恢复

账本位于逻辑位置：

```text
xdg:codex-environment/advisor-runtime/requests/<REQUEST_ID>.json
```

实际根目录遵循 `${XDG_STATE_HOME:-$HOME/.local/state}`，权限为目录 `0700`、文件
`0600`。每次 mutation 使用独立于 apply/rollback 的短时锁和同目录原子替换；它
不会阻塞受管目标事务。

进程在收到 `SIGKILL`、主机断电或文件系统异常时可能留下
`advisor-runtime/lock/`。运行时故意 fail closed，不自动猜测锁是否失效。先运行
`advisor-runtime doctor --json`，再核对本机 `owner.json` 的 PID 与时间，确认没有
进程使用后人工保存现场并处置。

账本只允许有界状态字段、摘要、时间戳、transport class、错误分类和对账结果。
禁止写入原始请求、原始回复、项目名、顾问标题、个人绝对路径、Cookie、Token、
账号或任何远端标识。
