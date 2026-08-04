# 发布流程

## 发布前提

发布必须从已提交、干净且已打 tag 的 Git tree 生成。当前本地 checkout 若没有 commit、tag 或 clean tree，`scripts/release-check` 会 fail closed；它不会自动提交、打 tag 或推送。

版本必须同时满足：

```text
tag without v
  == VERSION
  == manifests/environment.json contract_version
  == manifests/compatibility.json tool_version
  == manifests/research.json contract_version
  == manifests/advisor.json contract_version
  == manifests/advisor-runtime.json contract_version
  == manifests/resource-admission.json contract_version
  == manifests/mcp-admission.json contract_version
```

## 本地门禁

在准备好的 tag checkout 中运行：

```sh
./scripts/release-check \
  --tag v1.8.1 \
  --output dist
```

该命令验证：

- tag 指向当前 HEAD；
- 工作树无 tracked 或 untracked 改动；
- POSIX shell 与 JSON 语法；
- 完整测试和 Doctor；
- 归档不含 `.git`、state、backup、`.env` 或认证文件；
- 发布树文本不含常见凭据形态或个人主目录、数据卷绝对路径；
- 在隔离的 HOME/XDG 目录中解包归档并运行 version、help、bootstrap dry-run、
  resource admission、只读 MCP admission status 和 Doctor，且不产生持久用户配置
  或状态；
- 资产 checksum 可自行复验。

输出：

```text
dist/codex-environment-1.8.1.tar.gz
dist/SHA256SUMS
```

归档直接来自 tag tree，并使用无时间戳 gzip header。它是源码发行物，不是已安装状态或 macOS 二进制。

## GitHub Actions

`.github/workflows/release.yml` 仅在 `v*.*.*` tag push 后触发。它使用固定 commit SHA 的官方 checkout action，执行相同门禁，先创建包含完整资产的 draft release，再发布。

workflow 的 `contents: write` 只用于 GitHub Release。checkout 不持久化凭据，`GH_TOKEN` 只注入最终发布步骤。

维护者仍应在 GitHub 设置中启用：

- tag 保护；
- main 分支保护和必需 CI；
- 最小默认 workflow 权限；
- Private vulnerability reporting；
- 如使用 immutable releases，确保资产先完整进入 draft。

## 校验下载

```sh
shasum -a 256 -c SHA256SUMS
```

不要使用未经 checksum 验证的镜像或 `curl | sh` 安装方式。

## 当前供应链范围

v1.8.1 是 shell、JSON、Markdown、公开 chezmoi source 和脱敏共享 Codex skills
的源码发行物，没有编译二进制，也不包含用户 XDG desired source。因此当前版本要求 checksums，但不
声称提供：

- 二进制 SBOM；
- artifact attestation；
- 代码签名或 notarization；
- GoReleaser 资产。

若未来引入编译产物或新的运行时依赖，应通过 ADR 重新评估这些门禁。
