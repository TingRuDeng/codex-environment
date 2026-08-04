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

resource_admission_fixture() {
  fixture_memory=$1
  fixture_load=$2
  fixture_cpu=$3
  fixture_swap=$4
  fixture_processes=$5
  CODEX_ENV_ADMISSION_TEST_MODE=1 \
    CODEX_ENV_ADMISSION_TEST_MEMORY_FREE_PERCENT="$fixture_memory" \
    CODEX_ENV_ADMISSION_TEST_LOAD_1="$fixture_load" \
    CODEX_ENV_ADMISSION_TEST_CPU_COUNT="$fixture_cpu" \
    CODEX_ENV_ADMISSION_TEST_SWAP_TO_PHYSICAL_PERCENT="$fixture_swap" \
    CODEX_ENV_ADMISSION_TEST_HIGH_COST_MCP_PROCESSES="$fixture_processes" \
    "$ROOT/scripts/resource-admission" --json
}

mkdir -p \
  "$TEST_TMP/home" \
  "$TEST_TMP/state" \
  "$TEST_TMP/config" \
  "$TEST_TMP/cache" \
  "$TEST_TMP/tmp"

"$ROOT/tests/advisor-runtime.sh"
"$ROOT/tests/mcp-admission.sh"

"$ROOT/scripts/doctor" >/dev/null
pass "doctor accepts repository contract"

CODEX_ENV_JSON_BACKEND=plutil "$ROOT/scripts/doctor" >/dev/null
pass "doctor validates the pre-jq bootstrap path with plutil"

jq -e '
  .schema_version == 1 and
  .contract_version == "1.8.1" and
  .role == "optional-local-subagent-resource-admission" and
  .command == "codex-environment resource-admission" and
  .mode == "audit-only" and
  .scope.hard_session_thread_cap == 3 and
  .scope.max_root_children == 2 and
  .scope.nested_subagents == false and
  .scope.default_agent_mcp_overrides_require_complete_transport == true and
  .scope.default_agent_disabled_mcp_servers == ["node_repl", "codegraph"] and
  .thresholds.swap_to_physical_percent == {
    diagnostic_high_at_or_above: 25,
    diagnostic_very_high_at_or_above: 50,
    affects_state: false
  } and
  .hook.event == "PreToolUse" and
  .hook.matcher == "^(spawn_agent|Agent)$" and
  .hook.effect == "additional-context-only" and
  .hook.permission_decision_emitted == false and
  .runtime.network_access == false and
  .runtime.writes_local_state == false and
  .runtime.kills_processes == false and
  .runtime.restarts_services == false and
  .runtime.enforces_hook_decision == false and
  .runtime.persists_hysteresis_or_leases == false
' "$ROOT/manifests/resource-admission.json" >/dev/null ||
  fail "resource admission contract widened its audit-only boundary"
jq -e '
  .type == "object" and
  .additionalProperties == false and
  .properties.schema_version.const == 1 and
  .properties.mode.const == "audit-only" and
  .["$defs"].scope.properties.hard_session_thread_cap.const == 3 and
  .["$defs"].scope.properties.max_root_children.const == 2 and
  .["$defs"].scope.properties.default_agent_mcp_overrides_require_complete_transport.const == true and
  .["$defs"].thresholds.properties.swap_to_physical_percent.const.affects_state == false and
  .["$defs"].hook.properties.permission_decision_emitted.const == false and
  .["$defs"].runtime.properties.enforces_hook_decision.const == false
' "$ROOT/schemas/resource-admission-contract.schema.json" >/dev/null ||
  fail "resource admission schema widened its hard cap or Hook boundary"

jq -e '
  .schema_version == 1 and
  .contract_version == "1.8.1" and
  .role == "optional-local-root-mcp-admission" and
  .command == "codex-environment mcp-admission" and
  .mode == "enforcing-launch-wrapper" and
  .scope.decision == "configured-root-stdio-mcp-launch" and
  .scope.servers == ["node_repl", "codegraph"] and
  .scope.configured_stdio_transport == "enforced-when-wrapped" and
  .scope.chatgpt_app_code_mode_host_node_repl == "observe-only" and
  .scope.requires_optional_server == true and
  .scope.automatic_codex_config_mutation == false and
  .resource_input.swap_signal == "diagnostic-only" and
  .resource_input.unwrapped_process_accounting ==
    "when-process-probe-available" and
  .limits.GREEN == {node_repl: 2, codegraph: 1} and
  .limits.YELLOW == {node_repl: 1, codegraph: 0} and
  .limits.RED == {node_repl: 0, codegraph: 0} and
  .limits.UNKNOWN == .limits.RED and
  .leases.state_reference == "xdg:codex-environment/mcp-admission" and
  .leases.schema == "schemas/mcp-admission-lease.schema.json" and
  .leases.stores_command_or_args == false and
  .leases.stores_project_path == false and
  .leases.stores_environment == false and
  .runtime.writes_local_state == true and
  .runtime.status_is_read_only == true and
  .runtime.kills_processes == false and
  .runtime.restarts_services == false and
  .runtime.denial_visible == true and
  .runtime.denial_exit_code == 75
' "$ROOT/manifests/mcp-admission.json" >/dev/null ||
  fail "MCP admission contract widened its bounded launch scope"
jq -e '
  .type == "object" and
  .additionalProperties == false and
  .properties.schema_version.const == 1 and
  .properties.mode.const == "enforcing-launch-wrapper" and
  ((.properties | keys | sort) == (.required | sort)) and
  .properties.scope.const.decision ==
    "configured-root-stdio-mcp-launch" and
  .properties.scope.const.configured_stdio_transport ==
    "enforced-when-wrapped" and
  .properties.scope.const.chatgpt_app_code_mode_host_node_repl ==
    "observe-only" and
  .properties.scope.const.requires_optional_server == true and
  .properties.scope.const.automatic_codex_config_mutation == false and
  .properties.resource_input.const.unwrapped_process_accounting ==
    "when-process-probe-available" and
  .properties.runtime.const.kills_processes == false and
  .properties.runtime.const.denial_exit_code == 75
' "$ROOT/schemas/mcp-admission-contract.schema.json" >/dev/null ||
  fail "MCP admission contract schema is not strict"
jq -e '
  .type == "object" and
  .additionalProperties == false and
  .properties.schema_version.const == 1 and
  .properties.server.enum == ["node_repl", "codegraph"] and
  .properties.pid.minimum == 1 and
  ((.properties | keys | sort) ==
    ["created_at", "pid", "schema_version", "server"]) and
  ((.required | sort) == ["created_at", "pid", "schema_version", "server"])
' "$ROOT/schemas/mcp-admission-lease.schema.json" >/dev/null ||
  fail "MCP admission lease schema is not metadata-only"

if grep -Eq '^\[mcp_servers\.' \
  "$ROOT/chezmoi/dot_codex/agents/default.toml.tmpl"; then
  fail "portable default-agent template contains a machine-specific MCP table"
fi
grep -F '完整 command 或 url' \
  "$ROOT/chezmoi/dot_codex/agents/default.toml.tmpl" >/dev/null ||
  fail "portable default-agent template omits the complete-transport rule"
pass "portable default-agent template rejects enabled-only MCP overrides"

RESOURCE_GREEN=$(resource_admission_fixture 50 2 10 0 0)
printf '%s\n' "$RESOURCE_GREEN" | jq -e '
  .state == "GREEN" and
  .enforcement == false and
  .admission.max_additional_subagents == 2 and
  .admission.execution == "parallel" and
  .admission.hard_session_thread_cap == 3 and
  .reasons == []
' >/dev/null || fail "resource admission GREEN fixture is invalid"

RESOURCE_YELLOW=$(resource_admission_fixture 20 2 10 0 0)
printf '%s\n' "$RESOURCE_YELLOW" | jq -e '
  .state == "YELLOW" and
  .admission.max_additional_subagents == 1 and
  .admission.execution == "serial" and
  (.reasons | index("memory-free-below-yellow-threshold")) != null
' >/dev/null || fail "resource admission YELLOW fixture is invalid"

RESOURCE_RED=$(resource_admission_fixture 10 2 10 0 0)
printf '%s\n' "$RESOURCE_RED" | jq -e '
  .state == "RED" and
  .admission.max_additional_subagents == 0 and
  .admission.execution == "none" and
  (.reasons | index("memory-free-below-red-threshold")) != null
' >/dev/null || fail "resource admission RED fixture is invalid"

RESOURCE_UNKNOWN=$(resource_admission_fixture unavailable 2 10 0 0)
printf '%s\n' "$RESOURCE_UNKNOWN" | jq -e '
  .state == "UNKNOWN" and
  .admission.max_additional_subagents == 0 and
  .admission.execution == "none" and
  .metrics.memory_free_percent.status == "unavailable" and
  (.reasons | index("memory-probe-unavailable")) != null
' >/dev/null || fail "resource admission UNKNOWN fixture is invalid"

RESOURCE_SWAP_DIAGNOSTIC=$(resource_admission_fixture 50 2 10 80 0)
printf '%s\n' "$RESOURCE_SWAP_DIAGNOSTIC" | jq -e '
  .state == "GREEN" and
  .thresholds.swap_to_physical_percent.affects_state == false and
  (.reasons | index("swap-to-physical-very-high-diagnostic")) != null
' >/dev/null || fail "historical swap usage changed the admission state"

RESOURCE_PROCESS_SNAPSHOT=$(printf '%s\n' \
  '/Applications/ChatGPT.app/Contents/Resources/cua_node/bin/node_repl' \
  '/Applications/ChatGPT.app/Contents/Resources/cua_node/bin/node_repl' \
  '/Applications/ChatGPT.app/Contents/Resources/cua_node/bin/node_repl' \
  'node /opt/codegraph/node_modules/.bin/codegraph serve --mcp' \
  '/Applications/ChatGPT.app/Contents/Resources/codex sandbox -c default_permissions=node_repl -- /opt/cua_node/bin/node kernel.js' \
  '/Applications/ChatGPT.app/Contents/Resources/codex app-server --config permissions.node_repl=true' \
  '/bin/sh /opt/codegraph-worker --parent-command "codegraph serve --mcp"')
RESOURCE_EXACT_PROCESS_COUNT=$(
  CODEX_ENV_ADMISSION_TEST_MODE=1 \
    CODEX_ENV_ADMISSION_TEST_MEMORY_FREE_PERCENT=50 \
    CODEX_ENV_ADMISSION_TEST_LOAD_1=2 \
    CODEX_ENV_ADMISSION_TEST_CPU_COUNT=10 \
    CODEX_ENV_ADMISSION_TEST_SWAP_TO_PHYSICAL_PERCENT=0 \
    CODEX_ENV_ADMISSION_TEST_HIGH_COST_MCP_PROCESSES=unavailable \
    CODEX_ENV_ADMISSION_TEST_PROCESS_SNAPSHOT="$RESOURCE_PROCESS_SNAPSHOT" \
    "$ROOT/scripts/resource-admission" --json
)
printf '%s\n' "$RESOURCE_EXACT_PROCESS_COUNT" | jq -e '
  .state == "GREEN" and
  .metrics.high_cost_mcp_processes == {status: "available", value: 4} and
  (.reasons | index("high-cost-mcp-processes-at-yellow-threshold")) == null
' >/dev/null || fail "resource admission counted MCP names in unrelated arguments"
pass "resource admission counts only exact high-cost MCP service commands"

RESOURCE_HOOK_OUTPUT=$(printf '%s\n' \
  '{"hook_event_name":"PreToolUse","tool_name":"spawn_agent"}' |
  CODEX_ENV_ADMISSION_TEST_MODE=1 \
    CODEX_ENV_ADMISSION_TEST_MEMORY_FREE_PERCENT=50 \
    CODEX_ENV_ADMISSION_TEST_LOAD_1=2 \
    CODEX_ENV_ADMISSION_TEST_CPU_COUNT=10 \
    CODEX_ENV_ADMISSION_TEST_SWAP_TO_PHYSICAL_PERCENT=0 \
    CODEX_ENV_ADMISSION_TEST_HIGH_COST_MCP_PROCESSES=0 \
    "$ROOT/scripts/resource-admission" --hook-audit)
printf '%s\n' "$RESOURCE_HOOK_OUTPUT" | jq -e '
  .hookSpecificOutput.hookEventName == "PreToolUse" and
  (.hookSpecificOutput.additionalContext |
    contains("mode=audit-only enforcement=false state=GREEN")) and
  (.hookSpecificOutput | has("permissionDecision") | not)
' >/dev/null || fail "resource admission Hook emitted an enforcement decision"
pass "resource admission states and audit-only Hook are deterministic"

jq -e '
  .schema_version == 1 and
  .contract_version == "1.8.1" and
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
  .contract_version == "1.8.1" and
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
      mode: "proof-gated-write",
      marker_id: "codex-environment:global-agents",
      ownership_scope: "marker-bounded-region",
      proof_reference: "xdg:codex-environment/ownership/global-agents.json",
      proof_schema: "schemas/managed-section-ownership-v2.schema.json"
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
  fail "managed-section ownership proof v1 schema is incomplete"
jq -e '
  .["$id"] == "urn:codex-environment:schema:managed-section-ownership:2" and
  .additionalProperties == false and
  (.required | index("$schema")) and
  .properties["$schema"].const ==
    "urn:codex-environment:schema:managed-section-ownership:2" and
  .properties.schema_version.const == 2 and
  .properties.status.const == "active" and
  (.required | index("revision")) and
  .properties.revision.type == "integer" and
  .properties.revision.minimum == 0 and
  .properties.created_at.pattern ==
    "^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$" and
  .properties.updated_at.pattern == .properties.created_at.pattern and
  .["$defs"].authorization.properties.approved_at.pattern ==
    .properties.created_at.pattern and
  .properties.driver.const == "managed-section-v1" and
  .properties.ownership_scope.const == "marker-bounded-region" and
  (.required | index("adoption")) and
  (.required | index("managed_region_digest")) and
  (.required | index("source_digest")) and
  .properties.adoption.oneOf == [
    {"$ref": "#/$defs/empty-adoption"},
    {"$ref": "#/$defs/matching-adoption"}
  ] and
  .["$defs"].authorization.properties.kind.const ==
    "explicit-adoption-plan" and
  .["$defs"]["empty-adoption"].properties.observed_region_digest.const ==
    "sha256:e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855" and
  .["$defs"]["matching-adoption"].properties.basis.const ==
    "matching-region" and
  (.["$defs"]["matching-adoption"].required |
    index("matching_region_digest")) and
  .["$defs"].sha256.pattern == "^sha256:[0-9a-f]{64}$" and
  (.properties | has("outer_file_digest") | not) and
  (.properties | has("target_digest") | not) and
  (.properties | has("applied_output_digest") | not)
' "$ROOT/schemas/managed-section-ownership-v2.schema.json" >/dev/null ||
  fail "managed-section ownership proof v2 schema is incomplete"
jq -e '
  .properties.portable_policy.properties.targets.items.properties.merge
    .properties.proof_schema.const ==
    "schemas/managed-section-ownership-v2.schema.json"
' "$ROOT/schemas/environment-contract.schema.json" >/dev/null ||
  fail "environment schema does not bind ownership proof v2"
pass "managed-section write remains proof-gated by ownership proof v2"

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
printf '%s\n' "$capability_inventory_json" |
  grep -E '/User[s]/|/Volume[s]/' >/dev/null 2>&1 &&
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

if find "$ROOT/skills/codex" -type f -exec grep -Hn 'superpowers:' {} + \
  >/dev/null 2>&1; then
  fail "shared skills contain legacy superpowers namespace references"
fi
pass "shared skills avoid legacy superpowers namespace references"

"$ROOT/scripts/skill-audit" \
  --manifest "$ROOT/tests/fixtures/valid-skill-manifest.json" >/dev/null
pass "skill audit preserves explicit unknown provenance"

if "$ROOT/scripts/skill-audit" \
  --manifest "$ROOT/tests/fixtures/invalid-skill-manifest.json" >/dev/null 2>&1; then
  fail "skill audit accepted an invalid install target"
fi
pass "skill audit rejects invalid manifest entries"

SKILL_DRIFT_MANIFEST="$TEST_TMP/skill-source-drift.json"
jq '
  .entries = [
    (.entries[] | select(.id == "seq-execute") |
      .desired.digest = "sha256:0000000000000000000000000000000000000000000000000000000000000000" |
      .provenance.digest = "sha256:0000000000000000000000000000000000000000000000000000000000000000")
  ]
' "$ROOT/manifests/skills.json" >"$SKILL_DRIFT_MANIFEST"
if "$ROOT/scripts/skill-audit" \
  --manifest "$SKILL_DRIFT_MANIFEST" >/dev/null 2>&1; then
  fail "skill audit accepted local source digest drift"
fi
pass "skill audit rejects local source digest drift"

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
printf '%s\n' "$plan_json" |
  grep -E '/User[s]/|/Volume[s]/' >/dev/null 2>&1 &&
  fail "plan leaked an absolute machine path"
pass "plan is digest-bound, explainable, and path-redacted"

jq -e '
  (.properties.resources.items.allOf | length) == 3 and
  any(.properties.resources.items.allOf[];
    .then.required == ["source"]
  ) and
  any(.properties.resources.items.allOf[];
    .if.required == ["merge_evidence"] and
    .then.properties.ownership.const == "merged" and
    .then.properties.action.enum == ["none", "merge"]
  ) and
  .properties.resources.items.properties.merge_evidence.additionalProperties == false and
  .properties.resources.items.properties.merge_evidence.properties.driver.const ==
    "managed-section-v1" and
  .properties.resources.items.properties.merge_evidence.properties.mode.const ==
    "proof-gated-write" and
  .properties.resources.items.properties.merge_evidence.properties.marker_state.const ==
    "valid" and
  .properties.resources.items.properties.merge_evidence.properties.adoption.additionalProperties ==
    false and
  (.properties.resources.items.properties.merge_evidence.properties.adoption.oneOf |
    length) == 2 and
  (.properties.resources.items.properties.source.allOf | length) == 2 and
  any(.properties.resources.items.properties.source.allOf[];
    .if.properties.materializer.const == "raw-copy" and
    .then.properties.reference.pattern ==
      "^xdg-config:codex-environment/sources/[A-Za-z0-9][A-Za-z0-9._-]*$" and
    .then.properties.mode.enum == ["400", "600", "0400", "0600"]
  )
' "$ROOT/schemas/plan.schema.json" >/dev/null ||
  fail "plan schema does not bind materializer and managed-section evidence"
pass "plan schema binds materializer-specific and managed-section evidence"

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
    .write_allowed == false and
    .explanation.remediation ==
      "If opting in, create a regular file with the documented exact empty marker pair; otherwise remove global-agents from the profile, then regenerate the plan."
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
  .created_by_version == "1.8.1"
' "$SUCCESS_STATE/state-metadata.json" >/dev/null ||
  fail "successful apply did not record state compatibility metadata"
jq -e '
  .schema_version == 2 and
  (.manifest_digest | test("^sha256:[0-9a-f]{64}$")) and
  .resources == [{
    id: "default-agent",
    role: "managed-target",
    reference: "~/.codex/agents/default.toml",
    write_required: true,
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
MARKER_ID=codex-environment:global-agents
[ "$(grep -Fxc "$MARKER_BEGIN" "$ROOT/README.md")" -eq 1 ] ||
  fail "README does not publish exactly one canonical BEGIN marker"
[ "$(grep -Fxc "$MARKER_END" "$ROOT/README.md")" -eq 1 ] ||
  fail "README does not publish exactly one canonical END marker"
pass "README publishes the canonical managed-section marker pair"

WRITER_CASE="$TEST_TMP/v16-managed-section-writer"
mkdir -p "$WRITER_CASE"
WRITER_TARGET="$WRITER_CASE/target.md"
WRITER_DESIRED="$WRITER_CASE/desired.md"
WRITER_OBSERVED="$WRITER_CASE/observed.md"
WRITER_RENDERED="$WRITER_CASE/rendered.md"
WRITER_RENDERED_SECOND="$WRITER_CASE/rendered-second.md"
WRITER_EXPECTED_OBSERVED="$WRITER_CASE/expected-observed.md"
WRITER_EXPECTED_RENDERED="$WRITER_CASE/expected-rendered.md"
printf '用户前缀\n%s\n旧内容一\n旧内容二\n%s\n用户后缀\n' \
  "$MARKER_BEGIN" "$MARKER_END" >"$WRITER_TARGET"
printf '期望内容一\n期望内容二\n' >"$WRITER_DESIRED"
printf '旧内容一\n旧内容二\n' >"$WRITER_EXPECTED_OBSERVED"
printf '用户前缀\n%s\n期望内容一\n期望内容二\n%s\n用户后缀\n' \
  "$MARKER_BEGIN" "$MARKER_END" >"$WRITER_EXPECTED_RENDERED"
: >"$WRITER_OBSERVED"
: >"$WRITER_RENDERED"
: >"$WRITER_RENDERED_SECOND"
writer_target_digest_before=$(digest_file "$WRITER_TARGET")
sh -c '
  . "$1"
  codex_env_managed_section_extract "$2" "$3" "$4"
' sh "$ROOT/scripts/lib/managed-section.sh" \
  "$WRITER_TARGET" "$MARKER_ID" "$WRITER_OBSERVED" ||
  fail "managed-section writer could not extract a valid region"
cmp -s "$WRITER_OBSERVED" "$WRITER_EXPECTED_OBSERVED" ||
  fail "managed-section writer changed extracted region bytes"
sh -c '
  . "$1"
  codex_env_managed_section_render "$2" "$3" "$4" "$5"
' sh "$ROOT/scripts/lib/managed-section.sh" \
  "$WRITER_TARGET" "$MARKER_ID" "$WRITER_DESIRED" "$WRITER_RENDERED" ||
  fail "managed-section writer could not render a valid replacement"
sh -c '
  . "$1"
  codex_env_managed_section_render "$2" "$3" "$4" "$5"
' sh "$ROOT/scripts/lib/managed-section.sh" \
  "$WRITER_TARGET" "$MARKER_ID" "$WRITER_DESIRED" \
  "$WRITER_RENDERED_SECOND" ||
  fail "managed-section writer could not repeat a valid replacement"
cmp -s "$WRITER_RENDERED" "$WRITER_EXPECTED_RENDERED" ||
  fail "managed-section writer did not preserve marker-external bytes"
cmp -s "$WRITER_RENDERED" "$WRITER_RENDERED_SECOND" ||
  fail "managed-section writer is not deterministic"
[ "$writer_target_digest_before" = "$(digest_file "$WRITER_TARGET")" ] ||
  fail "managed-section writer modified its target"

WRITER_EMPTY_DESIRED="$WRITER_CASE/empty-desired.md"
WRITER_EMPTY_RENDERED="$WRITER_CASE/empty-rendered.md"
WRITER_EMPTY_EXPECTED="$WRITER_CASE/empty-expected.md"
: >"$WRITER_EMPTY_DESIRED"
: >"$WRITER_EMPTY_RENDERED"
printf '用户前缀\n%s\n%s\n用户后缀\n' \
  "$MARKER_BEGIN" "$MARKER_END" >"$WRITER_EMPTY_EXPECTED"
sh -c '
  . "$1"
  codex_env_managed_section_render "$2" "$3" "$4" "$5"
' sh "$ROOT/scripts/lib/managed-section.sh" \
  "$WRITER_TARGET" "$MARKER_ID" "$WRITER_EMPTY_DESIRED" \
  "$WRITER_EMPTY_RENDERED" ||
  fail "managed-section writer rejected an empty desired region"
cmp -s "$WRITER_EMPTY_RENDERED" "$WRITER_EMPTY_EXPECTED" ||
  fail "managed-section writer did not render adjacent empty-region markers"

WRITER_SENTINEL="$WRITER_CASE/sentinel.md"
printf 'sentinel\n' >"$WRITER_SENTINEL"
if sh -c '
  . "$1"
  codex_env_managed_section_render "$2" "$3" "$4" "$5"
' sh "$ROOT/scripts/lib/managed-section.sh" \
  "$WRITER_TARGET" 'Invalid Marker' "$WRITER_DESIRED" \
  "$WRITER_SENTINEL"; then
  fail "managed-section writer accepted an invalid marker id"
fi
grep -q '^sentinel$' "$WRITER_SENTINEL" ||
  fail "invalid marker validation changed its output"

WRITER_INVALID_TARGET="$WRITER_CASE/invalid-target.md"
printf '%s\nunterminated\n' "$MARKER_BEGIN" >"$WRITER_INVALID_TARGET"
if sh -c '
  . "$1"
  codex_env_managed_section_render "$2" "$3" "$4" "$5"
' sh "$ROOT/scripts/lib/managed-section.sh" \
  "$WRITER_INVALID_TARGET" "$MARKER_ID" "$WRITER_DESIRED" \
  "$WRITER_SENTINEL"; then
  fail "managed-section writer accepted an invalid marker structure"
fi
grep -q '^sentinel$' "$WRITER_SENTINEL" ||
  fail "invalid marker structure changed its output"

WRITER_SYMLINK_TARGET="$WRITER_CASE/symlink-target.md"
ln -s "$WRITER_TARGET" "$WRITER_SYMLINK_TARGET"
if sh -c '
  . "$1"
  codex_env_managed_section_render "$2" "$3" "$4" "$5"
' sh "$ROOT/scripts/lib/managed-section.sh" \
  "$WRITER_SYMLINK_TARGET" "$MARKER_ID" "$WRITER_DESIRED" \
  "$WRITER_SENTINEL"; then
  fail "managed-section writer accepted a symbolic-link target"
fi

WRITER_OUTSIDE="$WRITER_CASE/outside.md"
WRITER_SYMLINK_OUTPUT="$WRITER_CASE/symlink-output.md"
printf 'outside\n' >"$WRITER_OUTSIDE"
ln -s "$WRITER_OUTSIDE" "$WRITER_SYMLINK_OUTPUT"
if sh -c '
  . "$1"
  codex_env_managed_section_render "$2" "$3" "$4" "$5"
' sh "$ROOT/scripts/lib/managed-section.sh" \
  "$WRITER_TARGET" "$MARKER_ID" "$WRITER_DESIRED" \
  "$WRITER_SYMLINK_OUTPUT"; then
  fail "managed-section writer accepted a symbolic-link output"
fi
grep -q '^outside$' "$WRITER_OUTSIDE" ||
  fail "symbolic-link output validation changed external content"

WRITER_HARDLINK_OUTPUT="$WRITER_CASE/hardlink-output.md"
ln "$WRITER_TARGET" "$WRITER_HARDLINK_OUTPUT"
if sh -c '
  . "$1"
  codex_env_managed_section_extract "$2" "$3" "$4"
' sh "$ROOT/scripts/lib/managed-section.sh" \
  "$WRITER_TARGET" "$MARKER_ID" "$WRITER_HARDLINK_OUTPUT"; then
  fail "managed-section writer accepted a hard-linked target output"
fi
[ "$writer_target_digest_before" = "$(digest_file "$WRITER_TARGET")" ] ||
  fail "hard-link validation changed the managed-section target"

WRITER_NO_FINAL_LF="$WRITER_CASE/no-final-lf.md"
printf 'no-final-lf' >"$WRITER_NO_FINAL_LF"
if sh -c '
  . "$1"
  codex_env_managed_section_render "$2" "$3" "$4" "$5"
' sh "$ROOT/scripts/lib/managed-section.sh" \
  "$WRITER_TARGET" "$MARKER_ID" "$WRITER_NO_FINAL_LF" \
  "$WRITER_SENTINEL"; then
  fail "managed-section writer accepted desired text without a final LF"
fi
grep -q '^sentinel$' "$WRITER_SENTINEL" ||
  fail "invalid desired text changed its output"

WRITER_CR_TEXT="$WRITER_CASE/cr-text.md"
printf 'carriage-return\r\n' >"$WRITER_CR_TEXT"
if sh -c '
  . "$1"
  codex_env_managed_section_render "$2" "$3" "$4" "$5"
' sh "$ROOT/scripts/lib/managed-section.sh" \
  "$WRITER_TARGET" "$MARKER_ID" "$WRITER_CR_TEXT" \
  "$WRITER_SENTINEL"; then
  fail "managed-section writer accepted CR text"
fi
grep -q '^sentinel$' "$WRITER_SENTINEL" ||
  fail "CR text validation changed its output"

WRITER_NUL_TEXT="$WRITER_CASE/nul-text.md"
printf 'nul\000byte\n' >"$WRITER_NUL_TEXT"
if sh -c '
  . "$1"
  codex_env_managed_section_render "$2" "$3" "$4" "$5"
' sh "$ROOT/scripts/lib/managed-section.sh" \
  "$WRITER_TARGET" "$MARKER_ID" "$WRITER_NUL_TEXT" \
  "$WRITER_SENTINEL"; then
  fail "managed-section writer accepted NUL text"
fi
grep -q '^sentinel$' "$WRITER_SENTINEL" ||
  fail "NUL text validation changed its output"
[ ! -e "$WRITER_CASE/state" ] ||
  fail "managed-section pure writer created persistent state"
pass "managed-section pure writer preserves bytes and rejects unsafe inputs"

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
      marker_condition=Conflict
      marker_remediation="Restore the marker-bounded content to empty or byte-identical desired content before explicit adoption, or remove global-agents from the profile; then regenerate the plan."
      ;;
    absent)
      printf '%s\n' 'user-owned content' >"$MARKER_TARGET"
      marker_condition=Conflict
      marker_remediation="Keep the file user-managed by removing global-agents from the profile, or intentionally add the documented exact empty marker pair after reconciling overlapping rules."
      ;;
    missing-begin)
      printf '%s\n' "$MARKER_END" >"$MARKER_TARGET"
      marker_condition=Conflict
      marker_remediation="Keep the file user-managed by removing global-agents from the profile, or repair it to one documented exact BEGIN/END pair while preserving outside bytes; apply remains disabled until then."
      ;;
    missing-end)
      printf '%s\n' "$MARKER_BEGIN" >"$MARKER_TARGET"
      marker_condition=Conflict
      marker_remediation="Keep the file user-managed by removing global-agents from the profile, or repair it to one documented exact BEGIN/END pair while preserving outside bytes; apply remains disabled until then."
      ;;
    duplicate)
      printf '%s\n%s\n%s\n%s\n' \
        "$MARKER_BEGIN" "$MARKER_END" "$MARKER_BEGIN" "$MARKER_END" \
        >"$MARKER_TARGET"
      marker_condition=Conflict
      marker_remediation="Keep the file user-managed by removing global-agents from the profile, or repair it to one documented exact BEGIN/END pair while preserving outside bytes; apply remains disabled until then."
      ;;
    nested)
      printf '%s\n%s\n%s\n%s\n' \
        "$MARKER_BEGIN" "$MARKER_BEGIN" "$MARKER_END" "$MARKER_END" \
        >"$MARKER_TARGET"
      marker_condition=Conflict
      marker_remediation="Keep the file user-managed by removing global-agents from the profile, or repair it to one documented exact BEGIN/END pair while preserving outside bytes; apply remains disabled until then."
      ;;
    reversed)
      printf '%s\n%s\n' "$MARKER_END" "$MARKER_BEGIN" >"$MARKER_TARGET"
      marker_condition=Conflict
      marker_remediation="Keep the file user-managed by removing global-agents from the profile, or repair it to one documented exact BEGIN/END pair while preserving outside bytes; apply remains disabled until then."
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
    --arg condition "$marker_condition" \
    --arg remediation "$marker_remediation" '
      .mutations.allowed == false and
      any(.resources[];
        .id == "global-agents" and
        .action == "merge" and
        .condition == $condition and
        .write_allowed == false and
        .explanation.remediation == $remediation
      )
    ' "$MARKER_PLAN" >/dev/null ||
    fail "managed-section plan did not fail closed for $marker_state"
  [ "$marker_digest_before" = "$(digest_file "$MARKER_TARGET")" ] ||
    fail "managed-section detection changed $marker_state content"
  [ ! -e "$MARKER_CASE/state/codex-environment" ] ||
    fail "managed-section detection wrote observed state for $marker_state"
done

EVIDENCE_DESIRED_REGION="$TEST_TMP/v16-merge-desired-region.md"
"$ROOT/tests/fixtures/bin/chezmoi" \
  --source "$ROOT/chezmoi" \
  --override-data \
    '{"codexEnvironment":{"profile":"enabled-merged-target","enableCodexPolicy":true}}' \
  cat "$TEST_TMP/.codex/AGENTS.md" >"$EVIDENCE_DESIRED_REGION"
evidence_desired_region_digest="sha256:$(digest_file \
  "$EVIDENCE_DESIRED_REGION")"
for evidence_case in empty matching conflict; do
  EVIDENCE_CASE="$TEST_TMP/v16-merge-evidence-$evidence_case"
  mkdir -p \
    "$EVIDENCE_CASE/home/.codex" \
    "$EVIDENCE_CASE/state" \
    "$EVIDENCE_CASE/config" \
    "$EVIDENCE_CASE/cache" \
    "$EVIDENCE_CASE/tmp"
  EVIDENCE_TARGET="$EVIDENCE_CASE/home/.codex/AGENTS.md"
  EVIDENCE_REGION="$EVIDENCE_CASE/observed-region.md"
  case "$evidence_case" in
    empty)
      : >"$EVIDENCE_REGION"
      evidence_condition=Blocked
      evidence_eligible=true
      evidence_basis=empty-region
      evidence_remediation="After reviewing outside bytes and overlap risk, regenerate the apply plan with --adopt global-agents and approve its exact digest."
      ;;
    matching)
      cp "$EVIDENCE_DESIRED_REGION" "$EVIDENCE_REGION"
      evidence_condition=Blocked
      evidence_eligible=true
      evidence_basis=matching-region
      evidence_remediation="After reviewing outside bytes and overlap risk, regenerate the apply plan with --adopt global-agents and approve its exact digest."
      ;;
    conflict)
      printf 'user-owned conflicting region\n' >"$EVIDENCE_REGION"
      evidence_condition=Conflict
      evidence_eligible=false
      evidence_basis=content-conflict
      evidence_remediation="Restore the marker-bounded content to empty or byte-identical desired content before explicit adoption, or remove global-agents from the profile; then regenerate the plan."
      ;;
  esac
  {
    printf 'user prefix %s\n%s\n' "$evidence_case" "$MARKER_BEGIN"
    cat "$EVIDENCE_REGION"
    printf '%s\nuser suffix %s\n' "$MARKER_END" "$evidence_case"
  } >"$EVIDENCE_TARGET"
  evidence_target_digest_before=$(digest_file "$EVIDENCE_TARGET")
  evidence_observed_region_digest="sha256:$(digest_file "$EVIDENCE_REGION")"

  EVIDENCE_RENDERED_TARGET="$EVIDENCE_CASE/rendered-target.md"
  : >"$EVIDENCE_RENDERED_TARGET"
  sh -c '
    . "$1"
    codex_env_managed_section_render "$2" "$3" "$4" "$5"
  ' sh "$ROOT/scripts/lib/managed-section.sh" \
    "$EVIDENCE_TARGET" "$MARKER_ID" "$EVIDENCE_DESIRED_REGION" \
    "$EVIDENCE_RENDERED_TARGET" ||
    fail "could not build expected merge evidence for $evidence_case"
  evidence_rendered_target_digest="sha256:$(digest_file \
    "$EVIDENCE_RENDERED_TARGET")"

  EVIDENCE_PLAN="$EVIDENCE_CASE/plan.json"
  EVIDENCE_PLAN_SECOND="$EVIDENCE_CASE/plan-second.json"
  HOME="$EVIDENCE_CASE/home" \
    XDG_STATE_HOME="$EVIDENCE_CASE/state" \
    XDG_CONFIG_HOME="$EVIDENCE_CASE/config" \
    XDG_CACHE_HOME="$EVIDENCE_CASE/cache" \
    TMPDIR="$EVIDENCE_CASE/tmp" \
    CODEX_ENV_CHEZMOI_BIN="$ROOT/tests/fixtures/bin/chezmoi" \
    "$TRANSACTION_PLAN" --json --for-apply \
    --profile "$ROOT/tests/fixtures/merged-profile.json" >"$EVIDENCE_PLAN"
  HOME="$EVIDENCE_CASE/home" \
    XDG_STATE_HOME="$EVIDENCE_CASE/state" \
    XDG_CONFIG_HOME="$EVIDENCE_CASE/config" \
    XDG_CACHE_HOME="$EVIDENCE_CASE/cache" \
    TMPDIR="$EVIDENCE_CASE/tmp" \
    CODEX_ENV_CHEZMOI_BIN="$ROOT/tests/fixtures/bin/chezmoi" \
    "$TRANSACTION_PLAN" --json --for-apply \
    --profile "$ROOT/tests/fixtures/merged-profile.json" \
    >"$EVIDENCE_PLAN_SECOND"
  cmp -s "$EVIDENCE_PLAN" "$EVIDENCE_PLAN_SECOND" ||
    fail "managed-section evidence is not deterministic for $evidence_case"
  jq -e \
    --arg condition "$evidence_condition" \
    --argjson eligible "$evidence_eligible" \
    --arg basis "$evidence_basis" \
    --arg remediation "$evidence_remediation" \
    --arg observed_target_digest "sha256:$evidence_target_digest_before" \
    --arg observed_region_digest "$evidence_observed_region_digest" \
    --arg desired_region_digest "$evidence_desired_region_digest" \
    --arg rendered_target_digest "$evidence_rendered_target_digest" '
      (.resources[] | select(.id == "global-agents")) as $resource |
      .mutations.allowed == false and
      all(.resources[]; .write_allowed == false) and
      $resource.ownership == "merged" and
      $resource.action == "merge" and
      $resource.condition == $condition and
      $resource.write_allowed == false and
      $resource.explanation.remediation == $remediation and
      $resource.observed.digest == $observed_target_digest and
      $resource.desired_digest == $rendered_target_digest and
      $resource.merge_evidence.driver == "managed-section-v1" and
      $resource.merge_evidence.mode == "proof-gated-write" and
      $resource.merge_evidence.marker_id ==
        "codex-environment:global-agents" and
      $resource.merge_evidence.marker_state == "valid" and
      $resource.merge_evidence.ownership_scope == "marker-bounded-region" and
      $resource.merge_evidence.observed_region_digest ==
        $observed_region_digest and
      $resource.merge_evidence.desired_region_digest ==
        $desired_region_digest and
      $resource.merge_evidence.rendered_target_digest ==
        $rendered_target_digest and
      $resource.merge_evidence.adoption.eligible == $eligible and
      $resource.merge_evidence.adoption.basis == $basis
    ' "$EVIDENCE_PLAN" >/dev/null ||
    fail "managed-section evidence is invalid for $evidence_case"
  [ "$evidence_target_digest_before" = "$(digest_file "$EVIDENCE_TARGET")" ] ||
    fail "managed-section planning changed target content for $evidence_case"
  [ ! -e "$EVIDENCE_CASE/state/codex-environment" ] ||
    fail "managed-section planning wrote persistent state for $evidence_case"
done
pass "managed-section plans bind empty, matching, and conflicting region evidence"

ADOPT_CONFLICT_PLAN="$TEST_TMP/v13-marker-valid/adopt-conflict-plan.json"
HOME="$TEST_TMP/v13-marker-valid/home" \
  XDG_STATE_HOME="$TEST_TMP/v13-marker-valid/state" \
  XDG_CONFIG_HOME="$TEST_TMP/v13-marker-valid/config" \
  XDG_CACHE_HOME="$TEST_TMP/v13-marker-valid/cache" \
  TMPDIR="$TEST_TMP/v13-marker-valid/tmp" \
  CODEX_ENV_CHEZMOI_BIN="$ROOT/tests/fixtures/bin/chezmoi" \
  "$TRANSACTION_PLAN" --json --for-apply \
  --profile "$ROOT/tests/fixtures/merged-profile.json" \
  --adopt global-agents >"$ADOPT_CONFLICT_PLAN"
jq -e '
  .mutations.allowed == false and
  any(.resources[];
    .id == "global-agents" and
    .condition == "Conflict" and
    .write_allowed == false and
    .merge_evidence.adoption.requested == true and
    .merge_evidence.adoption.eligible == false
  )
' "$ADOPT_CONFLICT_PLAN" >/dev/null ||
  fail "conflicting managed section became writable through adoption"
pass "managed-section marker conflicts remain deterministic and non-writable"

MERGED_EMPTY_CASE="$TEST_TMP/v16-merged-empty-adoption"
mkdir -p \
  "$MERGED_EMPTY_CASE/home/.codex" \
  "$MERGED_EMPTY_CASE/state" \
  "$MERGED_EMPTY_CASE/config" \
  "$MERGED_EMPTY_CASE/cache" \
  "$MERGED_EMPTY_CASE/tmp"
MERGED_EMPTY_TARGET="$MERGED_EMPTY_CASE/home/.codex/AGENTS.md"
MERGED_EMPTY_ORIGINAL="$MERGED_EMPTY_CASE/original.md"
MERGED_EMPTY_EXPECTED="$MERGED_EMPTY_CASE/expected.md"
printf 'empty-prefix\n%s\n%s\nempty-suffix\n' \
  "$MARKER_BEGIN" "$MARKER_END" >"$MERGED_EMPTY_TARGET"
cp "$MERGED_EMPTY_TARGET" "$MERGED_EMPTY_ORIGINAL"
: >"$MERGED_EMPTY_EXPECTED"
sh -c '
  . "$1"
  codex_env_managed_section_render "$2" "$3" "$4" "$5"
' sh "$ROOT/scripts/lib/managed-section.sh" \
  "$MERGED_EMPTY_TARGET" "$MARKER_ID" "$EVIDENCE_DESIRED_REGION" \
  "$MERGED_EMPTY_EXPECTED" ||
  fail "could not build expected first-adoption target"
MERGED_EMPTY_PLAN="$MERGED_EMPTY_CASE/plan.json"
HOME="$MERGED_EMPTY_CASE/home" \
  XDG_STATE_HOME="$MERGED_EMPTY_CASE/state" \
  XDG_CONFIG_HOME="$MERGED_EMPTY_CASE/config" \
  XDG_CACHE_HOME="$MERGED_EMPTY_CASE/cache" \
  TMPDIR="$MERGED_EMPTY_CASE/tmp" \
  CODEX_ENV_CHEZMOI_BIN="$ROOT/tests/fixtures/bin/chezmoi" \
  "$TRANSACTION_PLAN" --json --for-apply \
  --profile "$ROOT/tests/fixtures/merged-profile.json" \
  --adopt global-agents >"$MERGED_EMPTY_PLAN"
MERGED_EMPTY_DIGEST=$(jq -r '.plan_digest' "$MERGED_EMPTY_PLAN")
jq -e '
  .mutations.allowed == true and
  any(.resources[];
    .id == "global-agents" and
    .action == "merge" and
    .condition == "Drifted" and
    .write_allowed == true and
    .merge_evidence.proof.state == "absent" and
    .merge_evidence.adoption.requested == true and
    .merge_evidence.adoption.eligible == true and
    .merge_evidence.adoption.basis == "empty-region"
  )
' "$MERGED_EMPTY_PLAN" >/dev/null ||
  fail "empty managed section did not produce an explicit adoption plan"
printf 'stale-prefix\n%s\n%s\nempty-suffix\n' \
  "$MARKER_BEGIN" "$MARKER_END" >"$MERGED_EMPTY_TARGET"
MERGED_EMPTY_STALE_TARGET_DIGEST=$(digest_file "$MERGED_EMPTY_TARGET")
if HOME="$MERGED_EMPTY_CASE/home" \
  XDG_STATE_HOME="$MERGED_EMPTY_CASE/state" \
  XDG_CONFIG_HOME="$MERGED_EMPTY_CASE/config" \
  XDG_CACHE_HOME="$MERGED_EMPTY_CASE/cache" \
  TMPDIR="$MERGED_EMPTY_CASE/tmp" \
  CODEX_ENV_CHEZMOI_BIN="$ROOT/tests/fixtures/bin/chezmoi" \
  CODEX_ENV_DOCTOR_BIN=/usr/bin/true \
  "$TRANSACTION_APPLY" --plan "$MERGED_EMPTY_PLAN" \
  --profile "$ROOT/tests/fixtures/merged-profile.json" \
  --approve "$MERGED_EMPTY_DIGEST" >/dev/null 2>&1; then
  fail "managed-section apply accepted a target changed after approval"
fi
[ "$MERGED_EMPTY_STALE_TARGET_DIGEST" = \
  "$(digest_file "$MERGED_EMPTY_TARGET")" ] ||
  fail "stale managed-section apply overwrote the concurrent user edit"
[ ! -e "$MERGED_EMPTY_CASE/state/codex-environment/ownership/global-agents.json" ] ||
  fail "stale managed-section apply created an ownership proof"
if find "$MERGED_EMPTY_CASE/state/codex-environment/backups" \
  -name manifest.json -type f -print 2>/dev/null | grep -q .; then
  fail "stale managed-section apply created a backup manifest"
fi
MERGED_EMPTY_FAILED_STATE=$(find \
  "$MERGED_EMPTY_CASE/state/codex-environment/runs" \
  -name state.json -type f -print -quit)
[ -n "$MERGED_EMPTY_FAILED_STATE" ] &&
  jq -e '.status == "failed"' "$MERGED_EMPTY_FAILED_STATE" >/dev/null ||
  fail "stale managed-section apply did not retain an auditable failed run"
cp "$MERGED_EMPTY_ORIGINAL" "$MERGED_EMPTY_TARGET"
HOME="$MERGED_EMPTY_CASE/home" \
  XDG_STATE_HOME="$MERGED_EMPTY_CASE/state" \
  XDG_CONFIG_HOME="$MERGED_EMPTY_CASE/config" \
  XDG_CACHE_HOME="$MERGED_EMPTY_CASE/cache" \
  TMPDIR="$MERGED_EMPTY_CASE/tmp" \
  CODEX_ENV_CHEZMOI_BIN="$ROOT/tests/fixtures/bin/chezmoi" \
  CODEX_ENV_DOCTOR_BIN=/usr/bin/true \
  "$TRANSACTION_APPLY" --plan "$MERGED_EMPTY_PLAN" \
  --profile "$ROOT/tests/fixtures/merged-profile.json" \
  --approve "$MERGED_EMPTY_DIGEST" >/dev/null
MERGED_EMPTY_STATE="$MERGED_EMPTY_CASE/state/codex-environment"
MERGED_EMPTY_PROOF="$MERGED_EMPTY_STATE/ownership/global-agents.json"
cmp -s "$MERGED_EMPTY_TARGET" "$MERGED_EMPTY_EXPECTED" ||
  fail "first adoption did not preserve marker-external bytes"
[ -f "$MERGED_EMPTY_PROOF" ] && [ ! -L "$MERGED_EMPTY_PROOF" ] ||
  fail "first adoption did not create a direct ownership proof"
[ "$(file_mode "$MERGED_EMPTY_PROOF")" = 600 ] ||
  fail "first adoption proof mode is not private"
jq -e \
  --arg plan_digest "$MERGED_EMPTY_DIGEST" \
  --arg desired_region_digest "$evidence_desired_region_digest" '
    .schema_version == 2 and
    .status == "active" and
    .resource_id == "global-agents" and
    .target == "~/.codex/AGENTS.md" and
    .revision == 0 and
    .adoption.basis == "empty-region" and
    .adoption.authorization.kind == "explicit-adoption-plan" and
    .adoption.authorization.approved_plan_digest == $plan_digest and
    .managed_region_digest == $desired_region_digest
  ' "$MERGED_EMPTY_PROOF" >/dev/null ||
  fail "first adoption proof does not bind the approved plan and region"
MERGED_EMPTY_RUN_ID=$(jq -r '.run_id' \
  "$MERGED_EMPTY_STATE/last-success.json")
jq -e '
  .schema_version == 2 and
  (.resources | length) == 2 and
  .resources[0].id == "global-agents" and
  .resources[0].role == "managed-section-target" and
  .resources[0].write_required == true and
  .resources[1].id == "global-agents-proof" and
  .resources[1].role == "ownership-proof" and
  .resources[1].pre_exists == false and
  .resources[1].write_required == true
' "$MERGED_EMPTY_STATE/backups/$MERGED_EMPTY_RUN_ID/manifest.json" \
  >/dev/null || fail "first adoption backup does not bind target and proof"
MERGED_EMPTY_APPLIED_TARGET_DIGEST=$(digest_file "$MERGED_EMPTY_TARGET")
MERGED_EMPTY_APPLIED_PROOF_DIGEST=$(digest_file "$MERGED_EMPTY_PROOF")
MERGED_EMPTY_MANIFEST_COUNT=$(find "$MERGED_EMPTY_STATE/backups" \
  -name manifest.json -type f -print | wc -l | tr -d ' ')
MERGED_EMPTY_FAILED_COUNT=$(find "$MERGED_EMPTY_STATE/runs" \
  -name state.json -type f -exec jq -r '.status' {} + |
  grep -c '^failed$')
if HOME="$MERGED_EMPTY_CASE/home" \
  XDG_STATE_HOME="$MERGED_EMPTY_CASE/state" \
  XDG_CONFIG_HOME="$MERGED_EMPTY_CASE/config" \
  XDG_CACHE_HOME="$MERGED_EMPTY_CASE/cache" \
  TMPDIR="$MERGED_EMPTY_CASE/tmp" \
  CODEX_ENV_CHEZMOI_BIN="$ROOT/tests/fixtures/bin/chezmoi" \
  CODEX_ENV_DOCTOR_BIN=/usr/bin/true \
  "$TRANSACTION_APPLY" --plan "$MERGED_EMPTY_PLAN" \
  --profile "$ROOT/tests/fixtures/merged-profile.json" \
  --approve "$MERGED_EMPTY_DIGEST" >/dev/null 2>&1; then
  fail "active proof accepted replay of its first-adoption plan"
fi
[ "$MERGED_EMPTY_APPLIED_TARGET_DIGEST" = \
  "$(digest_file "$MERGED_EMPTY_TARGET")" ] &&
  [ "$MERGED_EMPTY_APPLIED_PROOF_DIGEST" = \
    "$(digest_file "$MERGED_EMPTY_PROOF")" ] ||
  fail "replayed adoption plan changed target or proof"
[ "$MERGED_EMPTY_MANIFEST_COUNT" = "$(find "$MERGED_EMPTY_STATE/backups" \
  -name manifest.json -type f -print | wc -l | tr -d ' ')" ] ||
  fail "replayed adoption plan created a backup manifest"
MERGED_EMPTY_FAILED_AFTER=$(find "$MERGED_EMPTY_STATE/runs" \
  -name state.json -type f -exec jq -r '.status' {} + |
  grep -c '^failed$')
[ "$MERGED_EMPTY_FAILED_AFTER" -eq \
  $((MERGED_EMPTY_FAILED_COUNT + 1)) ] ||
  fail "replayed adoption plan did not retain an auditable failed run"
MERGED_EMPTY_READY_PLAN="$MERGED_EMPTY_CASE/ready-plan.json"
HOME="$MERGED_EMPTY_CASE/home" \
  XDG_STATE_HOME="$MERGED_EMPTY_CASE/state" \
  XDG_CONFIG_HOME="$MERGED_EMPTY_CASE/config" \
  XDG_CACHE_HOME="$MERGED_EMPTY_CASE/cache" \
  TMPDIR="$MERGED_EMPTY_CASE/tmp" \
  CODEX_ENV_CHEZMOI_BIN="$ROOT/tests/fixtures/bin/chezmoi" \
  "$TRANSACTION_PLAN" --json --for-apply \
  --profile "$ROOT/tests/fixtures/merged-profile.json" \
  >"$MERGED_EMPTY_READY_PLAN"
jq -e '
  .mutations.allowed == false and
  any(.resources[];
    .id == "global-agents" and
    .action == "none" and
    .condition == "Ready" and
    .merge_evidence.proof.state == "valid" and
    .merge_evidence.adoption.basis == "existing-proof"
  )
' "$MERGED_EMPTY_READY_PLAN" >/dev/null ||
  fail "active proof did not produce a no-op managed-section plan"
jq '
  .status = "applying" |
  .error = null
' "$MERGED_EMPTY_STATE/runs/$MERGED_EMPTY_RUN_ID/state.json" \
  >"$MERGED_EMPTY_CASE/interrupted-state.json"
mv "$MERGED_EMPTY_CASE/interrupted-state.json" \
  "$MERGED_EMPTY_STATE/runs/$MERGED_EMPTY_RUN_ID/state.json"
chmod 600 "$MERGED_EMPTY_STATE/runs/$MERGED_EMPTY_RUN_ID/state.json"
rm -f "$MERGED_EMPTY_STATE/last-success.json" "$MERGED_EMPTY_PROOF"
mkdir "$MERGED_EMPTY_STATE/lock"
chmod 700 "$MERGED_EMPTY_STATE/lock"
if HOME="$MERGED_EMPTY_CASE/home" \
  XDG_STATE_HOME="$MERGED_EMPTY_CASE/state" \
  XDG_CONFIG_HOME="$MERGED_EMPTY_CASE/config" \
  XDG_CACHE_HOME="$MERGED_EMPTY_CASE/cache" \
  TMPDIR="$MERGED_EMPTY_CASE/tmp" \
  "$ROOT/scripts/rollback" --run "$MERGED_EMPTY_RUN_ID" \
  --approve "$MERGED_EMPTY_DIGEST" >/dev/null 2>&1; then
  fail "rollback bypassed an interrupted transaction lock"
fi
rmdir "$MERGED_EMPTY_STATE/lock"
HOME="$MERGED_EMPTY_CASE/home" \
  XDG_STATE_HOME="$MERGED_EMPTY_CASE/state" \
  XDG_CONFIG_HOME="$MERGED_EMPTY_CASE/config" \
  XDG_CACHE_HOME="$MERGED_EMPTY_CASE/cache" \
  TMPDIR="$MERGED_EMPTY_CASE/tmp" \
  "$ROOT/scripts/rollback" --run "$MERGED_EMPTY_RUN_ID" \
  --approve "$MERGED_EMPTY_DIGEST" >/dev/null
cmp -s "$MERGED_EMPTY_TARGET" "$MERGED_EMPTY_ORIGINAL" ||
  fail "manual rollback did not restore the pre-adoption target"
[ ! -e "$MERGED_EMPTY_PROOF" ] && [ ! -L "$MERGED_EMPTY_PROOF" ] ||
  fail "manual rollback did not remove a newly created proof"
jq -e '.status == "rolled_back"' \
  "$MERGED_EMPTY_STATE/runs/$MERGED_EMPTY_RUN_ID/state.json" >/dev/null ||
  fail "interrupted managed-section transaction was not marked rolled back"
pass "managed-section adoption rejects stale/replayed plans and recovers interruption"

MERGED_MATCH_CASE="$TEST_TMP/v16-merged-matching-update"
mkdir -p \
  "$MERGED_MATCH_CASE/home/.codex" \
  "$MERGED_MATCH_CASE/state" \
  "$MERGED_MATCH_CASE/config" \
  "$MERGED_MATCH_CASE/cache" \
  "$MERGED_MATCH_CASE/tmp"
MERGED_MATCH_TARGET="$MERGED_MATCH_CASE/home/.codex/AGENTS.md"
{
  printf 'matching-prefix\n%s\n' "$MARKER_BEGIN"
  cat "$EVIDENCE_DESIRED_REGION"
  printf '%s\nmatching-suffix\n' "$MARKER_END"
} >"$MERGED_MATCH_TARGET"
MERGED_MATCH_TARGET_BEFORE=$(digest_file "$MERGED_MATCH_TARGET")
MERGED_MATCH_PLAN="$MERGED_MATCH_CASE/adopt-plan.json"
HOME="$MERGED_MATCH_CASE/home" \
  XDG_STATE_HOME="$MERGED_MATCH_CASE/state" \
  XDG_CONFIG_HOME="$MERGED_MATCH_CASE/config" \
  XDG_CACHE_HOME="$MERGED_MATCH_CASE/cache" \
  TMPDIR="$MERGED_MATCH_CASE/tmp" \
  CODEX_ENV_CHEZMOI_BIN="$ROOT/tests/fixtures/bin/chezmoi" \
  "$TRANSACTION_PLAN" --json --for-apply \
  --profile "$ROOT/tests/fixtures/merged-profile.json" \
  --adopt global-agents >"$MERGED_MATCH_PLAN"
MERGED_MATCH_DIGEST=$(jq -r '.plan_digest' "$MERGED_MATCH_PLAN")
HOME="$MERGED_MATCH_CASE/home" \
  XDG_STATE_HOME="$MERGED_MATCH_CASE/state" \
  XDG_CONFIG_HOME="$MERGED_MATCH_CASE/config" \
  XDG_CACHE_HOME="$MERGED_MATCH_CASE/cache" \
  TMPDIR="$MERGED_MATCH_CASE/tmp" \
  CODEX_ENV_CHEZMOI_BIN="$ROOT/tests/fixtures/bin/chezmoi" \
  CODEX_ENV_DOCTOR_BIN=/usr/bin/true \
  "$TRANSACTION_APPLY" --plan "$MERGED_MATCH_PLAN" \
  --profile "$ROOT/tests/fixtures/merged-profile.json" \
  --approve "$MERGED_MATCH_DIGEST" >/dev/null
[ "$MERGED_MATCH_TARGET_BEFORE" = "$(digest_file "$MERGED_MATCH_TARGET")" ] ||
  fail "matching adoption rewrote an already desired target"
MERGED_MATCH_STATE="$MERGED_MATCH_CASE/state/codex-environment"
MERGED_MATCH_PROOF="$MERGED_MATCH_STATE/ownership/global-agents.json"
MERGED_MATCH_RUN_ID=$(jq -r '.run_id' \
  "$MERGED_MATCH_STATE/last-success.json")
jq -e '
  .resources[0].role == "managed-section-target" and
  .resources[0].write_required == false and
  .resources[0].pre_digest == .resources[0].applied_digest and
  .resources[1].role == "ownership-proof" and
  .resources[1].pre_exists == false
' "$MERGED_MATCH_STATE/backups/$MERGED_MATCH_RUN_ID/manifest.json" \
  >/dev/null || fail "matching adoption did not record a proof-only write"
MERGED_MATCH_PROOF_BASELINE="$MERGED_MATCH_CASE/proof-baseline.json"
MERGED_MATCH_TARGET_BASELINE="$MERGED_MATCH_CASE/target-baseline.md"
cp "$MERGED_MATCH_PROOF" "$MERGED_MATCH_PROOF_BASELINE"
cp "$MERGED_MATCH_TARGET" "$MERGED_MATCH_TARGET_BASELINE"
MERGED_MATCH_RUN_COUNT=$(find "$MERGED_MATCH_STATE/runs" \
  -mindepth 1 -type d -print | wc -l | tr -d ' ')

write_merged_match_plan() {
  merged_match_plan_output=$1
  HOME="$MERGED_MATCH_CASE/home" \
    XDG_STATE_HOME="$MERGED_MATCH_CASE/state" \
    XDG_CONFIG_HOME="$MERGED_MATCH_CASE/config" \
    XDG_CACHE_HOME="$MERGED_MATCH_CASE/cache" \
    TMPDIR="$MERGED_MATCH_CASE/tmp" \
    CODEX_ENV_CHEZMOI_BIN="$ROOT/tests/fixtures/bin/chezmoi" \
    "$TRANSACTION_PLAN" --json --for-apply \
    --profile "$ROOT/tests/fixtures/merged-profile.json" \
    >"$merged_match_plan_output"
}

jq '.adoption.matching_region_digest = ("sha256:" + ("b" * 64))' \
  "$MERGED_MATCH_PROOF_BASELINE" \
  >"$MERGED_MATCH_CASE/invalid-proof.json"
mv "$MERGED_MATCH_CASE/invalid-proof.json" "$MERGED_MATCH_PROOF"
chmod 600 "$MERGED_MATCH_PROOF"
MERGED_MATCH_INVALID_PLAN="$MERGED_MATCH_CASE/invalid-plan.json"
write_merged_match_plan "$MERGED_MATCH_INVALID_PLAN"
jq -e '
  .mutations.allowed == false and
  any(.resources[];
    .id == "global-agents" and
    .condition == "Conflict" and
    .write_allowed == false and
    .merge_evidence.proof.state == "invalid"
  )
' "$MERGED_MATCH_INVALID_PLAN" >/dev/null ||
  fail "cross-field-inconsistent ownership proof was not rejected"
MERGED_MATCH_INVALID_DIGEST=$(jq -r '.plan_digest' \
  "$MERGED_MATCH_INVALID_PLAN")
MERGED_MATCH_INVALID_PROOF_DIGEST=$(digest_file "$MERGED_MATCH_PROOF")
if HOME="$MERGED_MATCH_CASE/home" \
  XDG_STATE_HOME="$MERGED_MATCH_CASE/state" \
  XDG_CONFIG_HOME="$MERGED_MATCH_CASE/config" \
  XDG_CACHE_HOME="$MERGED_MATCH_CASE/cache" \
  TMPDIR="$MERGED_MATCH_CASE/tmp" \
  CODEX_ENV_CHEZMOI_BIN="$ROOT/tests/fixtures/bin/chezmoi" \
  CODEX_ENV_DOCTOR_BIN=/usr/bin/true \
  "$TRANSACTION_APPLY" --plan "$MERGED_MATCH_INVALID_PLAN" \
  --profile "$ROOT/tests/fixtures/merged-profile.json" \
  --approve "$MERGED_MATCH_INVALID_DIGEST" >/dev/null 2>&1; then
  fail "apply accepted an invalid ownership proof"
fi
[ "$MERGED_MATCH_INVALID_PROOF_DIGEST" = \
  "$(digest_file "$MERGED_MATCH_PROOF")" ] &&
  cmp -s "$MERGED_MATCH_TARGET" "$MERGED_MATCH_TARGET_BASELINE" ||
  fail "invalid proof denial changed target or proof"
[ "$MERGED_MATCH_RUN_COUNT" = "$(find "$MERGED_MATCH_STATE/runs" \
  -mindepth 1 -type d -print | wc -l | tr -d ' ')" ] ||
  fail "invalid proof denial created a new run"
cp "$MERGED_MATCH_PROOF_BASELINE" "$MERGED_MATCH_PROOF"
chmod 600 "$MERGED_MATCH_PROOF"

printf 'matching-prefix\n%s\nunapproved-region\n%s\nmatching-suffix\n' \
  "$MARKER_BEGIN" "$MARKER_END" >"$MERGED_MATCH_TARGET"
MERGED_MATCH_DRIFT_PLAN="$MERGED_MATCH_CASE/drift-plan.json"
write_merged_match_plan "$MERGED_MATCH_DRIFT_PLAN"
jq -e '
  .mutations.allowed == false and
  any(.resources[];
    .id == "global-agents" and
    .condition == "Conflict" and
    .write_allowed == false and
    .merge_evidence.proof.state == "drifted"
  )
' "$MERGED_MATCH_DRIFT_PLAN" >/dev/null ||
  fail "managed region drift was not rejected"
cp "$MERGED_MATCH_TARGET_BASELINE" "$MERGED_MATCH_TARGET"

chmod 644 "$MERGED_MATCH_PROOF"
MERGED_MATCH_UNSAFE_PLAN="$MERGED_MATCH_CASE/unsafe-plan.json"
write_merged_match_plan "$MERGED_MATCH_UNSAFE_PLAN"
jq -e '
  .mutations.allowed == false and
  any(.resources[];
    .id == "global-agents" and
    .condition == "Conflict" and
    .write_allowed == false and
    .merge_evidence.proof.state == "unsafe"
  )
' "$MERGED_MATCH_UNSAFE_PLAN" >/dev/null ||
  fail "unsafe ownership proof permissions were not rejected"
chmod 600 "$MERGED_MATCH_PROOF"
cmp -s "$MERGED_MATCH_PROOF" "$MERGED_MATCH_PROOF_BASELINE" &&
  cmp -s "$MERGED_MATCH_TARGET" "$MERGED_MATCH_TARGET_BASELINE" ||
  fail "proof-state negative plans changed managed files"
pass "invalid, drifted, and unsafe ownership proofs fail closed"

MERGED_MATCH_ADOPTION=$(jq -cS '.adoption' "$MERGED_MATCH_PROOF")
jq '.source_digest = ("sha256:" + ("a" * 64))' \
  "$MERGED_MATCH_PROOF" >"$MERGED_MATCH_CASE/stale-proof.json"
mv "$MERGED_MATCH_CASE/stale-proof.json" "$MERGED_MATCH_PROOF"
chmod 600 "$MERGED_MATCH_PROOF"
MERGED_UPDATE_PLAN="$MERGED_MATCH_CASE/update-plan.json"
HOME="$MERGED_MATCH_CASE/home" \
  XDG_STATE_HOME="$MERGED_MATCH_CASE/state" \
  XDG_CONFIG_HOME="$MERGED_MATCH_CASE/config" \
  XDG_CACHE_HOME="$MERGED_MATCH_CASE/cache" \
  TMPDIR="$MERGED_MATCH_CASE/tmp" \
  CODEX_ENV_CHEZMOI_BIN="$ROOT/tests/fixtures/bin/chezmoi" \
  "$TRANSACTION_PLAN" --json --for-apply \
  --profile "$ROOT/tests/fixtures/merged-profile.json" \
  >"$MERGED_UPDATE_PLAN"
MERGED_UPDATE_DIGEST=$(jq -r '.plan_digest' "$MERGED_UPDATE_PLAN")
jq -e '
  .mutations.allowed == true and
  any(.resources[];
    .id == "global-agents" and
    .condition == "Drifted" and
    .write_allowed == true and
    .merge_evidence.proof.state == "valid" and
    .merge_evidence.adoption.requested == false and
    .merge_evidence.adoption.basis == "existing-proof"
  )
' "$MERGED_UPDATE_PLAN" >/dev/null ||
  fail "active proof with stale source provenance was not updatable"
HOME="$MERGED_MATCH_CASE/home" \
  XDG_STATE_HOME="$MERGED_MATCH_CASE/state" \
  XDG_CONFIG_HOME="$MERGED_MATCH_CASE/config" \
  XDG_CACHE_HOME="$MERGED_MATCH_CASE/cache" \
  TMPDIR="$MERGED_MATCH_CASE/tmp" \
  CODEX_ENV_CHEZMOI_BIN="$ROOT/tests/fixtures/bin/chezmoi" \
  CODEX_ENV_DOCTOR_BIN=/usr/bin/true \
  "$TRANSACTION_APPLY" --plan "$MERGED_UPDATE_PLAN" \
  --profile "$ROOT/tests/fixtures/merged-profile.json" \
  --approve "$MERGED_UPDATE_DIGEST" >/dev/null
[ "$MERGED_MATCH_TARGET_BEFORE" = "$(digest_file "$MERGED_MATCH_TARGET")" ] ||
  fail "proof-only update rewrote the managed-section target"
[ "$MERGED_MATCH_ADOPTION" = \
  "$(jq -cS '.adoption' "$MERGED_MATCH_PROOF")" ] ||
  fail "proof update rewrote immutable first-adoption history"
[ "$(jq -r '.revision' "$MERGED_MATCH_PROOF")" = 1 ] ||
  fail "proof update did not increment its revision"
MERGED_UPDATE_SOURCE=$(jq -r '
  .resources[] | select(.id == "global-agents") | .source.digest
' "$MERGED_UPDATE_PLAN")
[ "$(jq -r '.source_digest' "$MERGED_MATCH_PROOF")" = \
  "$MERGED_UPDATE_SOURCE" ] ||
  fail "proof update did not bind current source provenance"
MERGED_UPDATE_RUN_ID=$(jq -r '.run_id' \
  "$MERGED_MATCH_STATE/last-success.json")
jq -e '
  .resources[0].write_required == false and
  .resources[1].role == "ownership-proof" and
  .resources[1].pre_exists == true and
  .resources[1].write_required == true
' "$MERGED_MATCH_STATE/backups/$MERGED_UPDATE_RUN_ID/manifest.json" \
  >/dev/null || fail "proof-only update backup membership is invalid"
HOME="$MERGED_MATCH_CASE/home" \
  XDG_STATE_HOME="$MERGED_MATCH_CASE/state" \
  XDG_CONFIG_HOME="$MERGED_MATCH_CASE/config" \
  XDG_CACHE_HOME="$MERGED_MATCH_CASE/cache" \
  TMPDIR="$MERGED_MATCH_CASE/tmp" \
  "$ROOT/scripts/rollback" --run "$MERGED_UPDATE_RUN_ID" \
  --approve "$MERGED_UPDATE_DIGEST" >/dev/null
[ "$MERGED_MATCH_TARGET_BEFORE" = "$(digest_file "$MERGED_MATCH_TARGET")" ] ||
  fail "proof-only rollback changed the target"
[ "$(jq -r '.source_digest' "$MERGED_MATCH_PROOF")" = \
  "sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa" ] ||
  fail "proof-only rollback did not restore prior proof provenance"
pass "matching adoption and proof-only update preserve target bytes and history"

MERGED_PROOF_FAIL_CASE="$TEST_TMP/v16-merged-proof-write-failure"
mkdir -p \
  "$MERGED_PROOF_FAIL_CASE/home/.codex" \
  "$MERGED_PROOF_FAIL_CASE/state/codex-environment/ownership" \
  "$MERGED_PROOF_FAIL_CASE/config" \
  "$MERGED_PROOF_FAIL_CASE/cache" \
  "$MERGED_PROOF_FAIL_CASE/tmp"
chmod 700 "$MERGED_PROOF_FAIL_CASE/state/codex-environment"
chmod 500 "$MERGED_PROOF_FAIL_CASE/state/codex-environment/ownership"
jq -n '
  {
    "$schema": "../schemas/state-metadata.schema.json",
    schema_version: 1,
    state_schema_version: 1,
    created_by_version: "1.6.0",
    updated_at: "2026-08-01T00:00:00Z"
  }
' >"$MERGED_PROOF_FAIL_CASE/state/codex-environment/state-metadata.json"
chmod 600 \
  "$MERGED_PROOF_FAIL_CASE/state/codex-environment/state-metadata.json"
MERGED_PROOF_FAIL_TARGET="$MERGED_PROOF_FAIL_CASE/home/.codex/AGENTS.md"
MERGED_PROOF_FAIL_ORIGINAL="$MERGED_PROOF_FAIL_CASE/original.md"
printf 'failure-prefix\n%s\n%s\nfailure-suffix\n' \
  "$MARKER_BEGIN" "$MARKER_END" >"$MERGED_PROOF_FAIL_TARGET"
cp "$MERGED_PROOF_FAIL_TARGET" "$MERGED_PROOF_FAIL_ORIGINAL"
MERGED_PROOF_FAIL_PLAN="$MERGED_PROOF_FAIL_CASE/plan.json"
HOME="$MERGED_PROOF_FAIL_CASE/home" \
  XDG_STATE_HOME="$MERGED_PROOF_FAIL_CASE/state" \
  XDG_CONFIG_HOME="$MERGED_PROOF_FAIL_CASE/config" \
  XDG_CACHE_HOME="$MERGED_PROOF_FAIL_CASE/cache" \
  TMPDIR="$MERGED_PROOF_FAIL_CASE/tmp" \
  CODEX_ENV_CHEZMOI_BIN="$ROOT/tests/fixtures/bin/chezmoi" \
  "$TRANSACTION_PLAN" --json --for-apply \
  --profile "$ROOT/tests/fixtures/merged-profile.json" \
  --adopt global-agents >"$MERGED_PROOF_FAIL_PLAN"
MERGED_PROOF_FAIL_DIGEST=$(jq -r '.plan_digest' \
  "$MERGED_PROOF_FAIL_PLAN")
MERGED_PROOF_FAIL_LOG="$MERGED_PROOF_FAIL_CASE/apply.log"
if HOME="$MERGED_PROOF_FAIL_CASE/home" \
  XDG_STATE_HOME="$MERGED_PROOF_FAIL_CASE/state" \
  XDG_CONFIG_HOME="$MERGED_PROOF_FAIL_CASE/config" \
  XDG_CACHE_HOME="$MERGED_PROOF_FAIL_CASE/cache" \
  TMPDIR="$MERGED_PROOF_FAIL_CASE/tmp" \
  CODEX_ENV_CHEZMOI_BIN="$ROOT/tests/fixtures/bin/chezmoi" \
  CODEX_ENV_DOCTOR_BIN=/usr/bin/true \
  "$TRANSACTION_APPLY" --plan "$MERGED_PROOF_FAIL_PLAN" \
  --profile "$ROOT/tests/fixtures/merged-profile.json" \
  --approve "$MERGED_PROOF_FAIL_DIGEST" >"$MERGED_PROOF_FAIL_LOG" 2>&1; then
  fail "apply succeeded when ownership proof directory was read-only"
fi
cmp -s "$MERGED_PROOF_FAIL_TARGET" "$MERGED_PROOF_FAIL_ORIGINAL" ||
  fail "proof write failure did not roll back the already written target"
[ ! -e "$MERGED_PROOF_FAIL_CASE/state/codex-environment/ownership/global-agents.json" ] ||
  fail "proof write failure left an ownership proof"
[ -d "$MERGED_PROOF_FAIL_CASE/state/codex-environment/runs" ] || {
  sed -n '1,120p' "$MERGED_PROOF_FAIL_LOG" >&2
  fail "proof write failure occurred before a recoverable run was created"
}
MERGED_PROOF_FAIL_RUN_STATE=$(find \
  "$MERGED_PROOF_FAIL_CASE/state/codex-environment/runs" \
  -name state.json -type f -print -quit)
[ -n "$MERGED_PROOF_FAIL_RUN_STATE" ] ||
  fail "proof write failure did not leave a recoverable run record"
jq -e '.status == "rolled_back"' "$MERGED_PROOF_FAIL_RUN_STATE" \
  >/dev/null || fail "proof write failure did not record automatic rollback"
pass "proof install failure automatically rolls back the preceding target write"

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
  .current.version == "1.8.1" and
  .candidate.version == "1.8.1" and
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
printf '%s\n' "$V10_UPDATE" | grep -E '/User[s]/|/Volume[s]/' >/dev/null 2>&1 &&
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
  "$CANDIDATE/docs/adr" \
  "$CANDIDATE/scripts/lib" \
  "$CANDIDATE/chezmoi/dot_codex" \
  "$CANDIDATE/chezmoi/dot_codex/agents" \
  "$CANDIDATE/templates"
cp "$ROOT/VERSION" "$CANDIDATE/VERSION"
cp "$ROOT/Brewfile" "$CANDIDATE/Brewfile"
cp "$ROOT/docs/architecture.md" "$CANDIDATE/docs/architecture.md"
cp "$ROOT/docs/releases.md" "$CANDIDATE/docs/releases.md"
cp "$ROOT/docs/new-mac-agent-setup-packet.md" \
  "$CANDIDATE/docs/new-mac-agent-setup-packet.md"
cp "$ROOT/docs/adr/0010-managed-section-ownership-proof-v2.md" \
  "$CANDIDATE/docs/adr/0010-managed-section-ownership-proof-v2.md"
cp "$ROOT/docs/adr/0011-audit-only-resource-admission.md" \
  "$CANDIDATE/docs/adr/0011-audit-only-resource-admission.md"
cp "$ROOT/docs/adr/0012-bounded-root-mcp-admission.md" \
  "$CANDIDATE/docs/adr/0012-bounded-root-mcp-admission.md"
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
cp "$ROOT/manifests/resource-admission.json" \
  "$CANDIDATE/manifests/resource-admission.json"
cp "$ROOT/manifests/mcp-admission.json" \
  "$CANDIDATE/manifests/mcp-admission.json"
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
cp "$ROOT/chezmoi/dot_codex/agents/default.toml.tmpl" \
  "$CANDIDATE/chezmoi/dot_codex/agents/default.toml.tmpl"
cp "$ROOT/templates/deep-research-request.md" \
  "$CANDIDATE/templates/deep-research-request.md"
cp "$ROOT/templates/advisory-request.md" \
  "$CANDIDATE/templates/advisory-request.md"
cp -R "$ROOT/skills" "$CANDIDATE/"
cp "$ROOT/scripts/plan" "$CANDIDATE/scripts/plan"
cp "$ROOT/scripts/codex-environment" "$CANDIDATE/scripts/codex-environment"
cp "$ROOT/scripts/advisor-runtime" "$CANDIDATE/scripts/advisor-runtime"
cp "$ROOT/scripts/resource-admission" "$CANDIDATE/scripts/resource-admission"
cp "$ROOT/scripts/mcp-admission" "$CANDIDATE/scripts/mcp-admission"
for candidate_script in \
  bootstrap \
  inventory \
  apply \
  rollback \
  update \
  migrate-state \
  doctor \
  skill-audit \
  release-check \
  release-smoke; do
  cp "$ROOT/scripts/$candidate_script" \
    "$CANDIDATE/scripts/$candidate_script"
done
cp "$ROOT/scripts/lib/common.sh" \
  "$CANDIDATE/scripts/lib/common.sh"
cp "$ROOT/scripts/lib/managed-section.sh" \
  "$CANDIDATE/scripts/lib/managed-section.sh"
cp "$ROOT/scripts/lib/transaction.sh" \
  "$CANDIDATE/scripts/lib/transaction.sh"
cp "$ROOT/scripts/lib/ownership-proof.sh" \
  "$CANDIDATE/scripts/lib/ownership-proof.sh"
for candidate_schema in \
  environment-contract.schema.json \
  skill-manifest.schema.json \
  profile.schema.json \
  plan.schema.json \
  inventory.schema.json \
  backup-manifest.schema.json \
  backup-manifest-v2.schema.json \
  run-state.schema.json \
  last-success.schema.json \
  compatibility.schema.json \
  research-contract.schema.json \
  advisor-contract.schema.json \
  advisor-runtime.schema.json \
  advisor-request-state.schema.json \
  resource-admission-contract.schema.json \
  mcp-admission-contract.schema.json \
  mcp-admission-lease.schema.json \
  migration-registry.schema.json \
  update-report.schema.json \
  migration-report.schema.json \
  state-metadata.schema.json \
  managed-section-ownership.schema.json \
  managed-section-ownership-v2.schema.json; do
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
  .current.version == "1.8.1" and
  .candidate.version == "1.8.1" and
  .condition == "Blocked" and
  .action == "blocked" and
  .explanation.risk == "high"
' "$V10_CASE/same-version-drift.json" >/dev/null ||
  fail "same-version drift was not reported as an immutable release conflict"
cp "$ROOT/manifests/skills.json" \
  "$CANDIDATE/manifests/skills.json"
pass "same-version release input drift fails closed"

printf '1.8.2\n' >"$CANDIDATE/VERSION"
jq '.contract_version = "1.8.2"' \
  "$CANDIDATE/manifests/environment.json" \
  >"$CANDIDATE/manifests/environment.next.json"
mv "$CANDIDATE/manifests/environment.next.json" \
  "$CANDIDATE/manifests/environment.json"
jq '
  .tool_version = "1.8.2" |
  .contract_version = "1.8.2"
' "$CANDIDATE/manifests/compatibility.json" \
  >"$CANDIDATE/manifests/compatibility.next.json"
mv "$CANDIDATE/manifests/compatibility.next.json" \
  "$CANDIDATE/manifests/compatibility.json"
jq '.contract_version = "1.8.2"' \
  "$CANDIDATE/manifests/research.json" \
  >"$CANDIDATE/manifests/research.next.json"
mv "$CANDIDATE/manifests/research.next.json" \
  "$CANDIDATE/manifests/research.json"
jq '.contract_version = "1.8.2"' \
  "$CANDIDATE/manifests/advisor.json" \
  >"$CANDIDATE/manifests/advisor.next.json"
mv "$CANDIDATE/manifests/advisor.next.json" \
  "$CANDIDATE/manifests/advisor.json"
jq '.contract_version = "1.8.2"' \
  "$CANDIDATE/manifests/advisor-runtime.json" \
  >"$CANDIDATE/manifests/advisor-runtime.next.json"
mv "$CANDIDATE/manifests/advisor-runtime.next.json" \
  "$CANDIDATE/manifests/advisor-runtime.json"
jq '.contract_version = "1.8.2"' \
  "$CANDIDATE/manifests/resource-admission.json" \
  >"$CANDIDATE/manifests/resource-admission.next.json"
mv "$CANDIDATE/manifests/resource-admission.next.json" \
  "$CANDIDATE/manifests/resource-admission.json"
jq '.contract_version = "1.8.2"' \
  "$CANDIDATE/manifests/mcp-admission.json" \
  >"$CANDIDATE/manifests/mcp-admission.next.json"
mv "$CANDIDATE/manifests/mcp-admission.next.json" \
  "$CANDIDATE/manifests/mcp-admission.json"
CANDIDATE_UPDATE=$(
  HOME="$V10_CASE/home" \
    XDG_STATE_HOME="$V10_CASE/state" \
    XDG_CONFIG_HOME="$V10_CASE/config" \
    XDG_CACHE_HOME="$V10_CASE/cache" \
    TMPDIR="$V10_CASE/tmp" \
    "$ROOT/scripts/update" --check --candidate "$CANDIDATE" --json
)
printf '%s\n' "$CANDIDATE_UPDATE" | jq -e '
  .current.version == "1.8.1" and
  .candidate.version == "1.8.2" and
  .condition == "Ready" and
  .action == "upgrade" and
  .state.compatible == true
' >/dev/null || fail "newer compatible candidate was not identified"
printf '%s\n' "$CANDIDATE_UPDATE" | grep -F "$CANDIDATE" >/dev/null 2>&1 &&
  fail "candidate update report leaked its local source path"
pass "explicit newer local candidate is reported without self-updating"

cp "$CANDIDATE/docs/architecture.md" \
  "$CANDIDATE/docs/architecture.clean"
printf '%s%s\n' 'sk-' 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa' \
  >>"$CANDIDATE/docs/architecture.md"
if HOME="$V10_CASE/home" \
  XDG_STATE_HOME="$V10_CASE/state" \
  XDG_CONFIG_HOME="$V10_CASE/config" \
  XDG_CACHE_HOME="$V10_CASE/cache" \
  TMPDIR="$V10_CASE/tmp" \
  "$ROOT/scripts/update" --check --candidate "$CANDIDATE" --json \
  >/dev/null 2>&1; then
  fail "update accepted credential-like content in a candidate release"
fi
mv "$CANDIDATE/docs/architecture.clean" \
  "$CANDIDATE/docs/architecture.md"
pass "candidate release validation rejects credential-like content"

printf 'unreadable release input\n' \
  >"$CANDIDATE/docs/unreadable-input.txt"
chmod 000 "$CANDIDATE/docs/unreadable-input.txt"
if HOME="$V10_CASE/home" \
  XDG_STATE_HOME="$V10_CASE/state" \
  XDG_CONFIG_HOME="$V10_CASE/config" \
  XDG_CACHE_HOME="$V10_CASE/cache" \
  TMPDIR="$V10_CASE/tmp" \
  "$ROOT/scripts/update" --check --candidate "$CANDIDATE" --json \
  >/dev/null 2>&1; then
  fail "update treated an unreadable candidate file as clean"
fi
chmod 600 "$CANDIDATE/docs/unreadable-input.txt"
rm -f "$CANDIDATE/docs/unreadable-input.txt"
pass "candidate release validation fails closed on scan errors"

mv "$CANDIDATE/docs/adr/0010-managed-section-ownership-proof-v2.md" \
  "$CANDIDATE/docs/adr/0010-managed-section-ownership-proof-v2.missing"
if HOME="$V10_CASE/home" \
  XDG_STATE_HOME="$V10_CASE/state" \
  XDG_CONFIG_HOME="$V10_CASE/config" \
  XDG_CACHE_HOME="$V10_CASE/cache" \
  TMPDIR="$V10_CASE/tmp" \
  "$ROOT/scripts/update" --check --candidate "$CANDIDATE" --json \
  >/dev/null 2>&1; then
  fail "update accepted a candidate without the managed-section authority ADR"
fi
mv "$CANDIDATE/docs/adr/0010-managed-section-ownership-proof-v2.missing" \
  "$CANDIDATE/docs/adr/0010-managed-section-ownership-proof-v2.md"
pass "candidate release validation binds managed-section authority docs"

jq '.["$defs"]["matching-adoption"].properties.basis.const = "unknown"' \
  "$CANDIDATE/schemas/managed-section-ownership-v2.schema.json" \
  >"$CANDIDATE/schemas/managed-section-ownership-v2.invalid.json"
mv "$CANDIDATE/schemas/managed-section-ownership-v2.invalid.json" \
  "$CANDIDATE/schemas/managed-section-ownership-v2.schema.json"
if HOME="$V10_CASE/home" \
  XDG_STATE_HOME="$V10_CASE/state" \
  XDG_CONFIG_HOME="$V10_CASE/config" \
  XDG_CACHE_HOME="$V10_CASE/cache" \
  TMPDIR="$V10_CASE/tmp" \
  "$ROOT/scripts/update" --check --candidate "$CANDIDATE" --json \
  >/dev/null 2>&1; then
  fail "update accepted an invalid managed-section ownership proof v2 schema"
fi
cp "$ROOT/schemas/managed-section-ownership-v2.schema.json" \
  "$CANDIDATE/schemas/managed-section-ownership-v2.schema.json"
pass "candidate release validation binds the ownership proof v2 contract"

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

jq '.runtime.enforces_hook_decision = true' \
  "$CANDIDATE/manifests/resource-admission.json" \
  >"$CANDIDATE/manifests/resource-admission.invalid.json"
mv "$CANDIDATE/manifests/resource-admission.invalid.json" \
  "$CANDIDATE/manifests/resource-admission.json"
if HOME="$V10_CASE/home" \
  XDG_STATE_HOME="$V10_CASE/state" \
  XDG_CONFIG_HOME="$V10_CASE/config" \
  XDG_CACHE_HOME="$V10_CASE/cache" \
  TMPDIR="$V10_CASE/tmp" \
  "$ROOT/scripts/update" --check --candidate "$CANDIDATE" --json \
  >/dev/null 2>&1; then
  fail "update accepted an enforcing resource-admission contract"
fi
jq '.runtime.enforces_hook_decision = false' \
  "$CANDIDATE/manifests/resource-admission.json" \
  >"$CANDIDATE/manifests/resource-admission.next.json"
mv "$CANDIDATE/manifests/resource-admission.next.json" \
  "$CANDIDATE/manifests/resource-admission.json"
pass "candidate release validation keeps resource admission audit-only"

mv "$CANDIDATE/scripts/resource-admission" \
  "$CANDIDATE/scripts/resource-admission.missing"
if HOME="$V10_CASE/home" \
  XDG_STATE_HOME="$V10_CASE/state" \
  XDG_CONFIG_HOME="$V10_CASE/config" \
  XDG_CACHE_HOME="$V10_CASE/cache" \
  TMPDIR="$V10_CASE/tmp" \
  "$ROOT/scripts/update" --check --candidate "$CANDIDATE" --json \
  >/dev/null 2>&1; then
  fail "update accepted a candidate without resource admission command"
fi
mv "$CANDIDATE/scripts/resource-admission.missing" \
  "$CANDIDATE/scripts/resource-admission"
pass "candidate release validation binds the resource admission command"

jq '.runtime.kills_processes = true' \
  "$CANDIDATE/manifests/mcp-admission.json" \
  >"$CANDIDATE/manifests/mcp-admission.invalid.json"
mv "$CANDIDATE/manifests/mcp-admission.invalid.json" \
  "$CANDIDATE/manifests/mcp-admission.json"
if HOME="$V10_CASE/home" \
  XDG_STATE_HOME="$V10_CASE/state" \
  XDG_CONFIG_HOME="$V10_CASE/config" \
  XDG_CACHE_HOME="$V10_CASE/cache" \
  TMPDIR="$V10_CASE/tmp" \
  "$ROOT/scripts/update" --check --candidate "$CANDIDATE" --json \
  >/dev/null 2>&1; then
  fail "update accepted MCP admission authority to terminate processes"
fi
jq '.runtime.kills_processes = false' \
  "$CANDIDATE/manifests/mcp-admission.json" \
  >"$CANDIDATE/manifests/mcp-admission.next.json"
mv "$CANDIDATE/manifests/mcp-admission.next.json" \
  "$CANDIDATE/manifests/mcp-admission.json"
pass "candidate release validation keeps MCP admission non-destructive"

mv "$CANDIDATE/scripts/mcp-admission" \
  "$CANDIDATE/scripts/mcp-admission.missing"
if HOME="$V10_CASE/home" \
  XDG_STATE_HOME="$V10_CASE/state" \
  XDG_CONFIG_HOME="$V10_CASE/config" \
  XDG_CACHE_HOME="$V10_CASE/cache" \
  TMPDIR="$V10_CASE/tmp" \
  "$ROOT/scripts/update" --check --candidate "$CANDIDATE" --json \
  >/dev/null 2>&1; then
  fail "update accepted a candidate without MCP admission command"
fi
mv "$CANDIDATE/scripts/mcp-admission.missing" \
  "$CANDIDATE/scripts/mcp-admission"
pass "candidate release validation binds the MCP admission command"

mv "$CANDIDATE/scripts/release-smoke" \
  "$CANDIDATE/scripts/release-smoke.missing"
if HOME="$V10_CASE/home" \
  XDG_STATE_HOME="$V10_CASE/state" \
  XDG_CONFIG_HOME="$V10_CASE/config" \
  XDG_CACHE_HOME="$V10_CASE/cache" \
  TMPDIR="$V10_CASE/tmp" \
  "$ROOT/scripts/update" --check --candidate "$CANDIDATE" --json \
  >/dev/null 2>&1; then
  fail "update accepted a candidate without its release smoke command"
fi
mv "$CANDIDATE/scripts/release-smoke.missing" \
  "$CANDIDATE/scripts/release-smoke"
pass "candidate release validation binds the release smoke command"

chmod -x "$CANDIDATE/scripts/release-smoke"
if HOME="$V10_CASE/home" \
  XDG_STATE_HOME="$V10_CASE/state" \
  XDG_CONFIG_HOME="$V10_CASE/config" \
  XDG_CACHE_HOME="$V10_CASE/cache" \
  TMPDIR="$V10_CASE/tmp" \
  "$ROOT/scripts/update" --check --candidate "$CANDIDATE" --json \
  >/dev/null 2>&1; then
  fail "update accepted a non-executable release smoke command"
fi
chmod +x "$CANDIDATE/scripts/release-smoke"
pass "candidate release validation binds command executable modes"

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

RELEASE_SMOKE_VERSION=$(sed -n '1p' "$ROOT/VERSION")
RELEASE_SMOKE_ROOT="codex-environment-$RELEASE_SMOKE_VERSION"
RELEASE_SMOKE_STAGE="$TEST_TMP/release-smoke-stage"
RELEASE_SMOKE_TREE="$RELEASE_SMOKE_STAGE/$RELEASE_SMOKE_ROOT"
RELEASE_SMOKE_FILES="$TEST_TMP/release-smoke-files"
RELEASE_SMOKE_SOURCE_TAR="$TEST_TMP/release-smoke-source.tar"
RELEASE_SMOKE_ARCHIVE="$TEST_TMP/$RELEASE_SMOKE_ROOT.tar.gz"
mkdir -p "$RELEASE_SMOKE_TREE"
git -C "$ROOT" ls-files -z >"$RELEASE_SMOKE_FILES"
for release_smoke_source in \
  scripts/release-smoke \
  scripts/resource-admission \
  scripts/mcp-admission \
  scripts/lib/ownership-proof.sh \
  manifests/resource-admission.json \
  manifests/mcp-admission.json \
  schemas/backup-manifest-v2.schema.json \
  schemas/managed-section-ownership-v2.schema.json \
  schemas/resource-admission-contract.schema.json \
  schemas/mcp-admission-contract.schema.json \
  schemas/mcp-admission-lease.schema.json \
  docs/adr/0010-managed-section-ownership-proof-v2.md \
  docs/adr/0011-audit-only-resource-admission.md \
  docs/adr/0012-bounded-root-mcp-admission.md \
  docs/new-mac-agent-setup-packet.md \
  skills/codex/chatgpt-pro-advisor-router/references/manual-setup-package.md \
  skills/codex/chatgpt-pro-advisor-router/SKILL.md \
  skills/codex/codex-local-doctor/SKILL.md \
  skills/codex/codex-local-doctor/scripts/doctor.py \
  skills/codex/lessons-capture/SKILL.md \
  skills/codex/repo-analyze/SKILL.md \
  skills/codex/review-gate/SKILL.md \
  skills/codex/seq-deep-interview/SKILL.md \
  skills/codex/seq-execute/SKILL.md \
  skills/codex/seq-ralplan/SKILL.md \
  skills/codex/systematic-debugging/SKILL.md \
  skills/codex/systematic-debugging/condition-based-waiting-example.ts \
  skills/codex/systematic-debugging/condition-based-waiting.md \
  skills/codex/systematic-debugging/defense-in-depth.md \
  skills/codex/systematic-debugging/find-polluter.sh \
  skills/codex/systematic-debugging/root-cause-tracing.md \
  skills/codex/verification-before-completion/SKILL.md; do
  if ! git -C "$ROOT" ls-files --error-unmatch \
    "$release_smoke_source" >/dev/null 2>&1; then
    printf '%s\0' "$release_smoke_source" >>"$RELEASE_SMOKE_FILES"
  fi
done
(
  CDPATH= cd -P -- "$ROOT"
  tar -cf "$RELEASE_SMOKE_SOURCE_TAR" \
    --null -T "$RELEASE_SMOKE_FILES"
)
tar -xf "$RELEASE_SMOKE_SOURCE_TAR" -C "$RELEASE_SMOKE_TREE"
tar -czf "$RELEASE_SMOKE_ARCHIVE" \
  -C "$RELEASE_SMOKE_STAGE" "$RELEASE_SMOKE_ROOT"
RELEASE_SMOKE_OUTPUT=$(
  "$ROOT/scripts/release-smoke" \
    --archive "$RELEASE_SMOKE_ARCHIVE" \
    --version "$RELEASE_SMOKE_VERSION"
)
[ "$RELEASE_SMOKE_OUTPUT" = \
  "RELEASE-SMOKE passed version=$RELEASE_SMOKE_VERSION" ] ||
  fail "release archive consumer smoke did not report success"
pass "release archive works from an isolated consumer environment"

MISSING_PAYLOAD_ARCHIVE="$TEST_TMP/release-smoke-missing-payload.tar.gz"
mv "$RELEASE_SMOKE_TREE/scripts/lib/ownership-proof.sh" \
  "$RELEASE_SMOKE_TREE/scripts/lib/ownership-proof.sh.missing"
tar -czf "$MISSING_PAYLOAD_ARCHIVE" \
  -C "$RELEASE_SMOKE_STAGE" "$RELEASE_SMOKE_ROOT"
mv "$RELEASE_SMOKE_TREE/scripts/lib/ownership-proof.sh.missing" \
  "$RELEASE_SMOKE_TREE/scripts/lib/ownership-proof.sh"
if "$ROOT/scripts/release-smoke" \
  --archive "$MISSING_PAYLOAD_ARCHIVE" \
  --version "$RELEASE_SMOKE_VERSION" >/dev/null 2>&1; then
  fail "release smoke accepted an archive without the ownership-proof driver"
fi
pass "release archive consumer smoke binds the proof-gated payload"

SENSITIVE_SMOKE_ARCHIVE="$TEST_TMP/release-smoke-sensitive.tar.gz"
cp "$RELEASE_SMOKE_TREE/docs/architecture.md" \
  "$TEST_TMP/release-smoke-architecture.clean"
printf '%s%s\n' 'sk-' 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb' \
  >>"$RELEASE_SMOKE_TREE/docs/architecture.md"
tar -czf "$SENSITIVE_SMOKE_ARCHIVE" \
  -C "$RELEASE_SMOKE_STAGE" "$RELEASE_SMOKE_ROOT"
mv "$TEST_TMP/release-smoke-architecture.clean" \
  "$RELEASE_SMOKE_TREE/docs/architecture.md"
if "$ROOT/scripts/release-smoke" \
  --archive "$SENSITIVE_SMOKE_ARCHIVE" \
  --version "$RELEASE_SMOKE_VERSION" >/dev/null 2>&1; then
  fail "release smoke accepted credential-like content in the archive"
fi
pass "release archive consumer smoke rejects credential-like content"

UNSAFE_SMOKE_STAGE="$TEST_TMP/release-smoke-unsafe"
UNSAFE_SMOKE_ARCHIVE="$TEST_TMP/release-smoke-unsafe.tar.gz"
mkdir -p "$UNSAFE_SMOKE_STAGE/wrong-package-root"
printf 'unsafe package root\n' \
  >"$UNSAFE_SMOKE_STAGE/wrong-package-root/README"
tar -czf "$UNSAFE_SMOKE_ARCHIVE" \
  -C "$UNSAFE_SMOKE_STAGE" wrong-package-root
if "$ROOT/scripts/release-smoke" \
  --archive "$UNSAFE_SMOKE_ARCHIVE" \
  --version "$RELEASE_SMOKE_VERSION" >/dev/null 2>&1; then
  fail "release smoke accepted an archive outside the expected package root"
fi
pass "release archive consumer smoke rejects an unsafe package root"

UNSAFE_LINK_STAGE="$TEST_TMP/release-smoke-unsafe-link"
UNSAFE_LINK_ARCHIVE="$TEST_TMP/release-smoke-unsafe-link.tar.gz"
mkdir -p "$UNSAFE_LINK_STAGE/$RELEASE_SMOKE_ROOT"
ln -s /tmp "$UNSAFE_LINK_STAGE/$RELEASE_SMOKE_ROOT/unsafe-link"
tar -czf "$UNSAFE_LINK_ARCHIVE" \
  -C "$UNSAFE_LINK_STAGE" "$RELEASE_SMOKE_ROOT"
if "$ROOT/scripts/release-smoke" \
  --archive "$UNSAFE_LINK_ARCHIVE" \
  --version "$RELEASE_SMOKE_VERSION" >/dev/null 2>&1; then
  fail "release smoke accepted an archive containing a symbolic link"
fi
pass "release archive consumer smoke rejects symbolic-link members"

RELEASE_OUTPUT="$TEST_TMP/release-should-not-exist"
if "$ROOT/scripts/release-check" \
  --tag v0.0.0 --output "$RELEASE_OUTPUT" >/dev/null 2>&1; then
  fail "release check accepted an unverified tag"
fi
[ ! -e "$RELEASE_OUTPUT" ] ||
  fail "failed release check created output assets"
pass "release packaging fails closed before an immutable tagged Git tree exists"

printf 'All tests passed.\n'
