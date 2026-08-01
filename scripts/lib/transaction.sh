#!/bin/sh

. "$CODEX_ENV_SCRIPT_DIR/lib/ownership-proof.sh"

codex_env_valid_digest() {
  printf '%s\n' "$1" | grep -E '^sha256:[0-9a-f]{64}$' >/dev/null 2>&1
}

codex_env_target_relative() {
  codex_env_logical_path=$1
  case "$codex_env_logical_path" in
    "~/.codex/"*)
      codex_env_relative=${codex_env_logical_path#\~/}
      ;;
    *)
      return 1
      ;;
  esac
  case "/$codex_env_relative/" in
    *"/../"* | *"/./"* | *"//"*)
      return 1
      ;;
  esac
  printf '%s\n' "$codex_env_relative"
}

codex_env_target_absolute() {
  codex_env_relative=$(codex_env_target_relative "$1") || return 1
  case "${HOME:?HOME is required}" in
    /*)
      printf '%s/%s\n' "$HOME" "$codex_env_relative"
      ;;
    *)
      return 1
      ;;
  esac
}

codex_env_assert_safe_target() {
  codex_env_safe_target=$1
  codex_env_safe_relative=$(codex_env_target_relative "$codex_env_safe_target") ||
    return 1
  codex_env_safe_absolute=$(codex_env_target_absolute "$codex_env_safe_target") ||
    return 1

  if [ -L "$codex_env_safe_absolute" ]; then
    return 1
  fi
  if [ -e "$codex_env_safe_absolute" ] &&
    [ ! -f "$codex_env_safe_absolute" ]; then
    return 1
  fi

  codex_env_safe_parent=${codex_env_safe_relative%/*}
  codex_env_safe_current=$HOME
  codex_env_safe_old_ifs=$IFS
  IFS=/
  set -- $codex_env_safe_parent
  IFS=$codex_env_safe_old_ifs
  for codex_env_safe_component in "$@"; do
    [ -n "$codex_env_safe_component" ] || return 1
    codex_env_safe_current="$codex_env_safe_current/$codex_env_safe_component"
    if [ -L "$codex_env_safe_current" ]; then
      return 1
    fi
    if [ -e "$codex_env_safe_current" ] &&
      [ ! -d "$codex_env_safe_current" ]; then
      return 1
    fi
  done
}

codex_env_prepare_target_parent() {
  codex_env_prepare_logical=$1
  codex_env_prepare_relative=$(codex_env_target_relative "$codex_env_prepare_logical") ||
    return 1
  codex_env_prepare_parent=${codex_env_prepare_relative%/*}
  codex_env_prepare_current=$HOME
  codex_env_prepare_old_ifs=$IFS
  IFS=/
  set -- $codex_env_prepare_parent
  IFS=$codex_env_prepare_old_ifs
  for codex_env_prepare_component in "$@"; do
    [ -n "$codex_env_prepare_component" ] || return 1
    codex_env_prepare_current="$codex_env_prepare_current/$codex_env_prepare_component"
    if [ -L "$codex_env_prepare_current" ]; then
      return 1
    fi
    if [ -e "$codex_env_prepare_current" ]; then
      [ -d "$codex_env_prepare_current" ] || return 1
    else
      mkdir "$codex_env_prepare_current" || return 1
      chmod 700 "$codex_env_prepare_current" || return 1
    fi
  done
  codex_env_assert_safe_target "$codex_env_prepare_logical"
}

codex_env_prepare_state_dir() {
  codex_env_prepare_state=$(codex_env_state_dir) || return 1
  codex_env_prepare_state_parent=${codex_env_prepare_state%/*}
  if [ -L "$codex_env_prepare_state_parent" ]; then
    return 1
  fi
  if [ -e "$codex_env_prepare_state_parent" ]; then
    [ -d "$codex_env_prepare_state_parent" ] || return 1
  else
    mkdir -p "$codex_env_prepare_state_parent" || return 1
    [ ! -L "$codex_env_prepare_state_parent" ] || return 1
    [ -d "$codex_env_prepare_state_parent" ] || return 1
  fi

  if [ -L "$codex_env_prepare_state" ]; then
    return 1
  fi
  if [ -e "$codex_env_prepare_state" ]; then
    [ -d "$codex_env_prepare_state" ] || return 1
  else
    mkdir "$codex_env_prepare_state" || return 1
  fi
  chmod 700 "$codex_env_prepare_state" || return 1
}

codex_env_state_relative() {
  codex_env_state_path=$1
  codex_env_state_root=$(codex_env_state_dir) || return 1
  case "$codex_env_state_path" in
    "$codex_env_state_root"/*)
      codex_env_state_rel=${codex_env_state_path#"$codex_env_state_root/"}
      ;;
    *)
      return 1
      ;;
  esac
  case "/$codex_env_state_rel/" in
    *"/../"* | *"/./"* | *"//"*)
      return 1
      ;;
  esac
  printf '%s\n' "$codex_env_state_rel"
}

codex_env_prepare_state_subdir() {
  codex_env_state_subdir=$1
  case "$codex_env_state_subdir" in
    "" | /* | *..* | *//*)
      return 1
      ;;
  esac
  codex_env_prepare_state_dir || return 1
  codex_env_state_current=$(codex_env_state_dir) || return 1
  codex_env_state_old_ifs=$IFS
  IFS=/
  set -- $codex_env_state_subdir
  IFS=$codex_env_state_old_ifs
  for codex_env_state_component in "$@"; do
    [ -n "$codex_env_state_component" ] || return 1
    codex_env_state_current="$codex_env_state_current/$codex_env_state_component"
    if [ -L "$codex_env_state_current" ]; then
      return 1
    fi
    if [ -e "$codex_env_state_current" ]; then
      [ -d "$codex_env_state_current" ] || return 1
    else
      mkdir "$codex_env_state_current" || return 1
      chmod 700 "$codex_env_state_current" || return 1
    fi
  done
}

codex_env_assert_safe_state_file() {
  codex_env_state_file=$1
  codex_env_state_rel=$(codex_env_state_relative "$codex_env_state_file") ||
    return 1
  codex_env_state_parent_rel=${codex_env_state_rel%/*}
  codex_env_state_current=$(codex_env_state_dir) || return 1
  [ -d "$codex_env_state_current" ] || return 1
  [ ! -L "$codex_env_state_current" ] || return 1

  if [ "$codex_env_state_parent_rel" != "$codex_env_state_rel" ]; then
    codex_env_state_old_ifs=$IFS
    IFS=/
    set -- $codex_env_state_parent_rel
    IFS=$codex_env_state_old_ifs
    for codex_env_state_component in "$@"; do
      [ -n "$codex_env_state_component" ] || return 1
      codex_env_state_current="$codex_env_state_current/$codex_env_state_component"
      [ -d "$codex_env_state_current" ] || return 1
      [ ! -L "$codex_env_state_current" ] || return 1
    done
  fi
  [ ! -L "$codex_env_state_file" ] || return 1
  if [ -e "$codex_env_state_file" ]; then
    [ -f "$codex_env_state_file" ] || return 1
  fi
}

codex_env_atomic_install() {
  codex_env_install_source=$1
  codex_env_install_logical=$2
  [ -f "$codex_env_install_source" ] || return 1
  [ ! -L "$codex_env_install_source" ] || return 1
  codex_env_prepare_target_parent "$codex_env_install_logical" || return 1
  codex_env_install_target=$(codex_env_target_absolute "$codex_env_install_logical") ||
    return 1
  codex_env_install_parent=${codex_env_install_target%/*}

  codex_env_install_tmp=$(
    mktemp "$codex_env_install_parent/.codex-environment.XXXXXX"
  ) || return 1
  if ! cp "$codex_env_install_source" "$codex_env_install_tmp"; then
    rm -f "$codex_env_install_tmp"
    return 1
  fi
  if ! chmod 600 "$codex_env_install_tmp"; then
    rm -f "$codex_env_install_tmp"
    return 1
  fi
  codex_env_assert_safe_target "$codex_env_install_logical" || {
    rm -f "$codex_env_install_tmp"
    return 1
  }
  if ! mv -f "$codex_env_install_tmp" "$codex_env_install_target"; then
    rm -f "$codex_env_install_tmp"
    return 1
  fi
  codex_env_assert_safe_target "$codex_env_install_logical"
}

codex_env_atomic_json_write() {
  codex_env_json_source=$1
  codex_env_json_target=$2
  [ -f "$codex_env_json_source" ] || return 1
  [ ! -L "$codex_env_json_source" ] || return 1
  codex_env_assert_safe_state_file "$codex_env_json_target" || return 1
  codex_env_json_parent=${codex_env_json_target%/*}
  codex_env_json_tmp=$(
    mktemp "$codex_env_json_parent/.codex-environment-state.XXXXXX"
  ) || return 1
  if ! cp "$codex_env_json_source" "$codex_env_json_tmp"; then
    rm -f "$codex_env_json_tmp"
    return 1
  fi
  if ! chmod 600 "$codex_env_json_tmp"; then
    rm -f "$codex_env_json_tmp"
    return 1
  fi
  codex_env_assert_safe_state_file "$codex_env_json_target" || {
    rm -f "$codex_env_json_tmp"
    return 1
  }
  if ! mv -f "$codex_env_json_tmp" "$codex_env_json_target"; then
    rm -f "$codex_env_json_tmp"
    return 1
  fi
}

codex_env_backup_manifest_valid_v1() {
  codex_env_manifest_file=$1
  codex_env_manifest_require_state=${2:-false}
  [ -f "$codex_env_manifest_file" ] || return 1
  [ ! -L "$codex_env_manifest_file" ] || return 1
  if [ "$codex_env_manifest_require_state" = true ]; then
    codex_env_assert_safe_state_file "$codex_env_manifest_file" || return 1
    codex_env_manifest_root=${codex_env_manifest_file%/*}
    [ -d "$codex_env_manifest_root" ] ||
      return 1
    [ ! -L "$codex_env_manifest_root" ] ||
      return 1
    [ -d "$codex_env_manifest_root/files" ] ||
      return 1
    [ ! -L "$codex_env_manifest_root/files" ] ||
      return 1
  fi
  jq -e '
    .schema_version == 1 and
    (.run_id | type == "string" and
      test("^[0-9]{8}T[0-9]{6}Z-[0-9]+-[0-9a-f]{12}$")) and
    (.plan_digest | type == "string" and
      test("^sha256:[0-9a-f]{64}$")) and
    (.manifest_digest | type == "string" and
      test("^sha256:[0-9a-f]{64}$")) and
    (.created_at | type == "string" and
      test("^[0-9]{4}-[0-9]{2}-[0-9]{2}T")) and
    (.resources | type == "array" and length > 0) and
    (([.resources[].id] | unique | length) == (.resources | length)) and
    (([.resources[].path] | unique | length) == (.resources | length)) and
    all(.resources[];
      (.id | type == "string" and test("^[a-z0-9][a-z0-9-]*$")) and
      (.path | type == "string" and test("^~/\\.codex/")) and
      .ownership == "managed" and
      (.pre_exists | type == "boolean") and
      (
        if .pre_exists then
          (.pre_digest | type == "string" and
            test("^sha256:[0-9a-f]{64}$")) and
          (.pre_mode | type == "string" and test("^[0-7]{3,4}$")) and
          (.backup_file | type == "string" and
            test("^files/[a-z0-9][a-z0-9-]*$"))
        else
          .pre_digest == null and
          .pre_mode == null and
          .backup_file == null
        end
      ) and
      (.applied_digest | type == "string" and
        test("^sha256:[0-9a-f]{64}$"))
    )
  ' "$codex_env_manifest_file" >/dev/null || return 1

  codex_env_manifest_tmp=$(
    mktemp "${TMPDIR:-/tmp}/codex-environment-manifest.XXXXXX"
  ) || return 1
  if ! jq -cS 'del(.manifest_digest)' \
    "$codex_env_manifest_file" >"$codex_env_manifest_tmp"; then
    rm -f "$codex_env_manifest_tmp"
    return 1
  fi
  codex_env_manifest_actual=$(
    codex_env_sha256_file "$codex_env_manifest_tmp"
  ) || {
    rm -f "$codex_env_manifest_tmp"
    return 1
  }
  rm -f "$codex_env_manifest_tmp"
  codex_env_manifest_expected=$(jq -r '.manifest_digest' "$codex_env_manifest_file") ||
    return 1
  [ "sha256:$codex_env_manifest_actual" = "$codex_env_manifest_expected" ]
}

codex_env_restore_manifest_v1() {
  codex_env_restore_manifest_file=$1
  codex_env_restore_strict=$2
  codex_env_backup_manifest_valid \
    "$codex_env_restore_manifest_file" true || return 1
  codex_env_restore_root=${codex_env_restore_manifest_file%/*}
  codex_env_restore_tmp=$(mktemp -d "${TMPDIR:-/tmp}/codex-environment-restore.XXXXXX") ||
    return 1
  codex_env_restore_forward="$codex_env_restore_tmp/forward.ndjson"
  codex_env_restore_reverse="$codex_env_restore_tmp/reverse.ndjson"

  for codex_env_restore_order in forward reverse; do
    codex_env_restore_output="$codex_env_restore_tmp/$codex_env_restore_order.ndjson"
    if [ "$codex_env_restore_order" = reverse ]; then
      codex_env_restore_filter='.resources | reverse[]'
    else
      codex_env_restore_filter='.resources[]'
    fi
    jq -c "$codex_env_restore_filter" \
      "$codex_env_restore_manifest_file" >"$codex_env_restore_output" || {
      rm -rf "$codex_env_restore_tmp"
      return 1
    }
  done

  codex_env_restore_failed=false
  while IFS= read -r codex_env_restore_entry; do
    codex_env_restore_id=$(printf '%s\n' "$codex_env_restore_entry" | jq -r '.id')
    codex_env_restore_path=$(printf '%s\n' "$codex_env_restore_entry" | jq -r '.path')
    codex_env_restore_pre_exists=$(
      printf '%s\n' "$codex_env_restore_entry" | jq -r '.pre_exists'
    )
    codex_env_restore_pre_digest=$(
      printf '%s\n' "$codex_env_restore_entry" | jq -r '.pre_digest // ""'
    )
    codex_env_restore_pre_mode=$(
      printf '%s\n' "$codex_env_restore_entry" | jq -r '.pre_mode // ""'
    )
    codex_env_restore_backup_file=$(
      printf '%s\n' "$codex_env_restore_entry" | jq -r '.backup_file // ""'
    )
    codex_env_restore_applied_digest=$(
      printf '%s\n' "$codex_env_restore_entry" | jq -r '.applied_digest'
    )
    if ! codex_env_assert_safe_target "$codex_env_restore_path"; then
      codex_env_restore_failed=true
      break
    fi
    codex_env_restore_target=$(
      codex_env_target_absolute "$codex_env_restore_path"
    ) || {
      codex_env_restore_failed=true
      break
    }

    if [ "$codex_env_restore_pre_exists" = true ]; then
      codex_env_restore_backup="$codex_env_restore_root/$codex_env_restore_backup_file"
      if [ ! -f "$codex_env_restore_backup" ] ||
        [ -L "$codex_env_restore_backup" ] ||
        [ -L "${codex_env_restore_backup%/*}" ] ||
        ! codex_env_assert_safe_state_file "$codex_env_restore_backup"; then
        codex_env_restore_failed=true
        break
      fi
      codex_env_restore_backup_digest=$(
        codex_env_sha256_file "$codex_env_restore_backup"
      ) || {
        codex_env_restore_failed=true
        break
      }
      if [ "sha256:$codex_env_restore_backup_digest" != "$codex_env_restore_pre_digest" ]; then
        codex_env_restore_failed=true
        break
      fi
    fi

    if [ "$codex_env_restore_strict" = true ]; then
      if [ "$codex_env_restore_pre_exists" = true ]; then
        if [ ! -f "$codex_env_restore_target" ] ||
          [ -L "$codex_env_restore_target" ]; then
          codex_env_restore_failed=true
          break
        fi
        codex_env_restore_current=$(
          codex_env_sha256_file "$codex_env_restore_target"
        ) || {
          codex_env_restore_failed=true
          break
        }
        if [ "sha256:$codex_env_restore_current" != "$codex_env_restore_applied_digest" ] &&
          [ "sha256:$codex_env_restore_current" != "$codex_env_restore_pre_digest" ]; then
          codex_env_restore_failed=true
          break
        fi
      elif [ -e "$codex_env_restore_target" ] ||
        [ -L "$codex_env_restore_target" ]; then
        if [ ! -f "$codex_env_restore_target" ] ||
          [ -L "$codex_env_restore_target" ]; then
          codex_env_restore_failed=true
          break
        fi
        codex_env_restore_current=$(
          codex_env_sha256_file "$codex_env_restore_target"
        ) || {
          codex_env_restore_failed=true
          break
        }
        if [ "sha256:$codex_env_restore_current" != "$codex_env_restore_applied_digest" ]; then
          codex_env_restore_failed=true
          break
        fi
      fi
    fi
  done <"$codex_env_restore_forward"

  if [ "$codex_env_restore_failed" = true ]; then
    rm -rf "$codex_env_restore_tmp"
    return 1
  fi

  while IFS= read -r codex_env_restore_entry; do
    codex_env_restore_path=$(printf '%s\n' "$codex_env_restore_entry" | jq -r '.path')
    codex_env_restore_pre_exists=$(
      printf '%s\n' "$codex_env_restore_entry" | jq -r '.pre_exists'
    )
    codex_env_restore_pre_mode=$(
      printf '%s\n' "$codex_env_restore_entry" | jq -r '.pre_mode // ""'
    )
    codex_env_restore_pre_digest=$(
      printf '%s\n' "$codex_env_restore_entry" | jq -r '.pre_digest // ""'
    )
    codex_env_restore_backup_file=$(
      printf '%s\n' "$codex_env_restore_entry" | jq -r '.backup_file // ""'
    )
    codex_env_restore_applied_digest=$(
      printf '%s\n' "$codex_env_restore_entry" | jq -r '.applied_digest'
    )
    codex_env_restore_target=$(
      codex_env_target_absolute "$codex_env_restore_path"
    ) || {
      codex_env_restore_failed=true
      break
    }
    if [ "$codex_env_restore_pre_exists" = true ]; then
      if [ ! -f "$codex_env_restore_target" ] ||
        [ -L "$codex_env_restore_target" ]; then
        codex_env_restore_failed=true
        break
      fi
      codex_env_restore_current=$(
        codex_env_sha256_file "$codex_env_restore_target"
      ) || {
        codex_env_restore_failed=true
        break
      }
      codex_env_restore_current_mode=$(
        codex_env_file_mode "$codex_env_restore_target"
      ) || {
        codex_env_restore_failed=true
        break
      }
      if [ "sha256:$codex_env_restore_current" = "$codex_env_restore_pre_digest" ] &&
        [ "$codex_env_restore_current_mode" = "$codex_env_restore_pre_mode" ]; then
        continue
      fi
      if [ "$codex_env_restore_strict" = true ] &&
        [ "sha256:$codex_env_restore_current" != "$codex_env_restore_applied_digest" ] &&
        [ "sha256:$codex_env_restore_current" != "$codex_env_restore_pre_digest" ]; then
        codex_env_restore_failed=true
        break
      fi
      codex_env_restore_backup="$codex_env_restore_root/$codex_env_restore_backup_file"
      if ! codex_env_atomic_install \
        "$codex_env_restore_backup" "$codex_env_restore_path"; then
        codex_env_restore_failed=true
        break
      fi
      if ! chmod "$codex_env_restore_pre_mode" "$codex_env_restore_target"; then
        codex_env_restore_failed=true
        break
      fi
    else
      if [ ! -e "$codex_env_restore_target" ] &&
        [ ! -L "$codex_env_restore_target" ]; then
        continue
      fi
      codex_env_assert_safe_target "$codex_env_restore_path" || {
        codex_env_restore_failed=true
        break
      }
      if [ "$codex_env_restore_strict" = true ]; then
        codex_env_restore_current=$(
          codex_env_sha256_file "$codex_env_restore_target"
        ) || {
          codex_env_restore_failed=true
          break
        }
        if [ "sha256:$codex_env_restore_current" != "$codex_env_restore_applied_digest" ]; then
          codex_env_restore_failed=true
          break
        fi
      fi
      rm -f "$codex_env_restore_target" || {
        codex_env_restore_failed=true
        break
      }
    fi
  done <"$codex_env_restore_reverse"

  rm -rf "$codex_env_restore_tmp"
  [ "$codex_env_restore_failed" = false ]
}

codex_env_transaction_absolute() {
  codex_env_transaction_role=$1
  codex_env_transaction_reference=$2
  case "$codex_env_transaction_role" in
    managed-target | managed-section-target)
      codex_env_target_absolute "$codex_env_transaction_reference"
      ;;
    ownership-proof)
      codex_env_ownership_proof_absolute "$codex_env_transaction_reference"
      ;;
    *)
      return 1
      ;;
  esac
}

codex_env_transaction_assert_safe() {
  codex_env_transaction_role=$1
  codex_env_transaction_reference=$2
  case "$codex_env_transaction_role" in
    managed-target | managed-section-target)
      codex_env_assert_safe_target "$codex_env_transaction_reference"
      ;;
    ownership-proof)
      codex_env_transaction_proof=$(codex_env_ownership_proof_absolute \
        "$codex_env_transaction_reference") || return 1
      codex_env_transaction_proof_state=$(codex_env_ownership_proof_path_state \
        "$codex_env_transaction_reference") || return 1
      case "$codex_env_transaction_proof_state" in
        absent | present)
          ;;
        *)
          return 1
          ;;
      esac
      codex_env_assert_safe_state_file "$codex_env_transaction_proof"
      ;;
    *)
      return 1
      ;;
  esac
}

codex_env_transaction_install() {
  codex_env_transaction_source=$1
  codex_env_transaction_role=$2
  codex_env_transaction_reference=$3
  case "$codex_env_transaction_role" in
    managed-target | managed-section-target)
      codex_env_atomic_install \
        "$codex_env_transaction_source" "$codex_env_transaction_reference"
      ;;
    ownership-proof)
      codex_env_transaction_proof=$(codex_env_ownership_proof_absolute \
        "$codex_env_transaction_reference") || return 1
      codex_env_atomic_json_write \
        "$codex_env_transaction_source" "$codex_env_transaction_proof"
      ;;
    *)
      return 1
      ;;
  esac
}

codex_env_transaction_remove() {
  codex_env_transaction_role=$1
  codex_env_transaction_reference=$2
  codex_env_transaction_assert_safe \
    "$codex_env_transaction_role" "$codex_env_transaction_reference" ||
    return 1
  codex_env_transaction_target=$(codex_env_transaction_absolute \
    "$codex_env_transaction_role" "$codex_env_transaction_reference") ||
    return 1
  rm -f "$codex_env_transaction_target"
}

codex_env_backup_manifest_valid_v2() {
  codex_env_manifest_file=$1
  codex_env_manifest_require_state=${2:-false}
  [ -f "$codex_env_manifest_file" ] || return 1
  [ ! -L "$codex_env_manifest_file" ] || return 1
  if [ "$codex_env_manifest_require_state" = true ]; then
    codex_env_assert_safe_state_file "$codex_env_manifest_file" || return 1
    codex_env_manifest_root=${codex_env_manifest_file%/*}
    [ -d "$codex_env_manifest_root" ] || return 1
    [ ! -L "$codex_env_manifest_root" ] || return 1
    [ -d "$codex_env_manifest_root/files" ] || return 1
    [ ! -L "$codex_env_manifest_root/files" ] || return 1
  fi
  jq -e '
    .["$schema"] == "../../../schemas/backup-manifest-v2.schema.json" and
    .schema_version == 2 and
    (.run_id | type == "string" and
      test("^[0-9]{8}T[0-9]{6}Z-[0-9]+-[0-9a-f]{12}$")) and
    (.plan_digest | type == "string" and
      test("^sha256:[0-9a-f]{64}$")) and
    (.manifest_digest | type == "string" and
      test("^sha256:[0-9a-f]{64}$")) and
    (.created_at | type == "string" and
      test("^[0-9]{4}-[0-9]{2}-[0-9]{2}T")) and
    (.resources | type == "array" and length > 0) and
    (([.resources[].id] | unique | length) == (.resources | length)) and
    (([.resources[].reference] | unique | length) ==
      (.resources | length)) and
    (([.resources[].backup_file | select(. != null)] | unique | length) ==
      ([.resources[].backup_file | select(. != null)] | length)) and
    all(.resources[];
      ((keys | sort) == [
        "applied_digest", "backup_file", "id", "pre_digest",
        "pre_exists", "pre_mode", "reference", "role",
        "write_required"
      ]) and
      (.id | type == "string" and test("^[a-z0-9][a-z0-9-]*$")) and
      (.role == "managed-target" or
        .role == "managed-section-target" or
        .role == "ownership-proof") and
      (
        if .role == "ownership-proof" then
          (.reference | type == "string" and
            test("^xdg:codex-environment/ownership/[a-z0-9][a-z0-9-]*\\.json$")) and
          (.id | endswith("-proof"))
        else
          (.reference | type == "string" and test("^~/\\.codex/"))
        end
      ) and
      (.write_required | type == "boolean") and
      (.pre_exists | type == "boolean") and
      (
        if .pre_exists then
          (.pre_digest | type == "string" and
            test("^sha256:[0-9a-f]{64}$")) and
          (.pre_mode | type == "string" and test("^[0-7]{3,4}$")) and
          (.backup_file | type == "string" and
            test("^files/[a-z0-9][a-z0-9-]*$")) and
          .backup_file == ("files/" + .id)
        else
          .pre_digest == null and
          .pre_mode == null and
          .backup_file == null
        end
      ) and
      (.applied_digest | type == "string" and
        test("^sha256:[0-9a-f]{64}$")) and
      (if .write_required then true
       else .pre_exists and .pre_digest == .applied_digest end)
    )
  ' "$codex_env_manifest_file" >/dev/null || return 1

  codex_env_manifest_tmp=$(
    mktemp "${TMPDIR:-/tmp}/codex-environment-manifest-v2.XXXXXX"
  ) || return 1
  if ! jq -cS 'del(.manifest_digest)' \
    "$codex_env_manifest_file" >"$codex_env_manifest_tmp"; then
    rm -f "$codex_env_manifest_tmp"
    return 1
  fi
  codex_env_manifest_actual=$(codex_env_sha256_file \
    "$codex_env_manifest_tmp") || {
    rm -f "$codex_env_manifest_tmp"
    return 1
  }
  rm -f "$codex_env_manifest_tmp"
  codex_env_manifest_expected=$(jq -r '.manifest_digest' \
    "$codex_env_manifest_file") || return 1
  [ "sha256:$codex_env_manifest_actual" = "$codex_env_manifest_expected" ]
}

codex_env_backup_manifest_group_valid() {
  codex_env_group_manifest=$1
  jq -e '
    .resources as $resources |
    all(
      range(0; $resources | length) as $index |
      $resources[$index] |
      if .role == "managed-section-target" then
        .id as $id |
        any(
          range($index + 1; $resources | length) as $proof_index |
          $resources[$proof_index];
          .id == ($id + "-proof") and .role == "ownership-proof"
        )
      elif .role == "ownership-proof" then
        (.id | sub("-proof$"; "")) as $id |
        .write_required == true and
        any(
          range(0; $index) as $target_index |
          $resources[$target_index];
          .id == $id and .role == "managed-section-target"
        )
      else
        true
      end
    )
  ' "$codex_env_group_manifest" >/dev/null
}

codex_env_backup_manifest_valid() {
  codex_env_manifest_file=$1
  codex_env_manifest_require_state=${2:-false}
  [ -f "$codex_env_manifest_file" ] || return 1
  codex_env_manifest_version=$(jq -r '.schema_version // empty' \
    "$codex_env_manifest_file" 2>/dev/null) || return 1
  case "$codex_env_manifest_version" in
    1)
      codex_env_backup_manifest_valid_v1 \
        "$codex_env_manifest_file" "$codex_env_manifest_require_state"
      ;;
    2)
      codex_env_backup_manifest_valid_v2 \
        "$codex_env_manifest_file" "$codex_env_manifest_require_state"
      ;;
    *)
      return 1
      ;;
  esac
}

codex_env_restore_manifest_v2() {
  codex_env_restore_manifest_file=$1
  codex_env_restore_strict=$2
  codex_env_backup_manifest_valid_v2 \
    "$codex_env_restore_manifest_file" true || return 1
  codex_env_restore_root=${codex_env_restore_manifest_file%/*}
  codex_env_restore_tmp=$(mktemp -d \
    "${TMPDIR:-/tmp}/codex-environment-restore-v2.XXXXXX") || return 1
  codex_env_restore_forward="$codex_env_restore_tmp/forward.ndjson"
  codex_env_restore_reverse="$codex_env_restore_tmp/reverse.ndjson"
  jq -c '.resources[]' "$codex_env_restore_manifest_file" \
    >"$codex_env_restore_forward" || {
    rm -rf "$codex_env_restore_tmp"
    return 1
  }
  jq -c '.resources | reverse[]' "$codex_env_restore_manifest_file" \
    >"$codex_env_restore_reverse" || {
    rm -rf "$codex_env_restore_tmp"
    return 1
  }

  codex_env_restore_failed=false
  while IFS= read -r codex_env_restore_entry; do
    codex_env_restore_role=$(printf '%s\n' "$codex_env_restore_entry" |
      jq -r '.role')
    codex_env_restore_reference=$(printf '%s\n' "$codex_env_restore_entry" |
      jq -r '.reference')
    codex_env_restore_pre_exists=$(printf '%s\n' "$codex_env_restore_entry" |
      jq -r '.pre_exists')
    codex_env_restore_pre_digest=$(printf '%s\n' "$codex_env_restore_entry" |
      jq -r '.pre_digest // ""')
    codex_env_restore_backup_file=$(printf '%s\n' "$codex_env_restore_entry" |
      jq -r '.backup_file // ""')
    codex_env_restore_applied_digest=$(printf '%s\n' "$codex_env_restore_entry" |
      jq -r '.applied_digest')
    codex_env_transaction_assert_safe \
      "$codex_env_restore_role" "$codex_env_restore_reference" || {
      codex_env_restore_failed=true
      break
    }
    codex_env_restore_target=$(codex_env_transaction_absolute \
      "$codex_env_restore_role" "$codex_env_restore_reference") || {
      codex_env_restore_failed=true
      break
    }

    if [ "$codex_env_restore_pre_exists" = true ]; then
      codex_env_restore_backup="$codex_env_restore_root/$codex_env_restore_backup_file"
      if [ ! -f "$codex_env_restore_backup" ] ||
        [ -L "$codex_env_restore_backup" ] ||
        ! codex_env_assert_safe_state_file "$codex_env_restore_backup"; then
        codex_env_restore_failed=true
        break
      fi
      codex_env_restore_backup_digest=$(codex_env_sha256_file \
        "$codex_env_restore_backup") || {
        codex_env_restore_failed=true
        break
      }
      if [ "sha256:$codex_env_restore_backup_digest" != \
        "$codex_env_restore_pre_digest" ]; then
        codex_env_restore_failed=true
        break
      fi
    fi

    if [ "$codex_env_restore_strict" = true ]; then
      if [ "$codex_env_restore_pre_exists" = true ]; then
        if [ ! -f "$codex_env_restore_target" ] ||
          [ -L "$codex_env_restore_target" ]; then
          codex_env_restore_failed=true
          break
        fi
        codex_env_restore_current=$(codex_env_sha256_file \
          "$codex_env_restore_target") || {
          codex_env_restore_failed=true
          break
        }
        if [ "sha256:$codex_env_restore_current" != \
          "$codex_env_restore_applied_digest" ] &&
          [ "sha256:$codex_env_restore_current" != \
          "$codex_env_restore_pre_digest" ]; then
          codex_env_restore_failed=true
          break
        fi
      elif [ -e "$codex_env_restore_target" ] ||
        [ -L "$codex_env_restore_target" ]; then
        if [ ! -f "$codex_env_restore_target" ] ||
          [ -L "$codex_env_restore_target" ]; then
          codex_env_restore_failed=true
          break
        fi
        codex_env_restore_current=$(codex_env_sha256_file \
          "$codex_env_restore_target") || {
          codex_env_restore_failed=true
          break
        }
        if [ "sha256:$codex_env_restore_current" != \
          "$codex_env_restore_applied_digest" ]; then
          codex_env_restore_failed=true
          break
        fi
      fi
    fi
  done <"$codex_env_restore_forward"

  if [ "$codex_env_restore_failed" = true ]; then
    rm -rf "$codex_env_restore_tmp"
    return 1
  fi

  while IFS= read -r codex_env_restore_entry; do
    codex_env_restore_role=$(printf '%s\n' "$codex_env_restore_entry" |
      jq -r '.role')
    codex_env_restore_reference=$(printf '%s\n' "$codex_env_restore_entry" |
      jq -r '.reference')
    codex_env_restore_pre_exists=$(printf '%s\n' "$codex_env_restore_entry" |
      jq -r '.pre_exists')
    codex_env_restore_pre_digest=$(printf '%s\n' "$codex_env_restore_entry" |
      jq -r '.pre_digest // ""')
    codex_env_restore_pre_mode=$(printf '%s\n' "$codex_env_restore_entry" |
      jq -r '.pre_mode // ""')
    codex_env_restore_backup_file=$(printf '%s\n' "$codex_env_restore_entry" |
      jq -r '.backup_file // ""')
    codex_env_restore_applied_digest=$(printf '%s\n' "$codex_env_restore_entry" |
      jq -r '.applied_digest')
    codex_env_transaction_assert_safe \
      "$codex_env_restore_role" "$codex_env_restore_reference" || {
      codex_env_restore_failed=true
      break
    }
    codex_env_restore_target=$(codex_env_transaction_absolute \
      "$codex_env_restore_role" "$codex_env_restore_reference") || {
      codex_env_restore_failed=true
      break
    }
    if [ "$codex_env_restore_pre_exists" = true ]; then
      codex_env_restore_current=$(codex_env_sha256_file \
        "$codex_env_restore_target") || {
        codex_env_restore_failed=true
        break
      }
      codex_env_restore_current_mode=$(codex_env_file_mode \
        "$codex_env_restore_target") || {
        codex_env_restore_failed=true
        break
      }
      if [ "sha256:$codex_env_restore_current" = \
        "$codex_env_restore_pre_digest" ] &&
        [ "$codex_env_restore_current_mode" = "$codex_env_restore_pre_mode" ]; then
        continue
      fi
      if [ "$codex_env_restore_strict" = true ] &&
        [ "sha256:$codex_env_restore_current" != \
          "$codex_env_restore_applied_digest" ] &&
        [ "sha256:$codex_env_restore_current" != \
          "$codex_env_restore_pre_digest" ]; then
        codex_env_restore_failed=true
        break
      fi
      codex_env_restore_backup="$codex_env_restore_root/$codex_env_restore_backup_file"
      if ! codex_env_transaction_install "$codex_env_restore_backup" \
        "$codex_env_restore_role" "$codex_env_restore_reference"; then
        codex_env_restore_failed=true
        break
      fi
      if ! chmod "$codex_env_restore_pre_mode" "$codex_env_restore_target"; then
        codex_env_restore_failed=true
        break
      fi
    else
      if [ ! -e "$codex_env_restore_target" ] &&
        [ ! -L "$codex_env_restore_target" ]; then
        continue
      fi
      if [ "$codex_env_restore_strict" = true ]; then
        codex_env_restore_current=$(codex_env_sha256_file \
          "$codex_env_restore_target") || {
          codex_env_restore_failed=true
          break
        }
        if [ "sha256:$codex_env_restore_current" != \
          "$codex_env_restore_applied_digest" ]; then
          codex_env_restore_failed=true
          break
        fi
      fi
      codex_env_transaction_remove \
        "$codex_env_restore_role" "$codex_env_restore_reference" || {
        codex_env_restore_failed=true
        break
      }
    fi
  done <"$codex_env_restore_reverse"

  rm -rf "$codex_env_restore_tmp"
  [ "$codex_env_restore_failed" = false ]
}

codex_env_restore_manifest() {
  codex_env_restore_manifest_file=$1
  codex_env_restore_strict=$2
  codex_env_restore_version=$(jq -r '.schema_version // empty' \
    "$codex_env_restore_manifest_file" 2>/dev/null) || return 1
  case "$codex_env_restore_version" in
    1)
      codex_env_restore_manifest_v1 \
        "$codex_env_restore_manifest_file" "$codex_env_restore_strict"
      ;;
    2)
      codex_env_restore_manifest_v2 \
        "$codex_env_restore_manifest_file" "$codex_env_restore_strict"
      ;;
    *)
      return 1
      ;;
  esac
}
