#!/bin/sh

codex_env_repo_root() {
  (
    CDPATH= cd -P -- "$CODEX_ENV_SCRIPT_DIR/.." 2>/dev/null
    pwd
  )
}

codex_env_state_dir() {
  if [ -n "${XDG_STATE_HOME:-}" ]; then
    case "$XDG_STATE_HOME" in
      /*)
        printf '%s/%s\n' "$XDG_STATE_HOME" "codex-environment"
        ;;
      *)
        codex_env_die "XDG_STATE_HOME must be an absolute path"
        ;;
    esac
  else
    case "${HOME:?HOME is required}" in
      /*)
        printf '%s/%s\n' "$HOME/.local/state" "codex-environment"
        ;;
      *)
        codex_env_die "HOME must be an absolute path"
        ;;
    esac
  fi
}

codex_env_state_reference() {
  printf 'xdg:codex-environment\n'
}

codex_env_have() {
  command -v "$1" >/dev/null 2>&1
}

codex_env_die() {
  printf 'ERROR: %s\n' "$*" >&2
  exit 1
}

codex_env_use_jq() {
  case "${CODEX_ENV_JSON_BACKEND:-auto}" in
    auto)
      codex_env_have jq
      ;;
    jq)
      codex_env_have jq
      ;;
    plutil)
      return 1
      ;;
    *)
      return 1
      ;;
  esac
}

codex_env_json_lint() {
  codex_env_json_file=$1
  if codex_env_use_jq; then
    jq empty "$codex_env_json_file" >/dev/null
    return
  fi
  if codex_env_have plutil; then
    plutil -convert json -o /dev/null "$codex_env_json_file" >/dev/null
    return
  fi
  return 127
}

codex_env_json_get() {
  codex_env_json_file=$1
  codex_env_json_path=$2
  if codex_env_use_jq; then
    jq -r ".$codex_env_json_path" "$codex_env_json_file"
    return
  fi
  if codex_env_have plutil; then
    plutil -extract "$codex_env_json_path" raw -o - "$codex_env_json_file"
    return
  fi
  return 127
}

codex_env_sha256_file() {
  codex_env_digest_file=$1
  if codex_env_have shasum; then
    shasum -a 256 "$codex_env_digest_file" | awk '{print $1}'
    return
  fi
  if codex_env_have sha256sum; then
    sha256sum "$codex_env_digest_file" | awk '{print $1}'
    return
  fi
  return 127
}

codex_env_chezmoi_bin() {
  if [ -n "${CODEX_ENV_CHEZMOI_BIN:-}" ]; then
    [ -x "$CODEX_ENV_CHEZMOI_BIN" ] || return 127
    printf '%s\n' "$CODEX_ENV_CHEZMOI_BIN"
    return
  fi
  command -v chezmoi 2>/dev/null
}

codex_env_render_target() {
  codex_env_render_source=$1
  codex_env_render_profile=$2
  codex_env_render_target_path=$3
  codex_env_render_output=$4
  codex_env_render_bin=$(codex_env_chezmoi_bin) || return 127
  codex_env_render_data=$(
    jq -cn \
      --arg profile "$codex_env_render_profile" \
      '{
        codexEnvironment: {
          profile: $profile,
          enableCodexPolicy: true
        }
      }'
  ) || return 1
  "$codex_env_render_bin" \
    --source "$codex_env_render_source" \
    --override-data "$codex_env_render_data" \
    cat "$codex_env_render_target_path" >"$codex_env_render_output"
}

codex_env_brew_bundle_check() (
  codex_env_brewfile=$1
  codex_env_brew_cache=$(mktemp -d "${TMPDIR:-/tmp}/codex-environment-brew.XXXXXX")
  trap 'rm -rf "$codex_env_brew_cache"' 0 HUP INT TERM

  HOMEBREW_CACHE="$codex_env_brew_cache" \
    HOMEBREW_NO_ANALYTICS=1 \
    HOMEBREW_NO_AUTO_UPDATE=1 \
    HOMEBREW_NO_ENV_HINTS=1 \
    brew bundle check --file="$codex_env_brewfile" >/dev/null 2>&1
)

codex_env_codex_version() (
  codex_env_version_home=$(mktemp -d "${TMPDIR:-/tmp}/codex-environment-version.XXXXXX")
  trap 'rm -rf "$codex_env_version_home"' 0 HUP INT TERM

  CODEX_HOME="$codex_env_version_home" codex --version
)

codex_env_count_directories() {
  codex_env_count_root=$1
  if [ ! -d "$codex_env_count_root" ]; then
    printf '0\n'
    return
  fi
  find "$codex_env_count_root" -mindepth 1 -maxdepth 1 -type d ! -name '.*' -print |
    wc -l |
    tr -d ' '
}
