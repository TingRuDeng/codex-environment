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

codex_env_config_home() {
  if [ -n "${XDG_CONFIG_HOME:-}" ]; then
    case "$XDG_CONFIG_HOME" in
      /*)
        printf '%s\n' "$XDG_CONFIG_HOME"
        ;;
      *)
        codex_env_die "XDG_CONFIG_HOME must be an absolute path"
        ;;
    esac
  else
    case "${HOME:?HOME is required}" in
      /*)
        printf '%s\n' "$HOME/.config"
        ;;
      *)
        codex_env_die "HOME must be an absolute path"
        ;;
    esac
  fi
}

codex_env_source_name() {
  codex_env_source_reference=$1
  case "$codex_env_source_reference" in
    xdg-config:codex-environment/sources/*)
      codex_env_source_basename=${codex_env_source_reference#xdg-config:codex-environment/sources/}
      ;;
    *)
      return 1
      ;;
  esac
  printf '%s\n' "$codex_env_source_basename" |
    grep -E '^[A-Za-z0-9][A-Za-z0-9._-]*$' >/dev/null 2>&1 || return 1
  printf '%s\n' "$codex_env_source_basename"
}

codex_env_source_absolute() {
  codex_env_source_file=$(codex_env_source_name "$1") || return 1
  codex_env_source_config=$(codex_env_config_home) || return 1
  printf '%s/codex-environment/sources/%s\n' \
    "$codex_env_source_config" "$codex_env_source_file"
}

codex_env_mode_is_safe_source() {
  codex_env_source_mode=$1
  printf '%s\n' "$codex_env_source_mode" |
    grep -E '^[0-7]{3,4}$' >/dev/null 2>&1 || return 1
  codex_env_source_mode_tail=$(printf '%s\n' "$codex_env_source_mode" |
    sed 's/.*\(...\)$/\1/')
  case "$codex_env_source_mode_tail" in
    [0-7][2367][0-7] | [0-7][0-7][2367])
      return 1
      ;;
  esac
}

codex_env_mode_is_private_source_file() {
  codex_env_private_source_mode=$1
  case "$codex_env_private_source_mode" in
    400 | 600 | 0400 | 0600)
      return 0
      ;;
    *)
      return 1
      ;;
  esac
}

codex_env_assert_safe_source() {
  codex_env_safe_source_reference=$1
  codex_env_safe_source=$(codex_env_source_absolute \
    "$codex_env_safe_source_reference") || return 1
  codex_env_safe_config=$(codex_env_config_home) || return 1

  for codex_env_safe_source_dir in \
    "$codex_env_safe_config" \
    "$codex_env_safe_config/codex-environment" \
    "$codex_env_safe_config/codex-environment/sources"; do
    [ -d "$codex_env_safe_source_dir" ] || return 1
    [ ! -L "$codex_env_safe_source_dir" ] || return 1
    codex_env_safe_source_mode=$(codex_env_file_mode \
      "$codex_env_safe_source_dir") || return 1
    codex_env_mode_is_safe_source "$codex_env_safe_source_mode" || return 1
  done

  [ -f "$codex_env_safe_source" ] || return 1
  [ ! -L "$codex_env_safe_source" ] || return 1
  [ -r "$codex_env_safe_source" ] || return 1
  codex_env_safe_source_mode=$(codex_env_file_mode \
    "$codex_env_safe_source") || return 1
  codex_env_mode_is_private_source_file "$codex_env_safe_source_mode"
}

codex_env_file_size() {
  wc -c <"$1" | tr -d ' '
}

codex_env_have() {
  command -v "$1" >/dev/null 2>&1
}

codex_env_tree_scan_pattern() {
  codex_env_scan_root=$1
  codex_env_scan_pattern=$2
  codex_env_scan_tmp=$(mktemp -d \
    "${TMPDIR:-/tmp}/codex-environment-scan.XXXXXX") || return 2
  codex_env_scan_found="$codex_env_scan_tmp/found"
  codex_env_scan_error="$codex_env_scan_tmp/error"

  if ! find "$codex_env_scan_root" \
    -path "$codex_env_scan_root/.git" -prune -o \
    -path "$codex_env_scan_root/artifacts" -prune -o \
    -path "$codex_env_scan_root/dist" -prune -o \
    -path "$codex_env_scan_root/state" -prune -o \
    -type f -exec sh -c '
      pattern=$1
      found=$2
      error=$3
      shift 3
      for file do
        if grep -I -q -E "$pattern" "$file"; then
          : >"$found" || exit 3
        else
          status=$?
          if [ "$status" -ne 1 ]; then
            : >"$error" || exit 3
          fi
        fi
      done
    ' sh "$codex_env_scan_pattern" "$codex_env_scan_found" \
      "$codex_env_scan_error" {} +; then
    : >"$codex_env_scan_error"
  fi

  if [ -e "$codex_env_scan_error" ]; then
    codex_env_scan_result=2
  elif [ -e "$codex_env_scan_found" ]; then
    codex_env_scan_result=0
  else
    codex_env_scan_result=1
  fi
  rm -rf "$codex_env_scan_tmp"
  return "$codex_env_scan_result"
}

codex_env_tree_has_sensitive_content() {
  codex_env_sensitive_root=$1
  codex_env_sensitive_pattern='s'
  codex_env_sensitive_pattern="${codex_env_sensitive_pattern}k-[A-Za-z0-9_-]{20,}|g"
  codex_env_sensitive_pattern="${codex_env_sensitive_pattern}hp_[A-Za-z0-9]{20,}|github_"
  codex_env_sensitive_pattern="${codex_env_sensitive_pattern}pat_[A-Za-z0-9_]{20,}|Bearer[[:space:]]+"
  codex_env_sensitive_pattern="${codex_env_sensitive_pattern}[A-Za-z0-9._-]{20,}|Cookie:[[:space:]]*"
  codex_env_sensitive_pattern="${codex_env_sensitive_pattern}[A-Za-z0-9._~+/=-]{20,}|BEGIN ([A-Z0-9]+[[:space:]]+)*PRIVATE"
  codex_env_sensitive_pattern="${codex_env_sensitive_pattern} KEY"
  codex_env_tree_scan_pattern \
    "$codex_env_sensitive_root" "$codex_env_sensitive_pattern"
}

codex_env_tree_has_personal_absolute_path() {
  codex_env_personal_root=$1
  codex_env_personal_pattern='/User'
  codex_env_personal_pattern="${codex_env_personal_pattern}s/|/Volume"
  codex_env_personal_pattern="${codex_env_personal_pattern}s/"
  codex_env_tree_scan_pattern \
    "$codex_env_personal_root" "$codex_env_personal_pattern"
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

codex_env_repo_relative_path_is_safe() {
  codex_env_relative_path=$1
  case "$codex_env_relative_path" in
    "" | "." | /* | *"/../"* | "../"* | *"/.." | *"//"* | *"/./"* | "./"*)
      return 1
      ;;
  esac
  printf '%s\n' "$codex_env_relative_path" |
    grep -E '^[A-Za-z0-9._/-]+$' >/dev/null 2>&1
}

codex_env_tree_digest() {
  codex_env_tree_root=$1
  codex_env_tree_relative=$2
  codex_env_repo_relative_path_is_safe "$codex_env_tree_relative" ||
    return 1
  [ -d "$codex_env_tree_root/$codex_env_tree_relative" ] ||
    return 1

  codex_env_tree_tmp=$(mktemp \
    "${TMPDIR:-/tmp}/codex-environment-tree-digest.XXXXXX") || return 1
  if ! (
    CDPATH= cd -P -- "$codex_env_tree_root/$codex_env_tree_relative" ||
      exit 1
    find . -type f ! -name '.DS_Store' -print |
      LC_ALL=C sort |
      while IFS= read -r codex_env_tree_file; do
        codex_env_tree_file=${codex_env_tree_file#./}
        [ -n "$codex_env_tree_file" ] || continue
        codex_env_tree_file_digest=$(
          codex_env_sha256_file "$codex_env_tree_file"
        ) || exit 1
        codex_env_tree_file_size=$(
          codex_env_file_size "$codex_env_tree_file"
        ) || exit 1
        printf '%s\t%s\t%s\n' \
          "$codex_env_tree_file_digest" \
          "$codex_env_tree_file_size" \
          "$codex_env_tree_file"
      done
  ) >"$codex_env_tree_tmp"; then
    rm -f "$codex_env_tree_tmp"
    return 1
  fi
  codex_env_tree_digest_value=$(codex_env_sha256_file "$codex_env_tree_tmp") ||
    {
      rm -f "$codex_env_tree_tmp"
      return 1
    }
  rm -f "$codex_env_tree_tmp"
  printf '%s\n' "$codex_env_tree_digest_value"
}

codex_env_file_mode() {
  codex_env_mode_file=$1
  if stat -f '%Lp' "$codex_env_mode_file" >/dev/null 2>&1; then
    stat -f '%Lp' "$codex_env_mode_file"
    return
  fi
  stat -c '%a' "$codex_env_mode_file" 2>/dev/null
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
