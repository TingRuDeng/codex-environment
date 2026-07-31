#!/bin/sh
set -eu

TEST_DIR=$(CDPATH= cd -P -- "$(dirname -- "$0")" && pwd)
ROOT=$(CDPATH= cd -P -- "$TEST_DIR/.." && pwd)
TEST_TMP=$(mktemp -d "${TMPDIR:-/tmp}/codex-environment-test.XXXXXX")
trap 'rm -rf "$TEST_TMP"' EXIT HUP INT TERM

pass() {
  printf 'PASS %s\n' "$*"
}

fail() {
  printf 'FAIL %s\n' "$*" >&2
  exit 1
}

mkdir -p \
  "$TEST_TMP/home" \
  "$TEST_TMP/state" \
  "$TEST_TMP/config" \
  "$TEST_TMP/cache" \
  "$TEST_TMP/tmp"

"$ROOT/tests/advisor-runtime.sh"

"$ROOT/scripts/doctor" >/dev/null
pass "doctor accepts repository contract"

CODEX_ENV_JSON_BACKEND=plutil "$ROOT/scripts/doctor" >/dev/null
pass "doctor validates the pre-jq bootstrap path with plutil"

jq -e '
  .schema_version == 1 and
  .contract_version == "1.5.0" and
  .role == "optional-external-evidence" and
  .research_method.reference_implementation == "chatgpt-deep-research" and
  .runtime.core_required == false and
  .runtime.invocation == "explicit" and
  .runtime.implicit_network == false and
  .runtime.automatic_browser_control == false and
  .runtime.api_integration == false and
  .runtime.credentials_managed == false and
  .runtime.conversation_state_managed == false and
  .runtime.may_authorize_mutation == false and
  .routing.advisor_handoff == "optional-for-architecture-decisions" and
  .privacy.sanitization_required == true and
  .privacy.persist_raw_transcript == false and
  .privacy.persist_uploaded_materials == false and
  .privacy.persist_conversation_identifiers == false and
  .evidence.citation_required == true and
  .evidence.source_links_required == true and
  .output.trust_level == "advisory-only" and
  .output.requires_codex_verification == true and
  .output.may_modify_local_state == false and
  .output.may_authorize_git_or_release == false
' "$ROOT/manifests/research.json" >/dev/null ||
  fail "optional research contract widened the runtime or authority boundary"
jq -e '
  .schema_version == 1 and
  .contract_version == "1.5.0" and
  .role == "optional-external-advisor" and
  .binding.project_label_source == "exact-local-project-label" and
  .binding.title_template == "<PROJECT_LABEL>-<ADVISOR_TYPE>" and
  .binding.title_match == "exact" and
  .binding.duplicate_policy == "conflict" and
  .binding.approximate_match_allowed == false and
  [.advisor_types[].id] == [
    "requirements-architecture",
    "troubleshooting",
    "release-review"
  ] and
  [.advisor_types[].title_suffix] == [
    "需求与架构顾问",
    "疑难排障顾问",
    "发布前独立复核"
  ] and
  .migration.policy == "migration-only-never-send" and
  .migration.rename_only == true and
  .migration.preserve_history == true and
  .request.template == "templates/advisory-request.md" and
  .request.privacy_review_required == true and
  .request.minimum_context_required == true and
  .runtime.core_required == false and
  .runtime.execution == "outside-core" and
  .runtime.implicit_network == false and
  .runtime.automatic_browser_control == false and
  .runtime.api_integration == false and
  .runtime.credentials_managed == false and
  .runtime.conversation_state_managed == false and
  .runtime.may_authorize_mutation == false and
  .privacy.sanitization_required == true and
  .privacy.persist_raw_transcript == false and
  .privacy.persist_conversation_identifiers == false and
  .authority.trust_level == "advisory-only" and
  .authority.requires_local_evidence_before_request == true and
  .authority.requires_codex_verification == true and
  .authority.may_modify_local_state == false and
  .authority.may_authorize_git_or_release == false and
  .failure.default_unavailable_policy == "continue-local-work"
' "$ROOT/manifests/advisor.json" >/dev/null ||
  fail "optional advisor contract widened binding, runtime, privacy, or authority"
jq -e '
  .["$schema"] == "https://json-schema.org/draft/2020-12/schema" and
  .type == "object" and
  .additionalProperties == false and
  .properties["$schema"].const ==
    "../schemas/advisor-contract.schema.json" and
  .properties.schema_version.const == 1 and
  .properties.role.const == "optional-external-advisor" and
  .properties.binding.additionalProperties == false and
  .properties.advisor_types.minItems == 3 and
  .properties.advisor_types.maxItems == 3 and
  .properties.advisor_types.items == false and
  (.properties.advisor_types.prefixItems | length) == 3 and
  .properties.migration.additionalProperties == false and
  .properties.request.additionalProperties == false and
  .properties.response.additionalProperties == false and
  .properties.runtime.additionalProperties == false and
  .properties.privacy.additionalProperties == false and
  .properties.authority.additionalProperties == false and
  .properties.failure.additionalProperties == false and
  .properties.runtime.properties.core_required.const == false and
  .properties.runtime.properties.implicit_network.const == false and
  .properties.runtime.properties.credentials_managed.const == false and
  .properties.authority.properties.trust_level.const == "advisory-only" and
  .properties.authority.properties.may_modify_local_state.const == false and
  .properties.authority.properties.may_authorize_git_or_release.const == false and
  all(
    .["$defs"] | to_entries[];
    (.value.type == "array") or
    (.value.additionalProperties == false)
  )
' "$ROOT/schemas/advisor-contract.schema.json" >/dev/null ||
  fail "advisor schema is not strict at its public object boundaries"
jq -e '
  .dependencies.chatgpt_pro == "optional-external-advisor" and
  .dependencies.chatgpt_deep_research == "optional-external-research"
' "$ROOT/manifests/compatibility.json" >/dev/null ||
  fail "online advisory and research capabilities are not optional"
if grep -Eiq 'chatgpt|deep[[:space:]_-]*research' "$ROOT/Brewfile"; then
  fail "Brewfile made an online research service a machine dependency"
fi
if grep -Eiq 'chatgpt|deep[[:space:]_-]*research|research\.json|advisor|advisory' \
  "$ROOT/scripts/plan" \
  "$ROOT/scripts/apply" \
  "$ROOT/scripts/rollback"; then
  fail "managed target mutations depend on an optional external layer"
fi
pass "core mutation commands remain independent of external advisors and research"

jq -e '
  any(.portable_policy.targets[];
    .id == "global-agents" and
    .path == "~/.codex/AGENTS.md" and
    .ownership == "merged" and
    .activation == "opt-in" and
    .materializer == "chezmoi" and
    .management_strategy == "merge-required" and
    .merge == {
      driver: "managed-section-v1",
      mode: "detect-only",
      marker_id: "codex-environment:global-agents",
      ownership_scope: "marker-bounded-region",
      proof_reference: "xdg:codex-environment/ownership/global-agents.json",
      proof_schema: "schemas/managed-section-ownership.schema.json"
    }
  )
' "$ROOT/manifests/environment.json" >/dev/null ||
  fail "global-agents managed-section contract is incomplete"
jq -e '
  .additionalProperties == false and
  .properties.driver.const == "managed-section-v1" and
  .properties.ownership_scope.const == "marker-bounded-region" and
  (.required | index("managed_region_digest")) and
  (.required | index("source_digest")) and
  (.required | index("applied_output_digest")) and
  .["$defs"].sha256.pattern == "^sha256:[0-9a-f]{64}$"
' "$ROOT/schemas/managed-section-ownership.schema.json" >/dev/null ||
  fail "managed-section ownership proof schema is incomplete"
pass "managed-section contract is explicit and future ownership proof is schema-bound"

inventory_json=$(
  HOME="$TEST_TMP/home" \
    XDG_STATE_HOME="$TEST_TMP/state" \
    XDG_CONFIG_HOME="$TEST_TMP/config" \
    XDG_CACHE_HOME="$TEST_TMP/cache" \
    TMPDIR="$TEST_TMP/tmp" \
    "$ROOT/scripts/inventory" --json
)
printf '%s\n' "$inventory_json" | jq -e '
  .schema_version == 1 and
  .mode == "observed" and
  (.platform.architecture | type == "string") and
  all(.tools.optional[]; . == "available" or . == "missing") and
  (.codex.project_context_bootstrap_skill_present | type == "boolean") and
  (.codex.workspace.git_repository | type == "boolean") and
  (.codex.workspace.project_agents_present | type == "boolean") and
  (.codex.workspace.codegraph_index_present | type == "boolean") and
  .codex.workspace.codegraph_auto_init == false and
  (.codex.workspace.stop_validation_opt_in | type == "boolean") and
  (.skills.codex_root_count | type == "number") and
  .observed_state.reference == "xdg:codex-environment" and
  .observed_state.created == false and
  (has("observed_state_dir") | not)
' >/dev/null
pass "inventory emits valid metadata-only JSON"

jq -e '
  .properties.platform.additionalProperties == false and
  .properties.skills.additionalProperties == false and
  (.properties.tools.required | index("optional") | not) and
  (.properties.codex.required |
    index("project_context_bootstrap_skill_present") | not) and
  (.properties.codex.required | index("workspace") | not)
' "$ROOT/schemas/inventory.schema.json" >/dev/null ||
  fail "inventory schema does not preserve additive v1 compatibility"
pass "inventory schema keeps new capability evidence optional for v1 readers"

mkdir -p \
  "$TEST_TMP/optional-bin" \
  "$TEST_TMP/capability-home/.codex/skills/project-context-bootstrap" \
  "$TEST_TMP/capability-workspace/.codegraph" \
  "$TEST_TMP/capability-workspace/.codex" \
  "$TEST_TMP/capability-override-workspace"
printf '%s\n' \
  '#!/bin/sh' \
  ': >"${OPTIONAL_PROBE_MARKER:?}"' \
  >"$TEST_TMP/optional-bin/direnv"
chmod +x "$TEST_TMP/optional-bin/direnv"
: >"$TEST_TMP/capability-workspace/AGENTS.md"
: >"$TEST_TMP/capability-workspace/.codex/stop-validation"
: >"$TEST_TMP/capability-override-workspace/AGENTS.override.md"
capability_inventory_json=$(
  cd "$TEST_TMP/capability-workspace"
  HOME="$TEST_TMP/capability-home" \
    XDG_STATE_HOME="$TEST_TMP/state" \
    XDG_CONFIG_HOME="$TEST_TMP/config" \
    XDG_CACHE_HOME="$TEST_TMP/cache" \
    TMPDIR="$TEST_TMP/tmp" \
    GIT_CEILING_DIRECTORIES="$TEST_TMP" \
    OPTIONAL_PROBE_MARKER="$TEST_TMP/optional-probe-executed" \
    PATH="$TEST_TMP/optional-bin:$PATH" \
    "$ROOT/scripts/inventory" --json
)
printf '%s\n' "$capability_inventory_json" | jq -e '
  .tools.optional.direnv == "available" and
  .codex.project_context_bootstrap_skill_present == true and
  .codex.workspace.git_repository == false and
  .codex.workspace.project_agents_present == true and
  .codex.workspace.codegraph_index_present == true and
  .codex.workspace.codegraph_auto_init == false and
  .codex.workspace.stop_validation_opt_in == true
' >/dev/null || fail "inventory did not report optional capability evidence"
printf '%s\n' "$capability_inventory_json" | grep -E '/Users/|/Volumes/' >/dev/null 2>&1 &&
  fail "inventory leaked an absolute machine path"
[ ! -e "$TEST_TMP/optional-probe-executed" ] ||
  fail "inventory executed an optional tool while probing availability"

override_inventory_json=$(
  cd "$TEST_TMP/capability-override-workspace"
  HOME="$TEST_TMP/capability-home" \
    XDG_STATE_HOME="$TEST_TMP/state" \
    XDG_CONFIG_HOME="$TEST_TMP/config" \
    XDG_CACHE_HOME="$TEST_TMP/cache" \
    TMPDIR="$TEST_TMP/tmp" \
    GIT_CEILING_DIRECTORIES="$TEST_TMP" \
    OPTIONAL_PROBE_MARKER="$TEST_TMP/optional-probe-executed" \
    PATH="$TEST_TMP/optional-bin:$PATH" \
    "$ROOT/scripts/inventory" --json
)
printf '%s\n' "$override_inventory_json" | jq -e '
  .codex.workspace.project_agents_present == true and
  .codex.workspace.codegraph_index_present == false and
  .codex.workspace.stop_validation_opt_in == false
' >/dev/null || fail "inventory did not distinguish optional workspace markers"
[ ! -e "$TEST_TMP/optional-probe-executed" ] ||
  fail "inventory executed an optional tool in the override-only case"
pass "inventory reports optional tools and workspace opt-ins without mutation"

"$ROOT/scripts/skill-audit" >/dev/null
pass "skill audit accepts audit-mode manifest"

"$ROOT/scripts/skill-audit" \
  --manifest "$ROOT/tests/fixtures/valid-skill-manifest.json" >/dev/null
pass "skill audit preserves explicit unknown provenance"

if "$ROOT/scripts/skill-audit" \
  --manifest "$ROOT/tests/fixtures/invalid-skill-manifest.json" >/dev/null 2>&1; then
  fail "skill audit accepted an invalid install target"
fi
pass "skill audit rejects invalid manifest entries"

before_count=$(find "$TEST_TMP" -mindepth 1 -print | wc -l | tr -d ' ')

plan_json=$(
  HOME="$TEST_TMP/home" \
    XDG_STATE_HOME="$TEST_TMP/state" \
    XDG_CONFIG_HOME="$TEST_TMP/config" \
    XDG_CACHE_HOME="$TEST_TMP/cache" \
    TMPDIR="$TEST_TMP/tmp" \
    "$ROOT/scripts/codex-environment" plan --json
)
printf '%s\n' "$plan_json" | jq -e '
  .schema_version == 1 and
  .mode == "read-only" and
  .intent == "plan" and
  .mutations.allowed == false and
  .mutations.state_dir_created == false and
  (.plan_digest | test("^sha256:[0-9a-f]{64}$")) and
  (.input_digest | test("^sha256:[0-9a-f]{64}$")) and
  all(.resources[]; .write_allowed == false) and
  .summary.total == 3
' >/dev/null || fail "plan does not satisfy the Safe Observer contract"
printf '%s\n' "$plan_json" | grep -E '/Users/|/Volumes/' >/dev/null 2>&1 &&
  fail "plan leaked an absolute machine path"
pass "plan is digest-bound, explainable, and path-redacted"

jq -e '
  (.properties.resources.items.allOf | length) == 2 and
  any(.properties.resources.items.allOf[];
    .then.required == ["source"]
  ) and
  (.properties.resources.items.properties.source.allOf | length) == 2 and
  any(.properties.resources.items.properties.source.allOf[];
    .if.properties.materializer.const == "raw-copy" and
    .then.properties.reference.pattern ==
      "^xdg-config:codex-environment/sources/[A-Za-z0-9][A-Za-z0-9._-]*$" and
    .then.properties.mode.enum == ["400", "600", "0400", "0600"]
  )
' "$ROOT/schemas/plan.schema.json" >/dev/null ||
  fail "plan schema does not bind portable raw-copy source evidence"
pass "plan schema requires materializer-specific source evidence"

second_plan_json=$(
  HOME="$TEST_TMP/home" \
    XDG_STATE_HOME="$TEST_TMP/state" \
    XDG_CONFIG_HOME="$TEST_TMP/config" \
    XDG_CACHE_HOME="$TEST_TMP/cache" \
    TMPDIR="$TEST_TMP/tmp" \
    "$ROOT/scripts/codex-environment" plan --json
)
[ "$plan_json" = "$second_plan_json" ] ||
  fail "unchanged inputs produced a different plan digest"
pass "plan is deterministic for unchanged inputs and observations"

enabled_plan_json=$(
  HOME="$TEST_TMP/home" \
    XDG_STATE_HOME="$TEST_TMP/state" \
    XDG_CONFIG_HOME="$TEST_TMP/config" \
    XDG_CACHE_HOME="$TEST_TMP/cache" \
    TMPDIR="$TEST_TMP/tmp" \
    "$ROOT/scripts/plan" --json \
    --profile "$ROOT/tests/fixtures/enabled-profile.json"
)
printf '%s\n' "$enabled_plan_json" | jq -e '
  .summary.blocked == 1 and
  any(.resources[]; .id == "global-agents" and .condition == "Ready") and
  any(.resources[];
    .id == "default-agent" and
    .ownership == "managed" and
    .action == "create" and
    .condition == "Blocked" and
    .desired_digest == null and
    .source.reference == "xdg-config:codex-environment/sources/default-agent.toml" and
    .source.materializer == "raw-copy" and
    .source.digest == null and
    .write_allowed == false
  )
' >/dev/null || fail "enabled profile did not expose ownership blockers"
pass "selected default agent remains blocked until a safe user source exists"

merged_plan_json=$(
  HOME="$TEST_TMP/home" \
    XDG_STATE_HOME="$TEST_TMP/state" \
    XDG_CONFIG_HOME="$TEST_TMP/config" \
    XDG_CACHE_HOME="$TEST_TMP/cache" \
    TMPDIR="$TEST_TMP/tmp" \
    "$ROOT/scripts/plan" --json \
    --profile "$ROOT/tests/fixtures/merged-profile.json"
)
printf '%s\n' "$merged_plan_json" | jq -e '
  .summary.missing == 1 and
  any(.resources[];
    .ownership == "merged" and
    .condition == "Missing" and
    .write_allowed == false
  )
' >/dev/null || fail "merged profile did not fail closed"
pass "missing merged target remains read-only"

for observer_command in init import plan; do
  HOME="$TEST_TMP/home" \
    XDG_STATE_HOME="$TEST_TMP/state" \
    XDG_CONFIG_HOME="$TEST_TMP/config" \
    XDG_CACHE_HOME="$TEST_TMP/cache" \
    TMPDIR="$TEST_TMP/tmp" \
    "$ROOT/scripts/codex-environment" "$observer_command" --json >/dev/null
done
pass "init, import, and plan are read-only observers"

dry_output=$(
  HOME="$TEST_TMP/home" \
    XDG_STATE_HOME="$TEST_TMP/state" \
    XDG_CONFIG_HOME="$TEST_TMP/config" \
    XDG_CACHE_HOME="$TEST_TMP/cache" \
    TMPDIR="$TEST_TMP/tmp" \
    "$ROOT/scripts/bootstrap" --dry-run
)
after_count=$(find "$TEST_TMP" -mindepth 1 -print | wc -l | tr -d ' ')
[ "$before_count" = "$after_count" ] ||
  fail "bootstrap dry-run changed entries under isolated user directories"
printf '%s\n' "$dry_output" | grep -q 'DRY-RUN complete' ||
  fail "bootstrap dry-run did not complete"
pass "bootstrap dry-run does not mutate isolated user directories"

plutil_output=$(
  HOME="$TEST_TMP/home" \
    XDG_STATE_HOME="$TEST_TMP/state" \
    XDG_CONFIG_HOME="$TEST_TMP/config" \
    XDG_CACHE_HOME="$TEST_TMP/cache" \
    TMPDIR="$TEST_TMP/tmp" \
    CODEX_ENV_JSON_BACKEND=plutil \
    "$ROOT/scripts/bootstrap" --dry-run
)
printf '%s\n' "$plutil_output" | grep -q 'BLOCKED jq is missing' ||
  fail "bootstrap did not exercise the plutil pre-jq path"
pass "bootstrap remains useful before jq is installed"

final_count=$(find "$TEST_TMP" -mindepth 1 -print | wc -l | tr -d ' ')
[ "$before_count" = "$final_count" ] ||
  fail "plutil bootstrap path changed entries under isolated user directories"

if CODEX_ENV_SCRIPT_DIR="$ROOT/scripts" \
  HOME="$TEST_TMP/home" \
  XDG_STATE_HOME=relative-state \
  sh -c '. "$1"; codex_env_state_dir' sh \
  "$ROOT/scripts/lib/common.sh" >/dev/null 2>&1; then
  fail "relative XDG_STATE_HOME was accepted"
fi
pass "future state writes reject relative XDG_STATE_HOME"

if "$ROOT/scripts/bootstrap" >/dev/null 2>&1; then
  fail "bootstrap accepted a non-dry-run invocation"
fi
pass "bootstrap fails closed without --dry-run"

if "$ROOT/scripts/bootstrap" --dry-run \
  --profile "$ROOT/tests/fixtures/invalid-profile.json" >/dev/null 2>&1; then
  fail "bootstrap accepted an invalid profile"
fi
pass "bootstrap rejects invalid profiles"

"$ROOT/scripts/bootstrap" --dry-run \
  --profile "$ROOT/tests/fixtures/enabled-profile.json" >/dev/null
pass "bootstrap previews enabled policy without applying it"

if "$ROOT/scripts/bootstrap" --dry-run \
  --profile "$ROOT/tests/fixtures/mismatched-profile.json" >/dev/null 2>&1; then
  fail "bootstrap accepted a profile/manifest mode mismatch"
fi
pass "bootstrap rejects profile/manifest mode mismatch"

file_mode() {
  if stat -f '%Lp' "$1" >/dev/null 2>&1; then
    stat -f '%Lp' "$1"
  else
    stat -c '%a' "$1"
  fi
}

digest_file() {
  if command -v shasum >/dev/null 2>&1; then
    shasum -a 256 "$1" | awk '{print $1}'
  else
    sha256sum "$1" | awk '{print $1}'
  fi
}

IMPORTED_CASE="$TEST_TMP/v11-profile-without-source"
mkdir -p \
  "$IMPORTED_CASE/home/.codex/agents" \
  "$IMPORTED_CASE/state" \
  "$IMPORTED_CASE/config" \
  "$IMPORTED_CASE/cache" \
  "$IMPORTED_CASE/tmp"
printf '%s\n' \
  'model = "user-model"' \
  'model_reasoning_effort = "low"' \
  'developer_instructions = "preserve user instructions"' \
  >"$IMPORTED_CASE/home/.codex/agents/default.toml"
cp "$IMPORTED_CASE/home/.codex/agents/default.toml" \
  "$IMPORTED_CASE/default.toml.before"
IMPORTED_PLAN="$IMPORTED_CASE/plan.json"
HOME="$IMPORTED_CASE/home" \
  XDG_STATE_HOME="$IMPORTED_CASE/state" \
  XDG_CONFIG_HOME="$IMPORTED_CASE/config" \
  XDG_CACHE_HOME="$IMPORTED_CASE/cache" \
  TMPDIR="$IMPORTED_CASE/tmp" \
  "$ROOT/scripts/plan" --json --for-apply \
  --profile "$ROOT/tests/fixtures/enabled-profile.json" >"$IMPORTED_PLAN"
IMPORTED_DIGEST=$(jq -r '.plan_digest' "$IMPORTED_PLAN")
jq -e '
  .mode == "apply" and
  .mutations.allowed == false and
  any(.resources[];
    .id == "default-agent" and
    .ownership == "managed" and
    .action == "adopt" and
    .condition == "Blocked" and
    .desired_digest == null and
    .source.digest == null and
    .write_allowed == false
  )
' "$IMPORTED_PLAN" >/dev/null ||
  fail "legacy selected profile without a private source produced a writable plan"
HOME="$IMPORTED_CASE/home" \
  XDG_STATE_HOME="$IMPORTED_CASE/state" \
  XDG_CONFIG_HOME="$IMPORTED_CASE/config" \
  XDG_CACHE_HOME="$IMPORTED_CASE/cache" \
  TMPDIR="$IMPORTED_CASE/tmp" \
  "$ROOT/scripts/plan" --json --for-apply \
  --profile "$ROOT/tests/fixtures/enabled-profile.json" \
  --adopt default-agent >"$IMPORTED_CASE/adopt-plan.json"
jq -e '
  .mutations.allowed == false and
  any(.resources[];
    .id == "default-agent" and
    .condition == "Blocked" and
    .write_allowed == false
  )
' "$IMPORTED_CASE/adopt-plan.json" >/dev/null ||
  fail "adoption bypassed the required private source"
if HOME="$IMPORTED_CASE/home" \
  XDG_STATE_HOME="$IMPORTED_CASE/state" \
  XDG_CONFIG_HOME="$IMPORTED_CASE/config" \
  XDG_CACHE_HOME="$IMPORTED_CASE/cache" \
  TMPDIR="$IMPORTED_CASE/tmp" \
  "$ROOT/scripts/apply" \
  --plan "$IMPORTED_PLAN" \
  --profile "$ROOT/tests/fixtures/enabled-profile.json" \
  --approve "$IMPORTED_DIGEST" >/dev/null 2>&1; then
  fail "apply accepted a selected profile without its private source"
fi
cmp "$IMPORTED_CASE/default.toml.before" \
  "$IMPORTED_CASE/home/.codex/agents/default.toml" >/dev/null ||
  fail "blocked selected profile changed existing user content"
[ ! -e "$IMPORTED_CASE/state/codex-environment" ] ||
  fail "denied source-less apply created local state"
pass "v1.1 selected profiles do not gain implicit write access after upgrade"

RAW_CASE="$TEST_TMP/v12-raw-copy"
RAW_SOURCE_DIR="$RAW_CASE/config/codex-environment/sources"
mkdir -p \
  "$RAW_CASE/home" \
  "$RAW_CASE/state" \
  "$RAW_SOURCE_DIR" \
  "$RAW_CASE/cache" \
  "$RAW_CASE/tmp"
chmod 700 \
  "$RAW_CASE/config" \
  "$RAW_CASE/config/codex-environment" \
  "$RAW_SOURCE_DIR"
RAW_SOURCE="$RAW_SOURCE_DIR/default-agent.toml"
printf '%s\n' \
  'model = "future-user-model"' \
  'unknown_future_key = { enabled = true, level = 7 }' \
  'developer_instructions = """' \
  'PRIVATE-SENTINEL-DO-NOT-LEAK' \
  'Preserve multiline instructions byte for byte.' \
  '"""' \
  >"$RAW_SOURCE"
chmod 600 "$RAW_SOURCE"
RAW_PLAN="$RAW_CASE/plan.json"
HOME="$RAW_CASE/home" \
  XDG_STATE_HOME="$RAW_CASE/state" \
  XDG_CONFIG_HOME="$RAW_CASE/config" \
  XDG_CACHE_HOME="$RAW_CASE/cache" \
  TMPDIR="$RAW_CASE/tmp" \
  "$ROOT/scripts/plan" --json --for-apply \
  --profile "$ROOT/tests/fixtures/enabled-profile.json" >"$RAW_PLAN"
RAW_DIGEST=$(jq -r '.plan_digest' "$RAW_PLAN")
jq -e '
  .mode == "apply" and
  .mutations.allowed == true and
  any(.inputs[];
    .path == "xdg-config:codex-environment/sources/default-agent.toml" and
    (.digest | test("^sha256:[0-9a-f]{64}$"))
  ) and
  any(.resources[];
    .id == "default-agent" and
    .ownership == "managed" and
    .action == "create" and
    .condition == "Missing" and
    .write_allowed == true and
    .desired_digest == .source.digest and
    .source.reference == "xdg-config:codex-environment/sources/default-agent.toml" and
    .source.materializer == "raw-copy" and
    .source.size > 0 and
    .source.mode == "600"
  )
' "$RAW_PLAN" >/dev/null ||
  fail "safe raw-copy source did not produce an executable digest-bound plan"
if grep -F 'PRIVATE-SENTINEL-DO-NOT-LEAK' "$RAW_PLAN" >/dev/null 2>&1 ||
  grep -F "$RAW_CASE" "$RAW_PLAN" >/dev/null 2>&1; then
  fail "raw-copy plan leaked source content or an absolute path"
fi
HOME="$RAW_CASE/home" \
  XDG_STATE_HOME="$RAW_CASE/state" \
  XDG_CONFIG_HOME="$RAW_CASE/config" \
  XDG_CACHE_HOME="$RAW_CASE/cache" \
  TMPDIR="$RAW_CASE/tmp" \
  CODEX_ENV_DOCTOR_BIN=/usr/bin/true \
  "$ROOT/scripts/apply" --plan "$RAW_PLAN" \
  --profile "$ROOT/tests/fixtures/enabled-profile.json" \
  --approve "$RAW_DIGEST" >/dev/null
RAW_TARGET="$RAW_CASE/home/.codex/agents/default.toml"
cmp "$RAW_SOURCE" "$RAW_TARGET" >/dev/null ||
  fail "raw-copy apply did not preserve the complete desired file"
[ "$(file_mode "$RAW_TARGET")" = 600 ] ||
  fail "raw-copy apply did not secure the installed target"
RAW_STATE="$RAW_CASE/state/codex-environment"
RAW_RUN_ID=$(jq -r '.run_id' "$RAW_STATE/last-success.json")
HOME="$RAW_CASE/home" \
  XDG_STATE_HOME="$RAW_CASE/state" \
  XDG_CONFIG_HOME="$RAW_CASE/config" \
  XDG_CACHE_HOME="$RAW_CASE/cache" \
  TMPDIR="$RAW_CASE/tmp" \
  "$ROOT/scripts/rollback" --run "$RAW_RUN_ID" \
  --approve "$RAW_DIGEST" >/dev/null
[ ! -e "$RAW_TARGET" ] ||
  fail "raw-copy rollback did not restore the pre-apply missing state"
pass "raw-copy preserves unknown TOML and multiline instructions without leaking the source"

RAW_DRIFT_CASE="$TEST_TMP/v12-raw-copy-drift"
RAW_DRIFT_SOURCE_DIR="$RAW_DRIFT_CASE/config/codex-environment/sources"
mkdir -p \
  "$RAW_DRIFT_CASE/home" \
  "$RAW_DRIFT_CASE/state" \
  "$RAW_DRIFT_SOURCE_DIR" \
  "$RAW_DRIFT_CASE/cache" \
  "$RAW_DRIFT_CASE/tmp"
chmod 700 \
  "$RAW_DRIFT_CASE/config" \
  "$RAW_DRIFT_CASE/config/codex-environment" \
  "$RAW_DRIFT_SOURCE_DIR"
printf 'model = "before-plan"\n' \
  >"$RAW_DRIFT_SOURCE_DIR/default-agent.toml"
chmod 600 "$RAW_DRIFT_SOURCE_DIR/default-agent.toml"
RAW_DRIFT_PLAN="$RAW_DRIFT_CASE/plan.json"
HOME="$RAW_DRIFT_CASE/home" \
  XDG_STATE_HOME="$RAW_DRIFT_CASE/state" \
  XDG_CONFIG_HOME="$RAW_DRIFT_CASE/config" \
  XDG_CACHE_HOME="$RAW_DRIFT_CASE/cache" \
  TMPDIR="$RAW_DRIFT_CASE/tmp" \
  "$ROOT/scripts/plan" --json --for-apply \
  --profile "$ROOT/tests/fixtures/enabled-profile.json" >"$RAW_DRIFT_PLAN"
RAW_DRIFT_DIGEST=$(jq -r '.plan_digest' "$RAW_DRIFT_PLAN")
printf 'model = "changed-after-plan"\n' \
  >"$RAW_DRIFT_SOURCE_DIR/default-agent.toml"
if HOME="$RAW_DRIFT_CASE/home" \
  XDG_STATE_HOME="$RAW_DRIFT_CASE/state" \
  XDG_CONFIG_HOME="$RAW_DRIFT_CASE/config" \
  XDG_CACHE_HOME="$RAW_DRIFT_CASE/cache" \
  TMPDIR="$RAW_DRIFT_CASE/tmp" \
  CODEX_ENV_DOCTOR_BIN=/usr/bin/true \
  "$ROOT/scripts/apply" --plan "$RAW_DRIFT_PLAN" \
  --profile "$ROOT/tests/fixtures/enabled-profile.json" \
  --approve "$RAW_DRIFT_DIGEST" >/dev/null 2>&1; then
  fail "apply accepted a raw-copy source that changed after planning"
fi
[ ! -e "$RAW_DRIFT_CASE/home/.codex/agents/default.toml" ] ||
  fail "raw-copy source drift denial still wrote the target"
if find "$RAW_DRIFT_CASE/state/codex-environment/backups" \
  -name manifest.json -type f -print 2>/dev/null | grep -q .; then
  fail "raw-copy source drift denial created a backup manifest"
fi
pass "raw-copy source drift is denied before backup or target write"

UNSAFE_SOURCE_CASE="$TEST_TMP/v12-unsafe-source"
UNSAFE_SOURCE_DIR="$UNSAFE_SOURCE_CASE/config/codex-environment/sources"
mkdir -p \
  "$UNSAFE_SOURCE_CASE/home" \
  "$UNSAFE_SOURCE_CASE/state" \
  "$UNSAFE_SOURCE_DIR" \
  "$UNSAFE_SOURCE_CASE/cache" \
  "$UNSAFE_SOURCE_CASE/tmp"
chmod 700 \
  "$UNSAFE_SOURCE_CASE/config" \
  "$UNSAFE_SOURCE_CASE/config/codex-environment" \
  "$UNSAFE_SOURCE_DIR"
printf 'unsafe-permissions\n' \
  >"$UNSAFE_SOURCE_DIR/default-agent.toml"
chmod 666 "$UNSAFE_SOURCE_DIR/default-agent.toml"
UNSAFE_PLAN="$UNSAFE_SOURCE_CASE/unsafe-plan.json"
HOME="$UNSAFE_SOURCE_CASE/home" \
  XDG_STATE_HOME="$UNSAFE_SOURCE_CASE/state" \
  XDG_CONFIG_HOME="$UNSAFE_SOURCE_CASE/config" \
  XDG_CACHE_HOME="$UNSAFE_SOURCE_CASE/cache" \
  TMPDIR="$UNSAFE_SOURCE_CASE/tmp" \
  "$ROOT/scripts/plan" --json --for-apply \
  --profile "$ROOT/tests/fixtures/enabled-profile.json" >"$UNSAFE_PLAN"
jq -e '
  .mutations.allowed == false and
  any(.resources[];
    .id == "default-agent" and
    .condition == "Blocked" and
    .source.digest == null and
    .write_allowed == false
  )
' "$UNSAFE_PLAN" >/dev/null ||
  fail "group/world-writable raw-copy source was not blocked"
chmod 644 "$UNSAFE_SOURCE_DIR/default-agent.toml"
HOME="$UNSAFE_SOURCE_CASE/home" \
  XDG_STATE_HOME="$UNSAFE_SOURCE_CASE/state" \
  XDG_CONFIG_HOME="$UNSAFE_SOURCE_CASE/config" \
  XDG_CACHE_HOME="$UNSAFE_SOURCE_CASE/cache" \
  TMPDIR="$UNSAFE_SOURCE_CASE/tmp" \
  "$ROOT/scripts/plan" --json --for-apply \
  --profile "$ROOT/tests/fixtures/enabled-profile.json" \
  >"$UNSAFE_SOURCE_CASE/readable-plan.json"
jq -e '
  .mutations.allowed == false and
  any(.resources[];
    .id == "default-agent" and
    .condition == "Blocked" and
    .source.digest == null and
    .write_allowed == false
  )
' "$UNSAFE_SOURCE_CASE/readable-plan.json" >/dev/null ||
  fail "group/world-readable private raw-copy source was not blocked"
printf 'outside-source\n' >"$UNSAFE_SOURCE_CASE/outside.toml"
rm "$UNSAFE_SOURCE_DIR/default-agent.toml"
ln -s "$UNSAFE_SOURCE_CASE/outside.toml" \
  "$UNSAFE_SOURCE_DIR/default-agent.toml"
HOME="$UNSAFE_SOURCE_CASE/home" \
  XDG_STATE_HOME="$UNSAFE_SOURCE_CASE/state" \
  XDG_CONFIG_HOME="$UNSAFE_SOURCE_CASE/config" \
  XDG_CACHE_HOME="$UNSAFE_SOURCE_CASE/cache" \
  TMPDIR="$UNSAFE_SOURCE_CASE/tmp" \
  "$ROOT/scripts/plan" --json --for-apply \
  --profile "$ROOT/tests/fixtures/enabled-profile.json" \
  >"$UNSAFE_SOURCE_CASE/symlink-plan.json"
jq -e '
  .mutations.allowed == false and
  any(.resources[];
    .id == "default-agent" and
    .condition == "Blocked" and
    .write_allowed == false
  )
' "$UNSAFE_SOURCE_CASE/symlink-plan.json" >/dev/null ||
  fail "symbolic-link raw-copy source was not blocked"
rm "$UNSAFE_SOURCE_DIR/default-agent.toml"
printf 'safe-file-in-unsafe-directory\n' \
  >"$UNSAFE_SOURCE_DIR/default-agent.toml"
chmod 600 "$UNSAFE_SOURCE_DIR/default-agent.toml"
chmod 777 "$UNSAFE_SOURCE_DIR"
HOME="$UNSAFE_SOURCE_CASE/home" \
  XDG_STATE_HOME="$UNSAFE_SOURCE_CASE/state" \
  XDG_CONFIG_HOME="$UNSAFE_SOURCE_CASE/config" \
  XDG_CACHE_HOME="$UNSAFE_SOURCE_CASE/cache" \
  TMPDIR="$UNSAFE_SOURCE_CASE/tmp" \
  "$ROOT/scripts/plan" --json --for-apply \
  --profile "$ROOT/tests/fixtures/enabled-profile.json" \
  >"$UNSAFE_SOURCE_CASE/directory-mode-plan.json"
jq -e '
  .mutations.allowed == false and
  any(.resources[];
    .id == "default-agent" and
    .condition == "Blocked" and
    .write_allowed == false
  )
' "$UNSAFE_SOURCE_CASE/directory-mode-plan.json" >/dev/null ||
  fail "group/world-writable raw-copy source directory was not blocked"
chmod 700 "$UNSAFE_SOURCE_DIR"
rm "$UNSAFE_SOURCE_DIR/default-agent.toml"
rmdir "$UNSAFE_SOURCE_DIR"
mkdir "$UNSAFE_SOURCE_CASE/outside-sources"
printf 'source-through-parent-link\n' \
  >"$UNSAFE_SOURCE_CASE/outside-sources/default-agent.toml"
chmod 600 "$UNSAFE_SOURCE_CASE/outside-sources/default-agent.toml"
ln -s "$UNSAFE_SOURCE_CASE/outside-sources" "$UNSAFE_SOURCE_DIR"
HOME="$UNSAFE_SOURCE_CASE/home" \
  XDG_STATE_HOME="$UNSAFE_SOURCE_CASE/state" \
  XDG_CONFIG_HOME="$UNSAFE_SOURCE_CASE/config" \
  XDG_CACHE_HOME="$UNSAFE_SOURCE_CASE/cache" \
  TMPDIR="$UNSAFE_SOURCE_CASE/tmp" \
  "$ROOT/scripts/plan" --json --for-apply \
  --profile "$ROOT/tests/fixtures/enabled-profile.json" \
  >"$UNSAFE_SOURCE_CASE/parent-symlink-plan.json"
jq -e '
  .mutations.allowed == false and
  any(.resources[];
    .id == "default-agent" and
    .condition == "Blocked" and
    .write_allowed == false
  )
' "$UNSAFE_SOURCE_CASE/parent-symlink-plan.json" >/dev/null ||
  fail "symbolic-link raw-copy source directory was not blocked"
if CODEX_ENV_SCRIPT_DIR="$ROOT/scripts" \
  HOME="$UNSAFE_SOURCE_CASE/home" \
  XDG_CONFIG_HOME="$UNSAFE_SOURCE_CASE/config" \
  sh -c '. "$1"; codex_env_source_name "$2"' sh \
  "$ROOT/scripts/lib/common.sh" \
  'xdg-config:codex-environment/sources/../escape.toml' \
  >/dev/null 2>&1; then
  fail "raw-copy source reference accepted path traversal"
fi
if CODEX_ENV_SCRIPT_DIR="$ROOT/scripts" \
  HOME="$UNSAFE_SOURCE_CASE/home" \
  XDG_CONFIG_HOME=relative-config \
  sh -c '. "$1"; codex_env_source_absolute "$2"' sh \
  "$ROOT/scripts/lib/common.sh" \
  'xdg-config:codex-environment/sources/default-agent.toml' \
  >/dev/null 2>&1; then
  fail "raw-copy source resolver accepted relative XDG_CONFIG_HOME"
fi
pass "raw-copy rejects unsafe permissions, source symlinks, traversal, and relative XDG roots"

TRANSACTION_ROOT="$TEST_TMP/managed-contract-root"
mkdir -p "$TRANSACTION_ROOT"
cp -R \
  "$ROOT/scripts" \
  "$ROOT/manifests" \
  "$ROOT/schemas" \
  "$ROOT/migrations" \
  "$ROOT/chezmoi" \
  "$TRANSACTION_ROOT/"
cp "$ROOT/VERSION" "$ROOT/Brewfile" "$TRANSACTION_ROOT/"
jq '
  (.portable_policy.targets[] | select(.id == "default-agent")) |=
    (
      .source = "dot_codex/agents/default.toml.tmpl" |
      .ownership = "managed" |
      .materializer = "chezmoi" |
      .management_strategy = "replace-after-adoption"
    )
' "$ROOT/manifests/environment.json" \
  >"$TRANSACTION_ROOT/manifests/environment.managed.json"
mv "$TRANSACTION_ROOT/manifests/environment.managed.json" \
  "$TRANSACTION_ROOT/manifests/environment.json"
TRANSACTION_PLAN="$TRANSACTION_ROOT/scripts/plan"
TRANSACTION_APPLY="$TRANSACTION_ROOT/scripts/apply"
TRANSACTION_CLI="$TRANSACTION_ROOT/scripts/codex-environment"
TRANSACTION_ROLLBACK="$TRANSACTION_ROOT/scripts/rollback"

SUCCESS_CASE="$TEST_TMP/v02-success"
mkdir -p \
  "$SUCCESS_CASE/home" \
  "$SUCCESS_CASE/state" \
  "$SUCCESS_CASE/config" \
  "$SUCCESS_CASE/cache" \
  "$SUCCESS_CASE/tmp"
SUCCESS_PLAN="$SUCCESS_CASE/plan.json"
HOME="$SUCCESS_CASE/home" \
  XDG_STATE_HOME="$SUCCESS_CASE/state" \
  XDG_CONFIG_HOME="$SUCCESS_CASE/config" \
  XDG_CACHE_HOME="$SUCCESS_CASE/cache" \
  TMPDIR="$SUCCESS_CASE/tmp" \
  CODEX_ENV_CHEZMOI_BIN="$ROOT/tests/fixtures/bin/chezmoi" \
  "$TRANSACTION_PLAN" --json --for-apply \
  --profile "$ROOT/tests/fixtures/enabled-profile.json" >"$SUCCESS_PLAN"
SUCCESS_DIGEST=$(jq -r '.plan_digest' "$SUCCESS_PLAN")
jq -e '
  .mode == "apply" and
  .mutations.allowed == true and
  any(.resources[];
    .id == "default-agent" and
    .action == "create" and
    .write_allowed == true
  ) and
  all(.resources[];
    if .id == "global-agents" then .write_allowed == false else true end
  )
' "$SUCCESS_PLAN" >/dev/null ||
  fail "apply plan did not isolate the managed target"
HOME="$SUCCESS_CASE/home" \
  XDG_STATE_HOME="$SUCCESS_CASE/state" \
  XDG_CONFIG_HOME="$SUCCESS_CASE/config" \
  XDG_CACHE_HOME="$SUCCESS_CASE/cache" \
  TMPDIR="$SUCCESS_CASE/tmp" \
  CODEX_ENV_CHEZMOI_BIN="$ROOT/tests/fixtures/bin/chezmoi" \
  CODEX_ENV_DOCTOR_BIN=/usr/bin/true \
  "$TRANSACTION_CLI" apply \
  --plan "$SUCCESS_PLAN" \
  --profile "$ROOT/tests/fixtures/enabled-profile.json" \
  --approve "$SUCCESS_DIGEST" >/dev/null
SUCCESS_TARGET="$SUCCESS_CASE/home/.codex/agents/default.toml"
[ -f "$SUCCESS_TARGET" ] || fail "approved managed target was not created"
[ ! -e "$SUCCESS_CASE/home/.codex/AGENTS.md" ] ||
  fail "unselected merged target was modified"
SUCCESS_TARGET_DIGEST=$(digest_file "$SUCCESS_TARGET")
[ "sha256:$SUCCESS_TARGET_DIGEST" = \
  "$(jq -r '.resources[] | select(.id == "default-agent") | .desired_digest' "$SUCCESS_PLAN")" ] ||
  fail "applied target digest does not match the approved plan"
SUCCESS_STATE="$SUCCESS_CASE/state/codex-environment"
jq -e '
  .schema_version == 1 and
  (.run_id | type == "string") and
  .plan_digest == $digest
' --arg digest "$SUCCESS_DIGEST" "$SUCCESS_STATE/last-success.json" >/dev/null ||
  fail "last-success was not recorded"
SUCCESS_RUN_ID=$(jq -r '.run_id' "$SUCCESS_STATE/last-success.json")
jq -e '
  .status == "succeeded" and
  .error == null
' "$SUCCESS_STATE/runs/$SUCCESS_RUN_ID/state.json" >/dev/null ||
  fail "successful run state was not recorded"
jq -e '
  .schema_version == 1 and
  .state_schema_version == 1 and
  .created_by_version == "1.5.0"
' "$SUCCESS_STATE/state-metadata.json" >/dev/null ||
  fail "successful apply did not record state compatibility metadata"
jq -e '
  (.manifest_digest | test("^sha256:[0-9a-f]{64}$")) and
  .resources == [{
    id: "default-agent",
    path: "~/.codex/agents/default.toml",
    ownership: "managed",
    pre_exists: false,
    pre_digest: null,
    pre_mode: null,
    backup_file: null,
    applied_digest: .resources[0].applied_digest
  }]
' "$SUCCESS_STATE/backups/$SUCCESS_RUN_ID/manifest.json" >/dev/null ||
  fail "backup manifest does not describe the created target"
[ ! -d "$SUCCESS_STATE/lock" ] || fail "successful apply leaked its lock"
pass "approved apply writes only the managed target and records local state"

LOCK_CASE="$TEST_TMP/v02-lock"
mkdir -p \
  "$LOCK_CASE/home" \
  "$LOCK_CASE/state/codex-environment/lock" \
  "$LOCK_CASE/config" \
  "$LOCK_CASE/cache" \
  "$LOCK_CASE/tmp"
LOCK_PLAN="$LOCK_CASE/plan.json"
HOME="$LOCK_CASE/home" \
  XDG_STATE_HOME="$LOCK_CASE/state" \
  XDG_CONFIG_HOME="$LOCK_CASE/config" \
  XDG_CACHE_HOME="$LOCK_CASE/cache" \
  TMPDIR="$LOCK_CASE/tmp" \
  CODEX_ENV_CHEZMOI_BIN="$ROOT/tests/fixtures/bin/chezmoi" \
  "$TRANSACTION_PLAN" --json --for-apply \
  --profile "$ROOT/tests/fixtures/enabled-profile.json" >"$LOCK_PLAN"
LOCK_DIGEST=$(jq -r '.plan_digest' "$LOCK_PLAN")
if HOME="$LOCK_CASE/home" \
  XDG_STATE_HOME="$LOCK_CASE/state" \
  XDG_CONFIG_HOME="$LOCK_CASE/config" \
  XDG_CACHE_HOME="$LOCK_CASE/cache" \
  TMPDIR="$LOCK_CASE/tmp" \
  CODEX_ENV_CHEZMOI_BIN="$ROOT/tests/fixtures/bin/chezmoi" \
  CODEX_ENV_DOCTOR_BIN=/usr/bin/true \
  "$TRANSACTION_APPLY" --plan "$LOCK_PLAN" \
  --profile "$ROOT/tests/fixtures/enabled-profile.json" \
  --approve "$LOCK_DIGEST" >/dev/null 2>&1; then
  fail "apply ignored an existing exclusive lock"
fi
[ ! -e "$LOCK_CASE/home/.codex/agents/default.toml" ] ||
  fail "lock denial still wrote a target"
[ -d "$LOCK_CASE/state/codex-environment/lock" ] ||
  fail "lock denial removed another process lock"
pass "exclusive lock denies concurrent mutation"

STALE_CASE="$TEST_TMP/v02-stale"
mkdir -p \
  "$STALE_CASE/home" \
  "$STALE_CASE/state" \
  "$STALE_CASE/config" \
  "$STALE_CASE/cache" \
  "$STALE_CASE/tmp"
STALE_PLAN="$STALE_CASE/plan.json"
HOME="$STALE_CASE/home" \
  XDG_STATE_HOME="$STALE_CASE/state" \
  XDG_CONFIG_HOME="$STALE_CASE/config" \
  XDG_CACHE_HOME="$STALE_CASE/cache" \
  TMPDIR="$STALE_CASE/tmp" \
  CODEX_ENV_CHEZMOI_BIN="$ROOT/tests/fixtures/bin/chezmoi" \
  "$TRANSACTION_PLAN" --json --for-apply \
  --profile "$ROOT/tests/fixtures/enabled-profile.json" >"$STALE_PLAN"
STALE_DIGEST=$(jq -r '.plan_digest' "$STALE_PLAN")
mkdir -p "$STALE_CASE/home/.codex/agents"
printf 'user-created-after-plan\n' >"$STALE_CASE/home/.codex/agents/default.toml"
if HOME="$STALE_CASE/home" \
  XDG_STATE_HOME="$STALE_CASE/state" \
  XDG_CONFIG_HOME="$STALE_CASE/config" \
  XDG_CACHE_HOME="$STALE_CASE/cache" \
  TMPDIR="$STALE_CASE/tmp" \
  CODEX_ENV_CHEZMOI_BIN="$ROOT/tests/fixtures/bin/chezmoi" \
  CODEX_ENV_DOCTOR_BIN=/usr/bin/true \
  "$TRANSACTION_APPLY" --plan "$STALE_PLAN" \
  --profile "$ROOT/tests/fixtures/enabled-profile.json" \
  --approve "$STALE_DIGEST" >/dev/null 2>&1; then
  fail "apply accepted a stale observation"
fi
grep -q '^user-created-after-plan$' \
  "$STALE_CASE/home/.codex/agents/default.toml" ||
  fail "stale-plan denial changed user data"
if find "$STALE_CASE/state/codex-environment/backups" \
  -name manifest.json -type f -print 2>/dev/null | grep -q .; then
  fail "stale-plan denial created a backup manifest"
fi
pass "stale plan is denied before backup or target write"

MERGED_CASE="$TEST_TMP/v02-merged"
mkdir -p \
  "$MERGED_CASE/home/.codex" \
  "$MERGED_CASE/state" \
  "$MERGED_CASE/config" \
  "$MERGED_CASE/cache" \
  "$MERGED_CASE/tmp"
printf 'user-owned-agents\n' >"$MERGED_CASE/home/.codex/AGENTS.md"
MERGED_PLAN="$MERGED_CASE/plan.json"
HOME="$MERGED_CASE/home" \
  XDG_STATE_HOME="$MERGED_CASE/state" \
  XDG_CONFIG_HOME="$MERGED_CASE/config" \
  XDG_CACHE_HOME="$MERGED_CASE/cache" \
  TMPDIR="$MERGED_CASE/tmp" \
  CODEX_ENV_CHEZMOI_BIN="$ROOT/tests/fixtures/bin/chezmoi" \
  "$TRANSACTION_PLAN" --json --for-apply \
  --profile "$ROOT/tests/fixtures/merged-profile.json" >"$MERGED_PLAN"
MERGED_DIGEST=$(jq -r '.plan_digest' "$MERGED_PLAN")
jq -e '
  .mutations.allowed == false and
  any(.resources[];
    .id == "global-agents" and
    .condition == "Conflict" and
    .write_allowed == false
  )
' "$MERGED_PLAN" >/dev/null || fail "unmarked merged target was not rejected"
if HOME="$MERGED_CASE/home" \
  XDG_STATE_HOME="$MERGED_CASE/state" \
  XDG_CONFIG_HOME="$MERGED_CASE/config" \
  XDG_CACHE_HOME="$MERGED_CASE/cache" \
  TMPDIR="$MERGED_CASE/tmp" \
  CODEX_ENV_CHEZMOI_BIN="$ROOT/tests/fixtures/bin/chezmoi" \
  "$ROOT/scripts/apply" --plan "$MERGED_PLAN" \
  --profile "$ROOT/tests/fixtures/merged-profile.json" \
  --approve "$MERGED_DIGEST" >/dev/null 2>&1; then
  fail "apply accepted a semantic-merge target"
fi
grep -q '^user-owned-agents$' "$MERGED_CASE/home/.codex/AGENTS.md" ||
  fail "blocked merged target changed"
pass "merged ownership remains read-only"

MARKER_BEGIN='<!-- codex-environment:global-agents:managed-section-v1 BEGIN -->'
MARKER_END='<!-- codex-environment:global-agents:managed-section-v1 END -->'
for marker_state in valid absent missing-begin missing-end duplicate nested reversed; do
  MARKER_CASE="$TEST_TMP/v13-marker-$marker_state"
  mkdir -p \
    "$MARKER_CASE/home/.codex" \
    "$MARKER_CASE/state" \
    "$MARKER_CASE/config" \
    "$MARKER_CASE/cache" \
    "$MARKER_CASE/tmp"
  MARKER_TARGET="$MARKER_CASE/home/.codex/AGENTS.md"
  case "$marker_state" in
    valid)
      printf '%s\nmanaged\n%s\n' "$MARKER_BEGIN" "$MARKER_END" \
        >"$MARKER_TARGET"
      marker_condition=Blocked
      ;;
    absent)
      printf '%s\n' 'user-owned content' >"$MARKER_TARGET"
      marker_condition=Conflict
      ;;
    missing-begin)
      printf '%s\n' "$MARKER_END" >"$MARKER_TARGET"
      marker_condition=Conflict
      ;;
    missing-end)
      printf '%s\n' "$MARKER_BEGIN" >"$MARKER_TARGET"
      marker_condition=Conflict
      ;;
    duplicate)
      printf '%s\n%s\n%s\n%s\n' \
        "$MARKER_BEGIN" "$MARKER_END" "$MARKER_BEGIN" "$MARKER_END" \
        >"$MARKER_TARGET"
      marker_condition=Conflict
      ;;
    nested)
      printf '%s\n%s\n%s\n%s\n' \
        "$MARKER_BEGIN" "$MARKER_BEGIN" "$MARKER_END" "$MARKER_END" \
        >"$MARKER_TARGET"
      marker_condition=Conflict
      ;;
    reversed)
      printf '%s\n%s\n' "$MARKER_END" "$MARKER_BEGIN" >"$MARKER_TARGET"
      marker_condition=Conflict
      ;;
  esac
  detected_state=$(
    sh -c '. "$1"; codex_env_managed_section_state "$2" "$3"' sh \
      "$ROOT/scripts/lib/managed-section.sh" \
      "$MARKER_TARGET" \
      codex-environment:global-agents
  )
  [ "$detected_state" = "$marker_state" ] ||
    fail "managed-section detector misclassified $marker_state as $detected_state"
  marker_digest_before=$(digest_file "$MARKER_TARGET")
  MARKER_PLAN="$MARKER_CASE/plan.json"
  HOME="$MARKER_CASE/home" \
    XDG_STATE_HOME="$MARKER_CASE/state" \
    XDG_CONFIG_HOME="$MARKER_CASE/config" \
    XDG_CACHE_HOME="$MARKER_CASE/cache" \
    TMPDIR="$MARKER_CASE/tmp" \
    CODEX_ENV_CHEZMOI_BIN="$ROOT/tests/fixtures/bin/chezmoi" \
    "$TRANSACTION_PLAN" --json --for-apply \
    --profile "$ROOT/tests/fixtures/merged-profile.json" >"$MARKER_PLAN"
  jq -e \
    --arg condition "$marker_condition" '
      .mutations.allowed == false and
      any(.resources[];
        .id == "global-agents" and
        .action == "merge" and
        .condition == $condition and
        .write_allowed == false
      )
    ' "$MARKER_PLAN" >/dev/null ||
    fail "managed-section plan did not fail closed for $marker_state"
  [ "$marker_digest_before" = "$(digest_file "$MARKER_TARGET")" ] ||
    fail "managed-section detection changed $marker_state content"
  [ ! -e "$MARKER_CASE/state/codex-environment" ] ||
    fail "managed-section detection wrote observed state for $marker_state"
done
if HOME="$TEST_TMP/v13-marker-valid/home" \
  XDG_STATE_HOME="$TEST_TMP/v13-marker-valid/state" \
  XDG_CONFIG_HOME="$TEST_TMP/v13-marker-valid/config" \
  XDG_CACHE_HOME="$TEST_TMP/v13-marker-valid/cache" \
  TMPDIR="$TEST_TMP/v13-marker-valid/tmp" \
  CODEX_ENV_CHEZMOI_BIN="$ROOT/tests/fixtures/bin/chezmoi" \
  "$TRANSACTION_PLAN" --json --for-apply \
  --profile "$ROOT/tests/fixtures/merged-profile.json" \
  --adopt global-agents >/dev/null 2>&1; then
  fail "merged ownership accepted managed-target adoption"
fi
pass "managed-section marker states are deterministic and never writable"

SYMLINK_CASE="$TEST_TMP/v02-symlink"
mkdir -p \
  "$SYMLINK_CASE/home/.codex/agents" \
  "$SYMLINK_CASE/state" \
  "$SYMLINK_CASE/config" \
  "$SYMLINK_CASE/cache" \
  "$SYMLINK_CASE/tmp"
printf 'outside-sentinel\n' >"$SYMLINK_CASE/outside.txt"
ln -s "$SYMLINK_CASE/outside.txt" \
  "$SYMLINK_CASE/home/.codex/agents/default.toml"
SYMLINK_PLAN="$SYMLINK_CASE/plan.json"
HOME="$SYMLINK_CASE/home" \
  XDG_STATE_HOME="$SYMLINK_CASE/state" \
  XDG_CONFIG_HOME="$SYMLINK_CASE/config" \
  XDG_CACHE_HOME="$SYMLINK_CASE/cache" \
  TMPDIR="$SYMLINK_CASE/tmp" \
  CODEX_ENV_CHEZMOI_BIN="$ROOT/tests/fixtures/bin/chezmoi" \
  "$TRANSACTION_PLAN" --json --for-apply \
  --profile "$ROOT/tests/fixtures/enabled-profile.json" \
  --adopt default-agent >"$SYMLINK_PLAN"
SYMLINK_DIGEST=$(jq -r '.plan_digest' "$SYMLINK_PLAN")
jq -e '
  .mutations.allowed == false and
  any(.resources[];
    .id == "default-agent" and
    .condition == "Conflict" and
    .write_allowed == false
  )
' "$SYMLINK_PLAN" >/dev/null || fail "symbolic-link target was not rejected"
if HOME="$SYMLINK_CASE/home" \
  XDG_STATE_HOME="$SYMLINK_CASE/state" \
  XDG_CONFIG_HOME="$SYMLINK_CASE/config" \
  XDG_CACHE_HOME="$SYMLINK_CASE/cache" \
  TMPDIR="$SYMLINK_CASE/tmp" \
  CODEX_ENV_CHEZMOI_BIN="$ROOT/tests/fixtures/bin/chezmoi" \
  "$TRANSACTION_APPLY" --plan "$SYMLINK_PLAN" \
  --profile "$ROOT/tests/fixtures/enabled-profile.json" \
  --approve "$SYMLINK_DIGEST" >/dev/null 2>&1; then
  fail "apply accepted a symbolic-link target"
fi
[ -L "$SYMLINK_CASE/home/.codex/agents/default.toml" ] ||
  fail "symbolic-link target identity changed"
grep -q '^outside-sentinel$' "$SYMLINK_CASE/outside.txt" ||
  fail "symbolic-link denial changed the outside file"
pass "symbolic-link targets fail closed without following the link"

ADOPT_CASE="$TEST_TMP/v02-adopt"
mkdir -p \
  "$ADOPT_CASE/home/.codex/agents" \
  "$ADOPT_CASE/state" \
  "$ADOPT_CASE/config" \
  "$ADOPT_CASE/cache" \
  "$ADOPT_CASE/tmp"
printf 'original-user-content\n' >"$ADOPT_CASE/home/.codex/agents/default.toml"
chmod 640 "$ADOPT_CASE/home/.codex/agents/default.toml"
ADOPT_PLAN="$ADOPT_CASE/plan.json"
HOME="$ADOPT_CASE/home" \
  XDG_STATE_HOME="$ADOPT_CASE/state" \
  XDG_CONFIG_HOME="$ADOPT_CASE/config" \
  XDG_CACHE_HOME="$ADOPT_CASE/cache" \
  TMPDIR="$ADOPT_CASE/tmp" \
  CODEX_ENV_CHEZMOI_BIN="$ROOT/tests/fixtures/bin/chezmoi" \
  "$TRANSACTION_PLAN" --json --for-apply \
  --profile "$ROOT/tests/fixtures/enabled-profile.json" \
  --adopt default-agent >"$ADOPT_PLAN"
ADOPT_DIGEST=$(jq -r '.plan_digest' "$ADOPT_PLAN")
jq -e '
  .mutations.allowed == true and
  any(.resources[];
    .id == "default-agent" and
    .action == "adopt" and
    .write_allowed == true
  )
' "$ADOPT_PLAN" >/dev/null ||
  fail "explicit adoption did not produce a writable plan"
HOME="$ADOPT_CASE/home" \
  XDG_STATE_HOME="$ADOPT_CASE/state" \
  XDG_CONFIG_HOME="$ADOPT_CASE/config" \
  XDG_CACHE_HOME="$ADOPT_CASE/cache" \
  TMPDIR="$ADOPT_CASE/tmp" \
  CODEX_ENV_CHEZMOI_BIN="$ROOT/tests/fixtures/bin/chezmoi" \
  CODEX_ENV_DOCTOR_BIN=/usr/bin/true \
  "$TRANSACTION_APPLY" --plan "$ADOPT_PLAN" \
  --profile "$ROOT/tests/fixtures/enabled-profile.json" \
  --approve "$ADOPT_DIGEST" >/dev/null
ADOPT_STATE="$ADOPT_CASE/state/codex-environment"
ADOPT_RUN_ID=$(jq -r '.run_id' "$ADOPT_STATE/last-success.json")
grep -q '^original-user-content$' \
  "$ADOPT_STATE/backups/$ADOPT_RUN_ID/files/default-agent" ||
  fail "adoption did not preserve original content"
jq -e '
  .resources[0].pre_exists == true and
  .resources[0].pre_mode == "640" and
  .resources[0].backup_file == "files/default-agent"
' "$ADOPT_STATE/backups/$ADOPT_RUN_ID/manifest.json" >/dev/null ||
  fail "adoption backup metadata is incomplete"
jq -e '
  any(.portable_policy.targets[];
    .id == "default-agent" and
    .path == "~/.codex/agents/default.toml" and
    .source == "xdg-config:codex-environment/sources/default-agent.toml" and
    .ownership == "managed" and
    .materializer == "raw-copy" and
    .management_strategy == "replace-after-adoption"
  )
' "$ROOT/manifests/environment.json" >/dev/null ||
  fail "rollback compatibility test is not using the public raw-copy target"
HOME="$ADOPT_CASE/home" \
  XDG_STATE_HOME="$ADOPT_CASE/state" \
  XDG_CONFIG_HOME="$ADOPT_CASE/config" \
  XDG_CACHE_HOME="$ADOPT_CASE/cache" \
  TMPDIR="$ADOPT_CASE/tmp" \
  "$ROOT/scripts/rollback" --run "$ADOPT_RUN_ID" \
  --approve "$ADOPT_DIGEST" >/dev/null
grep -q '^original-user-content$' \
  "$ADOPT_CASE/home/.codex/agents/default.toml" ||
  fail "rollback did not restore adopted content"
[ "$(file_mode "$ADOPT_CASE/home/.codex/agents/default.toml")" = 640 ] ||
  fail "rollback did not restore the original file mode"
jq -e '.status == "rolled_back"' \
  "$ADOPT_STATE/runs/$ADOPT_RUN_ID/state.json" >/dev/null ||
  fail "manual rollback state was not recorded"
[ ! -e "$ADOPT_STATE/last-success.json" ] ||
  fail "manual rollback left a stale last-success pointer"
pass "historical managed runs remain backed up and reversible after materializer changes"

RETRY_CASE="$TEST_TMP/v02-rollback-retry"
RETRY_RUN_ID=20260730T000000Z-1-aaaaaaaaaaaa
RETRY_STATE="$RETRY_CASE/state/codex-environment"
RETRY_BACKUP="$RETRY_STATE/backups/$RETRY_RUN_ID"
mkdir -p \
  "$RETRY_CASE/home/.codex" \
  "$RETRY_BACKUP/files" \
  "$RETRY_CASE/tmp"
printf 'retry-original-a\n' >"$RETRY_CASE/home/.codex/retry-a"
printf 'retry-original-a\n' >"$RETRY_BACKUP/files/retry-a"
printf 'retry-applied-a\n' >"$RETRY_CASE/applied-a.expected"
printf 'retry-applied-b\n' >"$RETRY_CASE/home/.codex/retry-b"
printf 'retry-original-b\n' >"$RETRY_BACKUP/files/retry-b"
chmod 640 "$RETRY_CASE/home/.codex/retry-a"
chmod 600 "$RETRY_CASE/home/.codex/retry-b"
RETRY_PRE_A="sha256:$(digest_file "$RETRY_BACKUP/files/retry-a")"
RETRY_PRE_B="sha256:$(digest_file "$RETRY_BACKUP/files/retry-b")"
RETRY_APPLIED_A="sha256:$(digest_file "$RETRY_CASE/applied-a.expected")"
RETRY_APPLIED_B="sha256:$(digest_file "$RETRY_CASE/home/.codex/retry-b")"
RETRY_BASE="$RETRY_CASE/manifest.base.json"
RETRY_CANONICAL="$RETRY_CASE/manifest.canonical.json"
RETRY_MANIFEST="$RETRY_BACKUP/manifest.json"
jq -n \
  --arg run_id "$RETRY_RUN_ID" \
  --arg pre_a "$RETRY_PRE_A" \
  --arg pre_b "$RETRY_PRE_B" \
  --arg applied_a "$RETRY_APPLIED_A" \
  --arg applied_b "$RETRY_APPLIED_B" '
    {
      "$schema": "../../../schemas/backup-manifest.schema.json",
      schema_version: 1,
      run_id: $run_id,
      plan_digest: ("sha256:" + ("a" * 64)),
      created_at: "2026-07-30T00:00:00Z",
      resources: [
        {
          id: "retry-a",
          path: "~/.codex/retry-a",
          ownership: "managed",
          pre_exists: true,
          pre_digest: $pre_a,
          pre_mode: "640",
          backup_file: "files/retry-a",
          applied_digest: $applied_a
        },
        {
          id: "retry-b",
          path: "~/.codex/retry-b",
          ownership: "managed",
          pre_exists: true,
          pre_digest: $pre_b,
          pre_mode: "600",
          backup_file: "files/retry-b",
          applied_digest: $applied_b
        }
      ]
    }
  ' >"$RETRY_BASE"
jq -cS 'del(.manifest_digest)' "$RETRY_BASE" >"$RETRY_CANONICAL"
RETRY_MANIFEST_DIGEST="sha256:$(digest_file "$RETRY_CANONICAL")"
jq --arg digest "$RETRY_MANIFEST_DIGEST" \
  '. + {manifest_digest: $digest}' \
  "$RETRY_BASE" >"$RETRY_MANIFEST"
HOME="$RETRY_CASE/home" \
  XDG_STATE_HOME="$RETRY_CASE/state" \
  TMPDIR="$RETRY_CASE/tmp" \
  CODEX_ENV_SCRIPT_DIR="$ROOT/scripts" \
  sh -c '
    . "$1/lib/common.sh"
    . "$1/lib/transaction.sh"
    codex_env_restore_manifest "$2" true
  ' sh "$ROOT/scripts" "$RETRY_MANIFEST"
grep -q '^retry-original-a$' "$RETRY_CASE/home/.codex/retry-a" ||
  fail "retryable rollback changed an already restored resource"
grep -q '^retry-original-b$' "$RETRY_CASE/home/.codex/retry-b" ||
  fail "retryable rollback did not restore the remaining resource"
[ "$(file_mode "$RETRY_CASE/home/.codex/retry-a")" = 640 ] &&
  [ "$(file_mode "$RETRY_CASE/home/.codex/retry-b")" = 600 ] ||
  fail "retryable rollback did not preserve pre-apply modes"
pass "rollback is idempotent across a partially restored resource set"

DRIFT_CASE="$TEST_TMP/v02-rollback-drift"
mkdir -p \
  "$DRIFT_CASE/home" \
  "$DRIFT_CASE/state" \
  "$DRIFT_CASE/config" \
  "$DRIFT_CASE/cache" \
  "$DRIFT_CASE/tmp"
DRIFT_PLAN="$DRIFT_CASE/plan.json"
HOME="$DRIFT_CASE/home" \
  XDG_STATE_HOME="$DRIFT_CASE/state" \
  XDG_CONFIG_HOME="$DRIFT_CASE/config" \
  XDG_CACHE_HOME="$DRIFT_CASE/cache" \
  TMPDIR="$DRIFT_CASE/tmp" \
  CODEX_ENV_CHEZMOI_BIN="$ROOT/tests/fixtures/bin/chezmoi" \
  "$TRANSACTION_PLAN" --json --for-apply \
  --profile "$ROOT/tests/fixtures/enabled-profile.json" >"$DRIFT_PLAN"
DRIFT_DIGEST=$(jq -r '.plan_digest' "$DRIFT_PLAN")
HOME="$DRIFT_CASE/home" \
  XDG_STATE_HOME="$DRIFT_CASE/state" \
  XDG_CONFIG_HOME="$DRIFT_CASE/config" \
  XDG_CACHE_HOME="$DRIFT_CASE/cache" \
  TMPDIR="$DRIFT_CASE/tmp" \
  CODEX_ENV_CHEZMOI_BIN="$ROOT/tests/fixtures/bin/chezmoi" \
  CODEX_ENV_DOCTOR_BIN=/usr/bin/true \
  "$TRANSACTION_APPLY" --plan "$DRIFT_PLAN" \
  --profile "$ROOT/tests/fixtures/enabled-profile.json" \
  --approve "$DRIFT_DIGEST" >/dev/null
DRIFT_STATE="$DRIFT_CASE/state/codex-environment"
DRIFT_RUN_ID=$(jq -r '.run_id' "$DRIFT_STATE/last-success.json")
printf 'user-edited-after-apply\n' \
  >"$DRIFT_CASE/home/.codex/agents/default.toml"
if HOME="$DRIFT_CASE/home" \
  XDG_STATE_HOME="$DRIFT_CASE/state" \
  XDG_CONFIG_HOME="$DRIFT_CASE/config" \
  XDG_CACHE_HOME="$DRIFT_CASE/cache" \
  TMPDIR="$DRIFT_CASE/tmp" \
  "$TRANSACTION_ROLLBACK" --run "$DRIFT_RUN_ID" \
  --approve "$DRIFT_DIGEST" >/dev/null 2>&1; then
  fail "rollback overwrote a drifted target"
fi
grep -q '^user-edited-after-apply$' \
  "$DRIFT_CASE/home/.codex/agents/default.toml" ||
  fail "rollback drift denial changed user content"
jq -e '.status == "rollback_failed"' \
  "$DRIFT_STATE/runs/$DRIFT_RUN_ID/state.json" >/dev/null ||
  fail "rollback drift failure was not recorded"
cp "$SUCCESS_TARGET" "$DRIFT_CASE/home/.codex/agents/default.toml"
HOME="$DRIFT_CASE/home" \
  XDG_STATE_HOME="$DRIFT_CASE/state" \
  XDG_CONFIG_HOME="$DRIFT_CASE/config" \
  XDG_CACHE_HOME="$DRIFT_CASE/cache" \
  TMPDIR="$DRIFT_CASE/tmp" \
  "$TRANSACTION_ROLLBACK" --run "$DRIFT_RUN_ID" \
  --approve "$DRIFT_DIGEST" >/dev/null
[ ! -e "$DRIFT_CASE/home/.codex/agents/default.toml" ] ||
  fail "retryable rollback did not restore the pre-apply missing state"
jq -e '.status == "rolled_back"' \
  "$DRIFT_STATE/runs/$DRIFT_RUN_ID/state.json" >/dev/null ||
  fail "retryable rollback did not complete"
pass "manual rollback fails closed after drift and remains safely retryable"

AUTO_CASE="$TEST_TMP/v02-auto-rollback"
mkdir -p \
  "$AUTO_CASE/home/.codex/agents" \
  "$AUTO_CASE/state" \
  "$AUTO_CASE/config" \
  "$AUTO_CASE/cache" \
  "$AUTO_CASE/tmp"
printf 'auto-rollback-original\n' \
  >"$AUTO_CASE/home/.codex/agents/default.toml"
AUTO_PLAN="$AUTO_CASE/plan.json"
HOME="$AUTO_CASE/home" \
  XDG_STATE_HOME="$AUTO_CASE/state" \
  XDG_CONFIG_HOME="$AUTO_CASE/config" \
  XDG_CACHE_HOME="$AUTO_CASE/cache" \
  TMPDIR="$AUTO_CASE/tmp" \
  CODEX_ENV_CHEZMOI_BIN="$ROOT/tests/fixtures/bin/chezmoi" \
  "$TRANSACTION_PLAN" --json --for-apply \
  --profile "$ROOT/tests/fixtures/enabled-profile.json" \
  --adopt default-agent >"$AUTO_PLAN"
AUTO_DIGEST=$(jq -r '.plan_digest' "$AUTO_PLAN")
if HOME="$AUTO_CASE/home" \
  XDG_STATE_HOME="$AUTO_CASE/state" \
  XDG_CONFIG_HOME="$AUTO_CASE/config" \
  XDG_CACHE_HOME="$AUTO_CASE/cache" \
  TMPDIR="$AUTO_CASE/tmp" \
  CODEX_ENV_CHEZMOI_BIN="$ROOT/tests/fixtures/bin/chezmoi" \
  CODEX_ENV_DOCTOR_BIN=/usr/bin/false \
  "$TRANSACTION_APPLY" --plan "$AUTO_PLAN" \
  --profile "$ROOT/tests/fixtures/enabled-profile.json" \
  --approve "$AUTO_DIGEST" >/dev/null 2>&1; then
  fail "apply reported success after post-apply doctor failure"
fi
grep -q '^auto-rollback-original$' \
  "$AUTO_CASE/home/.codex/agents/default.toml" ||
  fail "automatic rollback did not restore original content"
AUTO_STATE="$AUTO_CASE/state/codex-environment"
set -- "$AUTO_STATE"/runs/*/state.json
AUTO_RUN_STATE=$1
jq -e '.status == "rolled_back"' "$AUTO_RUN_STATE" >/dev/null ||
  fail "automatic rollback state was not recorded"
[ ! -e "$AUTO_STATE/last-success.json" ] ||
  fail "failed apply recorded last-success"
[ ! -d "$AUTO_STATE/lock" ] ||
  fail "failed apply leaked its lock"
pass "post-apply verification failure triggers scoped automatic rollback"

V10_CASE="$TEST_TMP/v10-compatibility"
mkdir -p \
  "$V10_CASE/home" \
  "$V10_CASE/state" \
  "$V10_CASE/config" \
  "$V10_CASE/cache" \
  "$V10_CASE/tmp"
V10_BEFORE=$(find "$V10_CASE/state" -mindepth 1 -print | wc -l | tr -d ' ')
V10_MIGRATION=$(
  HOME="$V10_CASE/home" \
    XDG_STATE_HOME="$V10_CASE/state" \
    XDG_CONFIG_HOME="$V10_CASE/config" \
    XDG_CACHE_HOME="$V10_CASE/cache" \
    TMPDIR="$V10_CASE/tmp" \
    "$ROOT/scripts/codex-environment" migrate --check --json
)
printf '%s\n' "$V10_MIGRATION" | jq -e '
  .mode == "read-only" and
  .condition == "Ready" and
  .action == "none" and
  .state.exists == false and
  .state.created == false and
  .target_schema == 1
' >/dev/null || fail "empty-state migration check is invalid"
V10_UPDATE=$(
  HOME="$V10_CASE/home" \
    XDG_STATE_HOME="$V10_CASE/state" \
    XDG_CONFIG_HOME="$V10_CASE/config" \
    XDG_CACHE_HOME="$V10_CASE/cache" \
    TMPDIR="$V10_CASE/tmp" \
    "$ROOT/scripts/codex-environment" update --check --json
)
printf '%s\n' "$V10_UPDATE" | jq -e '
  .mode == "read-only" and
  .current.version == "1.5.0" and
  .candidate.version == "1.5.0" and
  .condition == "Ready" and
  .action == "none" and
  .state.compatible == true and
  .state.created == false and
  (.input_digest | test("^sha256:[0-9a-f]{64}$")) and
  (.report_digest | test("^sha256:[0-9a-f]{64}$"))
' >/dev/null || fail "self update check is invalid"
V10_UPDATE_AGAIN=$(
  HOME="$V10_CASE/home" \
    XDG_STATE_HOME="$V10_CASE/state" \
    XDG_CONFIG_HOME="$V10_CASE/config" \
    XDG_CACHE_HOME="$V10_CASE/cache" \
    TMPDIR="$V10_CASE/tmp" \
    "$ROOT/scripts/update" --check --json
)
[ "$V10_UPDATE" = "$V10_UPDATE_AGAIN" ] ||
  fail "unchanged compatibility inputs produced a different report"
printf '%s\n' "$V10_UPDATE" | grep -E '/Users/|/Volumes/' >/dev/null 2>&1 &&
  fail "update report leaked an absolute machine path"
V10_AFTER=$(find "$V10_CASE/state" -mindepth 1 -print | wc -l | tr -d ' ')
[ "$V10_BEFORE" = "$V10_AFTER" ] ||
  fail "compatibility checks created local state"
pass "update and migration checks are deterministic and read-only"

CANDIDATE="$V10_CASE/candidate"
mkdir -p \
  "$CANDIDATE/manifests" \
  "$CANDIDATE/migrations" \
  "$CANDIDATE/profiles" \
  "$CANDIDATE/schemas" \
  "$CANDIDATE/scripts/lib" \
  "$CANDIDATE/chezmoi/dot_codex" \
  "$CANDIDATE/templates"
cp "$ROOT/VERSION" "$CANDIDATE/VERSION"
cp "$ROOT/Brewfile" "$CANDIDATE/Brewfile"
cp "$ROOT/manifests/environment.json" \
  "$CANDIDATE/manifests/environment.json"
cp "$ROOT/manifests/compatibility.json" \
  "$CANDIDATE/manifests/compatibility.json"
cp "$ROOT/manifests/research.json" \
  "$CANDIDATE/manifests/research.json"
cp "$ROOT/manifests/advisor.json" \
  "$CANDIDATE/manifests/advisor.json"
cp "$ROOT/manifests/advisor-runtime.json" \
  "$CANDIDATE/manifests/advisor-runtime.json"
cp "$ROOT/manifests/skills.json" \
  "$CANDIDATE/manifests/skills.json"
cp "$ROOT/migrations/registry.json" \
  "$CANDIDATE/migrations/registry.json"
cp "$ROOT/profiles/default.json" \
  "$CANDIDATE/profiles/default.json"
cp "$ROOT/chezmoi/.chezmoidata.json" \
  "$CANDIDATE/chezmoi/.chezmoidata.json"
cp "$ROOT/chezmoi/.chezmoiignore" \
  "$CANDIDATE/chezmoi/.chezmoiignore"
cp "$ROOT/chezmoi/dot_codex/AGENTS.md.tmpl" \
  "$CANDIDATE/chezmoi/dot_codex/AGENTS.md.tmpl"
cp "$ROOT/templates/deep-research-request.md" \
  "$CANDIDATE/templates/deep-research-request.md"
cp "$ROOT/templates/advisory-request.md" \
  "$CANDIDATE/templates/advisory-request.md"
cp "$ROOT/scripts/plan" "$CANDIDATE/scripts/plan"
cp "$ROOT/scripts/codex-environment" "$CANDIDATE/scripts/codex-environment"
cp "$ROOT/scripts/advisor-runtime" "$CANDIDATE/scripts/advisor-runtime"
for candidate_script in \
  bootstrap \
  inventory \
  apply \
  rollback \
  update \
  migrate-state \
  doctor \
  skill-audit \
  release-check; do
  cp "$ROOT/scripts/$candidate_script" \
    "$CANDIDATE/scripts/$candidate_script"
done
cp "$ROOT/scripts/lib/common.sh" \
  "$CANDIDATE/scripts/lib/common.sh"
cp "$ROOT/scripts/lib/managed-section.sh" \
  "$CANDIDATE/scripts/lib/managed-section.sh"
cp "$ROOT/scripts/lib/transaction.sh" \
  "$CANDIDATE/scripts/lib/transaction.sh"
for candidate_schema in \
  environment-contract.schema.json \
  skill-manifest.schema.json \
  profile.schema.json \
  plan.schema.json \
  inventory.schema.json \
  backup-manifest.schema.json \
  run-state.schema.json \
  last-success.schema.json \
  compatibility.schema.json \
  research-contract.schema.json \
  advisor-contract.schema.json \
  advisor-runtime.schema.json \
  advisor-request-state.schema.json \
  migration-registry.schema.json \
  update-report.schema.json \
  migration-report.schema.json \
  state-metadata.schema.json \
  managed-section-ownership.schema.json; do
  cp "$ROOT/schemas/$candidate_schema" \
    "$CANDIDATE/schemas/$candidate_schema"
done
jq '.mode = "enforce"' \
  "$CANDIDATE/manifests/skills.json" \
  >"$CANDIDATE/manifests/skills.changed.json"
mv "$CANDIDATE/manifests/skills.changed.json" \
  "$CANDIDATE/manifests/skills.json"
if HOME="$V10_CASE/home" \
  XDG_STATE_HOME="$V10_CASE/state" \
  XDG_CONFIG_HOME="$V10_CASE/config" \
  XDG_CACHE_HOME="$V10_CASE/cache" \
  TMPDIR="$V10_CASE/tmp" \
  "$ROOT/scripts/update" --check --candidate "$CANDIDATE" --json \
  >"$V10_CASE/same-version-drift.json" 2>/dev/null; then
  fail "update accepted different release inputs under the current version"
fi
jq -e '
  .current.version == "1.5.0" and
  .candidate.version == "1.5.0" and
  .condition == "Blocked" and
  .action == "blocked" and
  .explanation.risk == "high"
' "$V10_CASE/same-version-drift.json" >/dev/null ||
  fail "same-version drift was not reported as an immutable release conflict"
cp "$ROOT/manifests/skills.json" \
  "$CANDIDATE/manifests/skills.json"
pass "same-version release input drift fails closed"

printf '1.6.0\n' >"$CANDIDATE/VERSION"
jq '.contract_version = "1.6.0"' \
  "$CANDIDATE/manifests/environment.json" \
  >"$CANDIDATE/manifests/environment.next.json"
mv "$CANDIDATE/manifests/environment.next.json" \
  "$CANDIDATE/manifests/environment.json"
jq '
  .tool_version = "1.6.0" |
  .contract_version = "1.6.0"
' "$CANDIDATE/manifests/compatibility.json" \
  >"$CANDIDATE/manifests/compatibility.next.json"
mv "$CANDIDATE/manifests/compatibility.next.json" \
  "$CANDIDATE/manifests/compatibility.json"
jq '.contract_version = "1.6.0"' \
  "$CANDIDATE/manifests/research.json" \
  >"$CANDIDATE/manifests/research.next.json"
mv "$CANDIDATE/manifests/research.next.json" \
  "$CANDIDATE/manifests/research.json"
jq '.contract_version = "1.6.0"' \
  "$CANDIDATE/manifests/advisor.json" \
  >"$CANDIDATE/manifests/advisor.next.json"
mv "$CANDIDATE/manifests/advisor.next.json" \
  "$CANDIDATE/manifests/advisor.json"
jq '.contract_version = "1.6.0"' \
  "$CANDIDATE/manifests/advisor-runtime.json" \
  >"$CANDIDATE/manifests/advisor-runtime.next.json"
mv "$CANDIDATE/manifests/advisor-runtime.next.json" \
  "$CANDIDATE/manifests/advisor-runtime.json"
CANDIDATE_UPDATE=$(
  HOME="$V10_CASE/home" \
    XDG_STATE_HOME="$V10_CASE/state" \
    XDG_CONFIG_HOME="$V10_CASE/config" \
    XDG_CACHE_HOME="$V10_CASE/cache" \
    TMPDIR="$V10_CASE/tmp" \
    "$ROOT/scripts/update" --check --candidate "$CANDIDATE" --json
)
printf '%s\n' "$CANDIDATE_UPDATE" | jq -e '
  .current.version == "1.5.0" and
  .candidate.version == "1.6.0" and
  .condition == "Ready" and
  .action == "upgrade" and
  .state.compatible == true
' >/dev/null || fail "newer compatible candidate was not identified"
printf '%s\n' "$CANDIDATE_UPDATE" | grep -F "$CANDIDATE" >/dev/null 2>&1 &&
  fail "candidate update report leaked its local source path"
pass "explicit newer local candidate is reported without self-updating"

jq '.runtime.transport_included = true' \
  "$CANDIDATE/manifests/advisor-runtime.json" \
  >"$CANDIDATE/manifests/advisor-runtime.invalid.json"
mv "$CANDIDATE/manifests/advisor-runtime.invalid.json" \
  "$CANDIDATE/manifests/advisor-runtime.json"
if HOME="$V10_CASE/home" \
  XDG_STATE_HOME="$V10_CASE/state" \
  XDG_CONFIG_HOME="$V10_CASE/config" \
  XDG_CACHE_HOME="$V10_CASE/cache" \
  TMPDIR="$V10_CASE/tmp" \
  "$ROOT/scripts/update" --check --candidate "$CANDIDATE" --json \
  >/dev/null 2>&1; then
  fail "update accepted an advisor runtime with embedded provider transport"
fi
jq '.runtime.transport_included = false' \
  "$CANDIDATE/manifests/advisor-runtime.json" \
  >"$CANDIDATE/manifests/advisor-runtime.next.json"
mv "$CANDIDATE/manifests/advisor-runtime.next.json" \
  "$CANDIDATE/manifests/advisor-runtime.json"
pass "candidate release validation keeps provider transport outside the runtime"

mv "$CANDIDATE/scripts/advisor-runtime" \
  "$CANDIDATE/scripts/advisor-runtime.missing"
if HOME="$V10_CASE/home" \
  XDG_STATE_HOME="$V10_CASE/state" \
  XDG_CONFIG_HOME="$V10_CASE/config" \
  XDG_CACHE_HOME="$V10_CASE/cache" \
  TMPDIR="$V10_CASE/tmp" \
  "$ROOT/scripts/update" --check --candidate "$CANDIDATE" --json \
  >/dev/null 2>&1; then
  fail "update accepted a candidate without its advisor runtime command"
fi
mv "$CANDIDATE/scripts/advisor-runtime.missing" \
  "$CANDIDATE/scripts/advisor-runtime"
pass "candidate release validation binds the advisor runtime command"

mv "$CANDIDATE/scripts/apply" "$CANDIDATE/scripts/apply.missing"
if HOME="$V10_CASE/home" \
  XDG_STATE_HOME="$V10_CASE/state" \
  XDG_CONFIG_HOME="$V10_CASE/config" \
  XDG_CACHE_HOME="$V10_CASE/cache" \
  TMPDIR="$V10_CASE/tmp" \
  "$ROOT/scripts/update" --check --candidate "$CANDIDATE" --json \
  >/dev/null 2>&1; then
  fail "update accepted a candidate without its core apply command"
fi
mv "$CANDIDATE/scripts/apply.missing" "$CANDIDATE/scripts/apply"
pass "candidate release validation binds core dispatcher commands"

mv "$CANDIDATE/scripts/lib/managed-section.sh" \
  "$CANDIDATE/scripts/lib/managed-section.missing"
if HOME="$V10_CASE/home" \
  XDG_STATE_HOME="$V10_CASE/state" \
  XDG_CONFIG_HOME="$V10_CASE/config" \
  XDG_CACHE_HOME="$V10_CASE/cache" \
  TMPDIR="$V10_CASE/tmp" \
  "$ROOT/scripts/update" --check --candidate "$CANDIDATE" --json \
  >/dev/null 2>&1; then
  fail "update accepted a candidate without its managed-section driver"
fi
mv "$CANDIDATE/scripts/lib/managed-section.missing" \
  "$CANDIDATE/scripts/lib/managed-section.sh"
pass "candidate release validation binds the managed-section driver"

jq '.runtime.core_required = true' \
  "$CANDIDATE/manifests/advisor.json" \
  >"$CANDIDATE/manifests/advisor.invalid.json"
mv "$CANDIDATE/manifests/advisor.invalid.json" \
  "$CANDIDATE/manifests/advisor.json"
if HOME="$V10_CASE/home" \
  XDG_STATE_HOME="$V10_CASE/state" \
  XDG_CONFIG_HOME="$V10_CASE/config" \
  XDG_CACHE_HOME="$V10_CASE/cache" \
  TMPDIR="$V10_CASE/tmp" \
  "$ROOT/scripts/update" --check --candidate "$CANDIDATE" --json \
  >/dev/null 2>&1; then
  fail "update accepted a candidate that requires an external advisor"
fi
pass "candidate release validation rejects a required advisor dependency"

jq '
  .runtime.core_required = false |
  .runtime.credential_source = "environment"
' "$CANDIDATE/manifests/advisor.json" \
  >"$CANDIDATE/manifests/advisor.invalid.json"
mv "$CANDIDATE/manifests/advisor.invalid.json" \
  "$CANDIDATE/manifests/advisor.json"
if HOME="$V10_CASE/home" \
  XDG_STATE_HOME="$V10_CASE/state" \
  XDG_CONFIG_HOME="$V10_CASE/config" \
  XDG_CACHE_HOME="$V10_CASE/cache" \
  TMPDIR="$V10_CASE/tmp" \
  "$ROOT/scripts/update" --check --candidate "$CANDIDATE" --json \
  >/dev/null 2>&1; then
  fail "update accepted an undeclared advisor credential field"
fi
pass "candidate release validation rejects undeclared advisor fields"

jq 'del(.runtime.credential_source)' \
  "$CANDIDATE/manifests/advisor.json" \
  >"$CANDIDATE/manifests/advisor.next.json"
mv "$CANDIDATE/manifests/advisor.next.json" \
  "$CANDIDATE/manifests/advisor.json"
mv "$CANDIDATE/templates/advisory-request.md" \
  "$CANDIDATE/templates/advisory-request.missing"
if HOME="$V10_CASE/home" \
  XDG_STATE_HOME="$V10_CASE/state" \
  XDG_CONFIG_HOME="$V10_CASE/config" \
  XDG_CACHE_HOME="$V10_CASE/cache" \
  TMPDIR="$V10_CASE/tmp" \
  "$ROOT/scripts/update" --check --candidate "$CANDIDATE" --json \
  >/dev/null 2>&1; then
  fail "update accepted a candidate without its declared advisor template"
fi
mv "$CANDIDATE/templates/advisory-request.missing" \
  "$CANDIDATE/templates/advisory-request.md"
pass "candidate release validation binds the declared advisor template"

jq '.runtime.core_required = true' \
  "$CANDIDATE/manifests/research.json" \
  >"$CANDIDATE/manifests/research.invalid.json"
mv "$CANDIDATE/manifests/research.invalid.json" \
  "$CANDIDATE/manifests/research.json"
if HOME="$V10_CASE/home" \
  XDG_STATE_HOME="$V10_CASE/state" \
  XDG_CONFIG_HOME="$V10_CASE/config" \
  XDG_CACHE_HOME="$V10_CASE/cache" \
  TMPDIR="$V10_CASE/tmp" \
  "$ROOT/scripts/update" --check --candidate "$CANDIDATE" --json \
  >/dev/null 2>&1; then
  fail "update accepted a candidate that requires external research"
fi
pass "candidate release validation rejects a required research dependency"

jq '
  .runtime.core_required = false |
  .runtime.credential_source = "environment"
' "$CANDIDATE/manifests/research.json" \
  >"$CANDIDATE/manifests/research.invalid.json"
mv "$CANDIDATE/manifests/research.invalid.json" \
  "$CANDIDATE/manifests/research.json"
if HOME="$V10_CASE/home" \
  XDG_STATE_HOME="$V10_CASE/state" \
  XDG_CONFIG_HOME="$V10_CASE/config" \
  XDG_CACHE_HOME="$V10_CASE/cache" \
  TMPDIR="$V10_CASE/tmp" \
  "$ROOT/scripts/update" --check --candidate "$CANDIDATE" --json \
  >/dev/null 2>&1; then
  fail "update accepted an undeclared research credential field"
fi
pass "candidate release validation rejects undeclared research fields"

jq 'del(.runtime.credential_source)' \
  "$CANDIDATE/manifests/research.json" \
  >"$CANDIDATE/manifests/research.next.json"
mv "$CANDIDATE/manifests/research.next.json" \
  "$CANDIDATE/manifests/research.json"
mv "$CANDIDATE/templates/deep-research-request.md" \
  "$CANDIDATE/templates/deep-research-request.missing"
if HOME="$V10_CASE/home" \
  XDG_STATE_HOME="$V10_CASE/state" \
  XDG_CONFIG_HOME="$V10_CASE/config" \
  XDG_CACHE_HOME="$V10_CASE/cache" \
  TMPDIR="$V10_CASE/tmp" \
  "$ROOT/scripts/update" --check --candidate "$CANDIDATE" --json \
  >/dev/null 2>&1; then
  fail "update accepted a candidate without its declared research template"
fi
pass "candidate release validation binds the declared research template"

METADATA_MIGRATION=$(
  HOME="$SUCCESS_CASE/home" \
    XDG_STATE_HOME="$SUCCESS_CASE/state" \
    XDG_CONFIG_HOME="$SUCCESS_CASE/config" \
    XDG_CACHE_HOME="$SUCCESS_CASE/cache" \
    TMPDIR="$SUCCESS_CASE/tmp" \
    "$ROOT/scripts/migrate-state" --check --json
)
printf '%s\n' "$METADATA_MIGRATION" | jq -e '
  .condition == "Ready" and
  .action == "none" and
  .state.exists == true and
  .state.observed_schema == 1 and
  .state.source == "metadata"
' >/dev/null || fail "state metadata compatibility was not recognized"
pass "state schema metadata is recognized without migration churn"

UNKNOWN_CASE="$TEST_TMP/v10-unknown-state"
mkdir -p \
  "$UNKNOWN_CASE/home" \
  "$UNKNOWN_CASE/state/codex-environment" \
  "$UNKNOWN_CASE/config" \
  "$UNKNOWN_CASE/cache" \
  "$UNKNOWN_CASE/tmp"
jq -n '
  {
    "$schema": "../schemas/state-metadata.schema.json",
    schema_version: 1,
    state_schema_version: 99,
    created_by_version: "99.0.0",
    updated_at: "2099-01-01T00:00:00Z"
  }
' >"$UNKNOWN_CASE/state/codex-environment/state-metadata.json"
UNKNOWN_BEFORE=$(
  digest_file "$UNKNOWN_CASE/state/codex-environment/state-metadata.json"
)
UNKNOWN_MIGRATION="$UNKNOWN_CASE/migration.json"
if HOME="$UNKNOWN_CASE/home" \
  XDG_STATE_HOME="$UNKNOWN_CASE/state" \
  XDG_CONFIG_HOME="$UNKNOWN_CASE/config" \
  XDG_CACHE_HOME="$UNKNOWN_CASE/cache" \
  TMPDIR="$UNKNOWN_CASE/tmp" \
  "$ROOT/scripts/migrate-state" --check --json >"$UNKNOWN_MIGRATION"; then
  fail "migration check accepted a newer unknown state schema"
fi
jq -e '
  .condition == "Blocked" and
  .action == "blocked" and
  .state.observed_schema == 99
' "$UNKNOWN_MIGRATION" >/dev/null ||
  fail "unknown state schema did not produce a structured blocker"
UNKNOWN_UPDATE="$UNKNOWN_CASE/update.json"
if HOME="$UNKNOWN_CASE/home" \
  XDG_STATE_HOME="$UNKNOWN_CASE/state" \
  XDG_CONFIG_HOME="$UNKNOWN_CASE/config" \
  XDG_CACHE_HOME="$UNKNOWN_CASE/cache" \
  TMPDIR="$UNKNOWN_CASE/tmp" \
  "$ROOT/scripts/update" --check --json >"$UNKNOWN_UPDATE"; then
  fail "update check accepted an unsupported local state schema"
fi
jq -e '
  .condition == "Blocked" and
  .action == "blocked" and
  .state.observed_schema == 99 and
  .state.compatible == false
' "$UNKNOWN_UPDATE" >/dev/null ||
  fail "update check did not propagate the state blocker"
UNKNOWN_AFTER=$(
  digest_file "$UNKNOWN_CASE/state/codex-environment/state-metadata.json"
)
[ "$UNKNOWN_BEFORE" = "$UNKNOWN_AFTER" ] ||
  fail "compatibility denial modified unknown state metadata"
pass "unknown state schema blocks migration and update without mutation"

RELEASE_OUTPUT="$TEST_TMP/release-should-not-exist"
if "$ROOT/scripts/release-check" \
  --tag v0.0.0 --output "$RELEASE_OUTPUT" >/dev/null 2>&1; then
  fail "release check accepted an unverified tag"
fi
[ ! -e "$RELEASE_OUTPUT" ] ||
  fail "failed release check created output assets"
pass "release packaging fails closed before an immutable tagged Git tree exists"

printf 'All tests passed.\n'
