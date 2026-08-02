#!/bin/sh
set -eu

TEST_DIR=$(CDPATH= cd -P -- "$(dirname -- "$0")" && pwd)
ROOT=$(CDPATH= cd -P -- "$TEST_DIR/.." && pwd)
MCP_TEST_TMP=$(mktemp -d "${TMPDIR:-/tmp}/codex-environment-mcp-test.XXXXXX")
MCP_TEST_PIDS=

mcp_test_cleanup() {
  mcp_test_status=$?
  trap - 0 HUP INT TERM
  for mcp_test_pid in $MCP_TEST_PIDS; do
    kill "$mcp_test_pid" 2>/dev/null || :
  done
  for mcp_test_pid in $MCP_TEST_PIDS; do
    wait "$mcp_test_pid" 2>/dev/null || :
  done
  rm -rf "$MCP_TEST_TMP"
  exit "$mcp_test_status"
}

trap mcp_test_cleanup 0
trap 'exit 130' HUP INT TERM

pass() {
  printf 'PASS %s\n' "$*"
}

fail() {
  printf 'FAIL %s\n' "$*" >&2
  exit 1
}

run_fixture() {
  fixture_state=$1
  fixture_memory=$2
  fixture_swap=$3
  shift 3
  HOME="$MCP_TEST_TMP/home" \
    XDG_STATE_HOME="$fixture_state" \
    TMPDIR="$MCP_TEST_TMP/tmp" \
    CODEX_ENV_ADMISSION_TEST_MODE=1 \
    CODEX_ENV_ADMISSION_TEST_MEMORY_FREE_PERCENT="$fixture_memory" \
    CODEX_ENV_ADMISSION_TEST_LOAD_1=2 \
    CODEX_ENV_ADMISSION_TEST_CPU_COUNT=10 \
    CODEX_ENV_ADMISSION_TEST_SWAP_TO_PHYSICAL_PERCENT="$fixture_swap" \
    CODEX_ENV_ADMISSION_TEST_HIGH_COST_MCP_PROCESSES=0 \
    CODEX_ENV_MCP_ADMISSION_TEST_OBSERVED_NODE_REPL="${MCP_TEST_OBSERVED_NODE_REPL:-0}" \
    CODEX_ENV_MCP_ADMISSION_TEST_OBSERVED_CODEGRAPH="${MCP_TEST_OBSERVED_CODEGRAPH:-0}" \
    CODEX_ENV_MCP_ADMISSION_TEST_UNMANAGED_NODE_REPL="${MCP_TEST_UNMANAGED_NODE_REPL:-0}" \
    CODEX_ENV_MCP_ADMISSION_TEST_UNMANAGED_CODEGRAPH="${MCP_TEST_UNMANAGED_CODEGRAPH:-0}" \
    "$@"
}

wait_for_count() {
  wait_dir=$1
  wait_expected=$2
  wait_attempt=0
  while [ "$wait_attempt" -lt 100 ]; do
    wait_actual=$(find "$wait_dir" -type f -print 2>/dev/null |
      wc -l | tr -d ' ')
    [ "$wait_actual" -ge "$wait_expected" ] && return 0
    wait_attempt=$((wait_attempt + 1))
    sleep 0.05
  done
  return 1
}

mkdir -p "$MCP_TEST_TMP/home" "$MCP_TEST_TMP/tmp"
MCP_BACKEND="$MCP_TEST_TMP/backend"
printf '%s\n' \
  '#!/bin/sh' \
  'set -eu' \
  'marker=$1' \
  'stop_file=$2' \
  ': >"$marker"' \
  'attempt=0' \
  'while [ ! -e "$stop_file" ] && [ "$attempt" -lt 200 ]; do' \
  '  attempt=$((attempt + 1))' \
  '  sleep 0.05' \
  'done' >"$MCP_BACKEND"
chmod 755 "$MCP_BACKEND"

STATUS_STATE="$MCP_TEST_TMP/status-state"
MCP_TEST_OBSERVED_NODE_REPL=1
MCP_TEST_OBSERVED_CODEGRAPH=0
MCP_TEST_UNMANAGED_NODE_REPL=1
MCP_TEST_UNMANAGED_CODEGRAPH=0
STATUS_JSON=$(run_fixture "$STATUS_STATE" 50 80 \
  "$ROOT/scripts/mcp-admission" status --json)
unset MCP_TEST_OBSERVED_NODE_REPL MCP_TEST_OBSERVED_CODEGRAPH \
  MCP_TEST_UNMANAGED_NODE_REPL MCP_TEST_UNMANAGED_CODEGRAPH
printf '%s\n' "$STATUS_JSON" | jq -e '
  .enforcement == true and
  .enforcement_scope == {
    configured_stdio_launches: "wrapped-only",
    chatgpt_app_code_mode_host_node_repl: "observe-only"
  } and
  .resource.state == "GREEN" and
  (.resource.reasons | index("swap-to-physical-very-high-diagnostic")) != null and
  .limits == {node_repl: 2, codegraph: 1} and
  .leases.storage_status == "absent" and
  .observed_processes == {
    probe_status: "available",
    active: {node_repl: 1, codegraph: 0},
    unmanaged: {node_repl: 1, codegraph: 0}
  } and
  .mutation == false
' >/dev/null || fail "MCP admission status did not preserve diagnostic-only swap"
[ ! -e "$STATUS_STATE/codex-environment" ] ||
  fail "MCP admission status created persistent state"
pass "MCP admission status is read-only and swap is diagnostic-only"

UNAVAILABLE_STATE="$MCP_TEST_TMP/unavailable-observation-state"
MCP_TEST_OBSERVED_NODE_REPL=unavailable
MCP_TEST_OBSERVED_CODEGRAPH=unavailable
MCP_TEST_UNMANAGED_NODE_REPL=unavailable
MCP_TEST_UNMANAGED_CODEGRAPH=unavailable
UNAVAILABLE_JSON=$(run_fixture "$UNAVAILABLE_STATE" 50 0 \
  "$ROOT/scripts/mcp-admission" status --json)
unset MCP_TEST_OBSERVED_NODE_REPL MCP_TEST_OBSERVED_CODEGRAPH \
  MCP_TEST_UNMANAGED_NODE_REPL MCP_TEST_UNMANAGED_CODEGRAPH
printf '%s\n' "$UNAVAILABLE_JSON" | jq -e '
  .enforcement == true and
  .observed_processes == {
    probe_status: "unavailable",
    active: {node_repl: null, codegraph: null},
    unmanaged: {node_repl: null, codegraph: null}
  }
' >/dev/null || fail "unavailable process observation changed enforcement status"
[ ! -e "$UNAVAILABLE_STATE/codex-environment" ] ||
  fail "unavailable observation status created persistent state"
pass "process observation is best-effort and status remains read-only"

GREEN_STATE="$MCP_TEST_TMP/green-state"
GREEN_MARKERS="$MCP_TEST_TMP/green-markers"
GREEN_RESULTS="$MCP_TEST_TMP/green-results"
GREEN_STOP="$MCP_TEST_TMP/green-stop"
mkdir -p "$GREEN_MARKERS" "$GREEN_RESULTS"
for green_index in 1 2 3; do
  (
    if run_fixture "$GREEN_STATE" 50 0 \
      "$ROOT/scripts/mcp-admission" run --server node_repl -- \
      "$MCP_BACKEND" "$GREEN_MARKERS/$green_index" "$GREEN_STOP"; then
      green_status=0
    else
      green_status=$?
    fi
    printf '%s\n' "$green_status" >"$GREEN_RESULTS/$green_index"
  ) 2>"$MCP_TEST_TMP/green-$green_index.err" &
  MCP_TEST_PIDS="$MCP_TEST_PIDS $!"
done
if ! wait_for_count "$GREEN_MARKERS" 2; then
  sed -n '1,80p' "$MCP_TEST_TMP"/green-*.err >&2
  fail "GREEN atomic admission did not start two node_repl backends"
fi
wait_for_count "$GREEN_RESULTS" 1 ||
  fail "GREEN atomic admission did not reject the excess backend"
MCP_TEST_OBSERVED_NODE_REPL=3
MCP_TEST_OBSERVED_CODEGRAPH=0
MCP_TEST_UNMANAGED_NODE_REPL=1
MCP_TEST_UNMANAGED_CODEGRAPH=0
GREEN_STATUS=$(run_fixture "$GREEN_STATE" 50 0 \
  "$ROOT/scripts/mcp-admission" status --json)
unset MCP_TEST_OBSERVED_NODE_REPL MCP_TEST_OBSERVED_CODEGRAPH \
  MCP_TEST_UNMANAGED_NODE_REPL MCP_TEST_UNMANAGED_CODEGRAPH
printf '%s\n' "$GREEN_STATUS" | jq -e '
  .resource.state == "GREEN" and
  .limits.node_repl == 2 and
  .leases.active.node_repl == 2 and
  .observed_processes.active.node_repl == 3 and
  .observed_processes.unmanaged.node_repl == 1 and
  .leases.invalid == 0
' >/dev/null || fail "GREEN node_repl leases are not bounded at two"
touch "$GREEN_STOP"
for green_pid in $MCP_TEST_PIDS; do
  wait "$green_pid" 2>/dev/null || :
done
GREEN_CODES=$(sort "$GREEN_RESULTS"/* | tr '\n' ' ')
[ "$GREEN_CODES" = "0 0 75 " ] ||
  fail "GREEN concurrent results were not exactly two admits and one deny"
grep -F 'server-instance-limit-reached' "$MCP_TEST_TMP"/green-*.err \
  >/dev/null || fail "GREEN excess denial was not visible"
if grep -R -F "$MCP_BACKEND" \
  "$GREEN_STATE/codex-environment/mcp-admission/leases" >/dev/null 2>&1; then
  fail "MCP lease persisted a backend command"
fi
pass "GREEN node_repl admission is atomic and bounded"

GREEN_STALE_BEFORE=$(find \
  "$GREEN_STATE/codex-environment/mcp-admission/leases" \
  -type f -print | wc -l | tr -d ' ')
[ "$GREEN_STALE_BEFORE" -eq 2 ] ||
  fail "completed GREEN backends did not leave two stale PID leases"
run_fixture "$GREEN_STATE" 50 0 \
  "$ROOT/scripts/mcp-admission" run --server node_repl -- /usr/bin/true
GREEN_STALE_AFTER=$(find \
  "$GREEN_STATE/codex-environment/mcp-admission/leases" \
  -type f -print | wc -l | tr -d ' ')
[ "$GREEN_STALE_AFTER" -eq 1 ] ||
  fail "next launch did not prune dead PID leases before recording its lease"
pass "dead PID leases are pruned only by the next launch"

CODEGRAPH_STATE="$MCP_TEST_TMP/codegraph-state"
CODEGRAPH_MARKER="$MCP_TEST_TMP/codegraph-marker"
CODEGRAPH_STOP="$MCP_TEST_TMP/codegraph-stop"
run_fixture "$CODEGRAPH_STATE" 50 0 \
  "$ROOT/scripts/mcp-admission" run --server codegraph -- \
  "$MCP_BACKEND" "$CODEGRAPH_MARKER" "$CODEGRAPH_STOP" &
CODEGRAPH_PID=$!
MCP_TEST_PIDS="$MCP_TEST_PIDS $CODEGRAPH_PID"
codegraph_wait=0
while [ ! -e "$CODEGRAPH_MARKER" ] && [ "$codegraph_wait" -lt 100 ]; do
  codegraph_wait=$((codegraph_wait + 1))
  sleep 0.05
done
[ -e "$CODEGRAPH_MARKER" ] || fail "GREEN CodeGraph backend did not start"
if run_fixture "$CODEGRAPH_STATE" 50 0 \
  "$ROOT/scripts/mcp-admission" run --server codegraph -- /usr/bin/true \
  2>"$MCP_TEST_TMP/codegraph-deny.err"; then
  fail "GREEN admitted a second CodeGraph backend"
else
  CODEGRAPH_DENY_STATUS=$?
fi
[ "$CODEGRAPH_DENY_STATUS" -eq 75 ] ||
  fail "CodeGraph limit denial did not use exit 75"
touch "$CODEGRAPH_STOP"
wait "$CODEGRAPH_PID"
pass "GREEN CodeGraph admission is bounded at one"

YELLOW_STATE="$MCP_TEST_TMP/yellow-state"
if run_fixture "$YELLOW_STATE" 20 0 \
  "$ROOT/scripts/mcp-admission" run --server codegraph -- /usr/bin/true \
  2>"$MCP_TEST_TMP/yellow-codegraph.err"; then
  fail "YELLOW admitted CodeGraph"
else
  YELLOW_CODEGRAPH_STATUS=$?
fi
[ "$YELLOW_CODEGRAPH_STATUS" -eq 75 ] ||
  fail "YELLOW CodeGraph denial did not use exit 75"
run_fixture "$YELLOW_STATE" 20 0 \
  "$ROOT/scripts/mcp-admission" run --server node_repl -- /usr/bin/true
YELLOW_STATUS=$(run_fixture "$YELLOW_STATE" 20 0 \
  "$ROOT/scripts/mcp-admission" status --json)
printf '%s\n' "$YELLOW_STATUS" | jq -e '
  .resource.state == "YELLOW" and
  .limits == {node_repl: 1, codegraph: 0} and
  .leases.stale == 1
' >/dev/null || fail "YELLOW policy is not node_repl-only"
pass "YELLOW allows one node_repl and denies CodeGraph"

RED_STATE="$MCP_TEST_TMP/red-state"
for red_server in node_repl codegraph; do
  if run_fixture "$RED_STATE" 10 0 \
    "$ROOT/scripts/mcp-admission" run --server "$red_server" -- \
    /usr/bin/true 2>"$MCP_TEST_TMP/red-$red_server.err"; then
    fail "RED admitted $red_server"
  else
    RED_STATUS=$?
  fi
  [ "$RED_STATUS" -eq 75 ] || fail "RED denial did not use exit 75"
done
pass "RED denies both managed MCP servers"

UNKNOWN_STATE="$MCP_TEST_TMP/unknown-state"
if run_fixture "$UNKNOWN_STATE" unavailable 0 \
  "$ROOT/scripts/mcp-admission" run --server node_repl -- /usr/bin/true \
  2>"$MCP_TEST_TMP/unknown-node.err"; then
  fail "UNKNOWN admitted node_repl"
else
  UNKNOWN_DENY_STATUS=$?
fi
[ "$UNKNOWN_DENY_STATUS" -eq 75 ] ||
  fail "UNKNOWN denial did not use exit 75"
grep -F 'resource-state-disallows-server' \
  "$MCP_TEST_TMP/unknown-node.err" >/dev/null ||
  fail "UNKNOWN denial was not visible"
pass "UNKNOWN fails closed before executing an MCP backend"

INVALID_STATE="$MCP_TEST_TMP/invalid-state"
INVALID_LEASES="$INVALID_STATE/codex-environment/mcp-admission/leases"
mkdir -p "$INVALID_LEASES"
chmod 700 \
  "$INVALID_STATE/codex-environment" \
  "$INVALID_STATE/codex-environment/mcp-admission" \
  "$INVALID_LEASES"
printf '%s\n' '{}' >"$INVALID_LEASES/lease-999999.json"
chmod 600 "$INVALID_LEASES/lease-999999.json"
if run_fixture "$INVALID_STATE" 50 0 \
  "$ROOT/scripts/mcp-admission" run --server node_repl -- /usr/bin/true \
  2>"$MCP_TEST_TMP/invalid-lease.err"; then
  fail "malformed lease state did not fail closed"
else
  INVALID_STATUS=$?
fi
[ "$INVALID_STATUS" -eq 75 ] ||
  fail "malformed lease denial did not use exit 75"
grep -F 'invalid-lease-state' "$MCP_TEST_TMP/invalid-lease.err" >/dev/null ||
  fail "malformed lease denial was not visible"
pass "malformed lease state fails closed without executing a backend"
