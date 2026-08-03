# 新 Mac 环境部署 Agent 数据包

这份文档用于直接发给新电脑上的智能体，目标是在新 Mac 上安装和配置一个接近旧电脑的开发与 Codex 工作环境。

## 给智能体的执行提示词

```text
你是新 Mac 环境部署 agent。目标是在这台新电脑上安装和配置一个接近旧电脑的开发/Codex 工作环境。

请按本文档中的 data packet 执行。原则：

1. 先做只读 inventory，确认 macOS 架构、Homebrew 是否存在、当前已安装软件。
2. 安装 required 项；optional 项先列出并等待用户确认，除非用户明确说全装。
3. Node/Python/Go 不固定旧版本，安装执行当天的最新稳定版：Node 用最新 LTS，Python/Go 用官方最新 stable。
4. 不安装 excluded_do_not_install 里的软件。
5. 不迁移 token、cookie、浏览器登录态、shell history、Codex sessions/logs/cache、整包 ~/.codex。
6. iTerm 主题/Profile 和 shell alias 要迁移，但先检查旧配置里的绝对路径和敏感信息。
7. 每一步输出实际执行命令和结果；失败要保留错误，不要静默跳过。
8. 完成后运行版本检查并给出最终安装报告。
```

## Data Packet

```yaml
environment_setup:
  platform:
    os: macOS
    architecture:
      - arm64
      - x86_64
    package_manager: Homebrew

  required_cli:
    - git
    - jq
    - ripgrep
    - chezmoi
    - gh

  required_apps:
    - ChatGPT
    - Google Chrome
    - iTerm2

  codex:
    install: true
    notes:
      - 安装 Codex CLI。
      - 不要整包复制 ~/.codex。
      - 只迁移人工审查后的个人规则/agent 配置。
      - 不迁移 sessions、logs、cache、plugin cache、browser state、tokens。
    codex_environment:
      required: true
      source: TingRuDeng/codex-environment stable release or reviewed local checkout
      checks:
        - 先校验 release SHA256SUMS。
        - 运行 ./scripts/codex-environment version。
        - 运行 ./scripts/codex-environment doctor。
        - 运行 ./scripts/skill-audit。
        - 运行 ./scripts/bootstrap --dry-run。
      custom_instructions:
        global_agents:
          source: chezmoi/dot_codex/AGENTS.md.tmpl
          install_policy:
            - 不直接覆盖 ~/.codex/AGENTS.md。
            - 只有用户确认 opt-in 后，按 README 的 managed-section marker、--adopt 和 plan_digest 流程执行。
        default_agent:
          source: private XDG desired file
          install_policy:
            - 仓库只提供模板。
            - 真实 ~/.codex/agents/default.toml 先放入用户私有 XDG source，再通过 profile、--adopt 和 plan_digest 受控写入。
      shared_skills:
        source: skills/codex
        manifest: manifests/skills.json
        install_policy:
          - 只安装 manifest 中 desired.source.type=local 且 source_drift=0 的条目。
          - 目标目录是 ~/.codex/skills/<skill-id>。
          - 如果目标已存在且内容不同，先备份并展示 diff，不要静默覆盖。
          - 不安装 chronicle、.system、plugin cache、sessions、memories 或 ~/.agents/skills 的全量内容。

  language_runtimes:
    node:
      manager: nvm
      version_policy: latest_lts_at_install_time
      global_tools:
        - pnpm
    python:
      manager: pyenv
      version_policy: latest_stable_at_install_time
      tools:
        - uv
    go:
      version_policy: latest_stable_at_install_time

  optional_cli_ask_before_install:
    - direnv
    - tree
    - wget
    - unar
    - sqlite
    - mysql-client

  optional_apps_ask_before_install:
    - Claude
    - Sourcetree
    - Clash Verge

  config_migration:
    iterm:
      required: true
      migrate:
        - iTerm2 profiles
        - color presets
        - fonts and font size
        - window style
        - key bindings
      candidate_files:
        - ~/Library/Preferences/com.googlecode.iterm2.plist
        - "*.itermcolors"
      warning:
        - 不要整包复制 ~/Library。
        - 导入前检查机器路径和无关历史状态。

    shell_aliases:
      required: true
      candidate_files:
        - ~/.zshrc
        - ~/.zprofile
        - ~/.zshenv
        - ~/.aliases
        - ~/.gitconfig
        - ~/.config
      checks_before_copy:
        - 检查旧机器卷路径、旧用户名路径、代理地址、硬编码 token。
        - 保留 alias、PATH、nvm/pyenv 初始化、git alias。
        - 不迁移 shell history、cache、临时文件。

    ohmyiterm2_shell_layer:
      required: true
      migrate:
        - Oh My Zsh
        - ZSH_THEME="eastwood"
        - plugins=(git)
      warning:
        - ohmyiterm2 不是单纯 iTerm2 Profile，它还会改 zsh、插件、Starship、zmodem 和 iTerm2 plist。
        - 不要默认运行 KingFalse/ohmyiterm2 完整安装器；它会执行 sudo、覆盖 iTerm2 配置、安装旧版 iTerm2、尝试安装 Command Line Tools、lrzsz 和 sshpass。
        - 旧机当前未启用 zsh-autosuggestions、zsh-syntax-highlighting、autojump、starship，也没有 ~/.iterm2_shell_integration.zsh 和 ~/.config/starship.toml。
        - 使用单独的 ohmyiterm2-shell-transfer 包或脱敏模板迁移，不能原样复制旧机 ~/.zshrc。

  excluded_do_not_install:
    - Docker
    - Xcode
    - Android Studio
    - Android SDK
    - Android platform-tools
    - Rust
    - tmux
    - pandoc
    - ffmpeg
    - nginx
    - redis
    - Reqable
    - ClashX Meta
    - Office
    - WPS
    - Numbers
    - TRAE SOLO CN
    - Antigravity IDE

  verification_commands:
    - brew --version
    - git --version
    - jq --version
    - rg --version
    - chezmoi --version
    - gh --version
    - codex --version
    - node --version
    - npm --version
    - pnpm --version
    - python3 --version
    - uv --version
    - go version
```

## 迁移执行要求

如果旧电脑配置文件是通过压缩包、U 盘、网盘或 Git 私有仓库提供的，新电脑上的智能体必须先展开到临时目录，并只复制白名单文件。

复制前必须做差异检查，不要直接覆盖新机已有配置。重点检查：

- 旧机器绝对路径，例如旧机器卷路径、旧用户名目录；
- 代理地址、内网地址和机器专属端口；
- token、cookie、API key、私钥或其他凭据；
- shell history、缓存、日志、Codex sessions 和 runtime state。

只有确认内容属于可迁移配置后，才复制到目标位置。任何不确定项都应列出并等待用户确认。

## 完成报告格式

智能体完成后输出以下内容：

```text
安装完成报告

已安装：
- ...

已迁移配置：
- ...

跳过或未安装：
- ...

版本检查：
- brew: ...
- git: ...
- jq: ...
- rg: ...
- chezmoi: ...
- gh: ...
- codex: ...
- node: ...
- pnpm: ...
- python3: ...
- uv: ...
- go: ...

失败或待用户确认：
- ...
```
