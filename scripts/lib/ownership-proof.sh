#!/bin/sh

codex_env_ownership_proof_relative() {
  codex_env_proof_reference=$1
  case "$codex_env_proof_reference" in
    xdg:codex-environment/ownership/*.json)
      codex_env_proof_name=${codex_env_proof_reference#xdg:codex-environment/ownership/}
      ;;
    *)
      return 1
      ;;
  esac
  printf '%s\n' "$codex_env_proof_name" |
    grep -E '^[a-z0-9][a-z0-9-]*\.json$' >/dev/null 2>&1 || return 1
  printf 'ownership/%s\n' "$codex_env_proof_name"
}

codex_env_ownership_proof_absolute() {
  codex_env_proof_relative=$(codex_env_ownership_proof_relative "$1") ||
    return 1
  codex_env_proof_state_root=$(codex_env_state_dir) || return 1
  printf '%s/%s\n' "$codex_env_proof_state_root" "$codex_env_proof_relative"
}

codex_env_ownership_proof_path_state() {
  codex_env_proof_path_reference=$1
  codex_env_proof_path=$(codex_env_ownership_proof_absolute \
    "$codex_env_proof_path_reference") || {
    printf 'unsafe\n'
    return
  }
  codex_env_proof_root=$(codex_env_state_dir) || {
    printf 'unsafe\n'
    return
  }
  codex_env_proof_parent="$codex_env_proof_root/ownership"

  if [ -L "$codex_env_proof_root" ] ||
    { [ -e "$codex_env_proof_root" ] && [ ! -d "$codex_env_proof_root" ]; }; then
    printf 'unsafe\n'
    return
  fi
  if [ ! -e "$codex_env_proof_root" ]; then
    printf 'absent\n'
    return
  fi
  codex_env_proof_root_mode=$(codex_env_file_mode "$codex_env_proof_root") || {
    printf 'unsafe\n'
    return
  }
  codex_env_mode_is_safe_source "$codex_env_proof_root_mode" || {
    printf 'unsafe\n'
    return
  }

  if [ -L "$codex_env_proof_parent" ] ||
    { [ -e "$codex_env_proof_parent" ] && [ ! -d "$codex_env_proof_parent" ]; }; then
    printf 'unsafe\n'
    return
  fi
  if [ ! -e "$codex_env_proof_parent" ]; then
    printf 'absent\n'
    return
  fi
  codex_env_proof_parent_mode=$(codex_env_file_mode "$codex_env_proof_parent") || {
    printf 'unsafe\n'
    return
  }
  codex_env_mode_is_safe_source "$codex_env_proof_parent_mode" || {
    printf 'unsafe\n'
    return
  }

  if [ -L "$codex_env_proof_path" ] ||
    { [ -e "$codex_env_proof_path" ] && [ ! -f "$codex_env_proof_path" ]; }; then
    printf 'unsafe\n'
    return
  fi
  if [ ! -e "$codex_env_proof_path" ]; then
    printf 'absent\n'
    return
  fi
  [ -r "$codex_env_proof_path" ] || {
    printf 'unsafe\n'
    return
  }
  codex_env_proof_mode=$(codex_env_file_mode "$codex_env_proof_path") || {
    printf 'unsafe\n'
    return
  }
  codex_env_mode_is_private_source_file "$codex_env_proof_mode" || {
    printf 'unsafe\n'
    return
  }
  printf 'present\n'
}

codex_env_ownership_proof_valid() {
  codex_env_proof_file=$1
  codex_env_proof_resource_id=$2
  codex_env_proof_target=$3
  codex_env_proof_driver=$4
  codex_env_proof_marker_id=$5
  codex_env_proof_scope=$6

  [ -f "$codex_env_proof_file" ] || return 1
  [ ! -L "$codex_env_proof_file" ] || return 1
  codex_env_json_lint "$codex_env_proof_file" || return 1
  jq -e \
    --arg resource_id "$codex_env_proof_resource_id" \
    --arg target "$codex_env_proof_target" \
    --arg driver "$codex_env_proof_driver" \
    --arg marker_id "$codex_env_proof_marker_id" \
    --arg scope "$codex_env_proof_scope" '
      def digest:
        type == "string" and test("^sha256:[0-9a-f]{64}$");
      def semver:
        type == "string" and test("^[0-9]+\\.[0-9]+\\.[0-9]+$");
      def timestamp:
        type == "string" and
        test("^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$");
      type == "object" and
      ((keys - [
        "$schema", "schema_version", "status", "resource_id", "target",
        "driver", "marker_id", "ownership_scope", "adoption",
        "revision", "managed_region_digest", "source_digest",
        "created_by_version", "updated_by_version", "created_at",
        "updated_at"
      ]) | length == 0) and
      .schema_version == 2 and
      .["$schema"] ==
        "urn:codex-environment:schema:managed-section-ownership:2" and
      .status == "active" and
      .resource_id == $resource_id and
      .target == $target and
      .driver == $driver and
      .marker_id == $marker_id and
      .ownership_scope == $scope and
      (.revision | type == "number" and floor == . and . >= 0) and
      (.managed_region_digest | digest) and
      (.source_digest | digest) and
      (.created_by_version | semver) and
      (.updated_by_version | semver) and
      (.created_at | timestamp) and
      (.updated_at | timestamp) and
      (.adoption | type == "object") and
      (.adoption.authorization | type == "object") and
      ((.adoption.authorization | keys) ==
        ["approved_at", "approved_plan_digest", "kind"]) and
      .adoption.authorization.kind == "explicit-adoption-plan" and
      (.adoption.authorization.approved_plan_digest | digest) and
      (.adoption.authorization.approved_at | timestamp) and
      .adoption.authorization.approved_at == .created_at and
      .created_at <= .updated_at and
      (
        if .adoption.basis == "empty-region" then
          ((.adoption | keys) == [
            "authorization", "basis", "desired_region_digest",
            "observed_region_digest"
          ]) and
          .adoption.observed_region_digest ==
            "sha256:e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855" and
          (.adoption.desired_region_digest | digest)
        elif .adoption.basis == "matching-region" then
          ((.adoption | keys) == [
            "authorization", "basis", "matching_region_digest"
          ]) and
          (.adoption.matching_region_digest | digest)
        else
          false
        end
      ) and
      (
        if .revision == 0 then
          .created_at == .updated_at and
          .created_by_version == .updated_by_version and
          (
            if .adoption.basis == "empty-region" then
              .managed_region_digest == .adoption.desired_region_digest
            else
              .managed_region_digest == .adoption.matching_region_digest
            end
          )
        else
          true
        end
      )
    ' "$codex_env_proof_file" >/dev/null
}
