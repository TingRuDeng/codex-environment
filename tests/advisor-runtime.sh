#!/bin/sh
set -eu

TEST_DIR=$(CDPATH= cd -P -- "$(dirname -- "$0")" && pwd)
ROOT=$(CDPATH= cd -P -- "$TEST_DIR/.." && pwd)
RUNTIME_TEST_TMP=$(mktemp -d "${TMPDIR:-/tmp}/codex-advisor-runtime-test.XXXXXX")
trap 'rm -rf "$RUNTIME_TEST_TMP"' 0 HUP INT TERM

pass() {
  printf 'PASS advisor-runtime: %s\n' "$*"
}

fail() {
  printf 'FAIL advisor-runtime: %s\n' "$*" >&2
  exit 1
}

runtime() {
  env \
    HOME="$RUNTIME_TEST_TMP/home" \
    XDG_STATE_HOME="$RUNTIME_TEST_TMP/state" \
    TMPDIR="$RUNTIME_TEST_TMP/tmp" \
    "$ROOT/scripts/codex-environment" advisor-runtime "$@"
}

file_mode() {
  if stat -f '%Lp' "$1" >/dev/null 2>&1; then
    stat -f '%Lp' "$1"
  else
    stat -c '%a' "$1"
  fi
}

mkdir -p "$RUNTIME_TEST_TMP/home" "$RUNTIME_TEST_TMP/tmp" "$RUNTIME_TEST_TMP/bin"
REQUEST_DIGEST="sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
RESPONSE_DIGEST="sha256:bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
OTHER_DIGEST="sha256:cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc"

capabilities=$(runtime capabilities --json)
printf '%s\n' "$capabilities" | jq -e '
  .protocol_version == 1 and
  .runtime_version == "1.8.1" and
  .transport_included == false and
  .guarantees.send_once == true and
  .guarantees.unknown_requires_reconciliation == true and
  .guarantees.raw_content_persisted == false and
  .guarantees.remote_identifiers_persisted == false
' >/dev/null || fail "capabilities do not preserve the offline reliability boundary"
[ ! -e "$RUNTIME_TEST_TMP/state/codex-environment" ] ||
  fail "capability probe created local state"
pass "capability probe is read-only and protocol-bound"

doctor=$(runtime doctor --json)
printf '%s\n' "$doctor" | jq -e '
  .condition == "READY" and
  .ledger_count == 0 and
  .active_count == 0 and
  .state_created == false
' >/dev/null || fail "empty state Doctor is not ready"
[ ! -e "$RUNTIME_TEST_TMP/state/codex-environment" ] ||
  fail "runtime Doctor created local state"
pass "Doctor is read-only before first mutation"

ln -s "$ROOT/scripts/codex-environment" "$RUNTIME_TEST_TMP/bin/codex-environment"
env \
  HOME="$RUNTIME_TEST_TMP/home" \
  XDG_STATE_HOME="$RUNTIME_TEST_TMP/state" \
  TMPDIR="$RUNTIME_TEST_TMP/tmp" \
  "$RUNTIME_TEST_TMP/bin/codex-environment" \
    advisor-runtime capabilities --json >/dev/null ||
  fail "PATH-style symlink launcher cannot resolve the release scripts"
pass "dispatcher supports a PATH-discoverable symlink"

if runtime prepare \
  --request-id missing-privacy \
  --project-label 'Private Project Name' \
  --advisor-type requirements-architecture \
  --request-digest "$REQUEST_DIGEST" \
  --json >/dev/null 2>&1; then
  fail "prepare accepted a request without privacy attestation"
fi
[ ! -e "$RUNTIME_TEST_TMP/state/codex-environment" ] ||
  fail "rejected prepare created local state"
pass "privacy attestation is required before state creation"

prepared=$(runtime prepare \
  --request-id request-1 \
  --project-label 'Private Project Name' \
  --advisor-type requirements-architecture \
  --request-digest "$REQUEST_DIGEST" \
  --privacy-reviewed \
  --json)
printf '%s\n' "$prepared" | jq -e '
  .state == "PREPARED" and
  .attempt == 1 and
  .request_id == "request-1" and
  .advisor_type == "requirements-architecture" and
  .request_digest == $digest and
  (.route_key | test("^sha256:[0-9a-f]{64}$")) and
  .transport == null and
  .last_error == null and
  (has("project_label") | not) and
  (has("raw_request") | not) and
  (has("raw_response") | not) and
  (has("conversation_id") | not)
' --arg digest "$REQUEST_DIGEST" >/dev/null ||
  fail "prepared ledger contains invalid or forbidden fields"
LEDGER="$RUNTIME_TEST_TMP/state/codex-environment/advisor-runtime/requests/request-1.json"
[ "$(file_mode "$LEDGER")" = 600 ] || fail "ledger mode is not 0600"
[ "$(file_mode "${LEDGER%/*}")" = 700 ] || fail "request directory mode is not 0700"
if grep -F 'Private Project Name' "$LEDGER" >/dev/null 2>&1; then
  fail "project label leaked into the local ledger"
fi
pass "prepare stores only a hashed route and private metadata"

if runtime prepare \
  --request-id duplicate-route \
  --project-label 'Private Project Name' \
  --advisor-type requirements-architecture \
  --request-digest "$OTHER_DIGEST" \
  --privacy-reviewed \
  --json >/dev/null 2>&1; then
  fail "single-flight accepted a second active request on the same route"
fi
pass "single-flight rejects a second project/advisor request"

runtime prepare \
  --request-id other-advisor \
  --project-label 'Private Project Name' \
  --advisor-type troubleshooting \
  --request-digest "$OTHER_DIGEST" \
  --privacy-reviewed \
  --json >/dev/null
runtime mark-error \
  --request-id other-advisor \
  --request-digest "$OTHER_DIGEST" \
  --category provider-unavailable \
  --json >/dev/null
pass "different advisor types have independent single-flight routes"

runtime begin-send \
  --request-id request-1 \
  --request-digest "$REQUEST_DIGEST" \
  --transport codex-app \
  --json >/dev/null
if runtime begin-send \
  --request-id request-1 \
  --request-digest "$REQUEST_DIGEST" \
  --transport browser \
  --json >/dev/null 2>&1; then
  fail "a second send started while the first send was unresolved"
fi
runtime mark-unknown \
  --request-id request-1 \
  --request-digest "$REQUEST_DIGEST" \
  --json >/dev/null
if runtime begin-send \
  --request-id request-1 \
  --request-digest "$REQUEST_DIGEST" \
  --transport browser \
  --json >/dev/null 2>&1; then
  fail "UNKNOWN request was resent without reconciliation"
fi
if runtime confirm-submitted \
  --request-id request-1 \
  --request-digest "$REQUEST_DIGEST" \
  --json >/dev/null 2>&1; then
  fail "UNKNOWN request bypassed explicit reconciliation"
fi
runtime reconcile \
  --request-id request-1 \
  --request-digest "$REQUEST_DIGEST" \
  --outcome inconclusive \
  --json | jq -e '.state == "UNKNOWN" and .attempt == 1' >/dev/null ||
  fail "inconclusive reconciliation did not preserve UNKNOWN"
reconciled=$(runtime reconcile \
  --request-id request-1 \
  --request-digest "$REQUEST_DIGEST" \
  --outcome absent \
  --json)
printf '%s\n' "$reconciled" | jq -e '
  .state == "PREPARED" and
  .attempt == 2 and
  .transport == null and
  .last_reconciliation.outcome == "absent"
' >/dev/null || fail "confirmed absence did not create a safe new attempt"
pass "UNKNOWN is fail-closed until explicit remote absence"

runtime begin-send \
  --request-id request-1 \
  --request-digest "$REQUEST_DIGEST" \
  --transport browser \
  --json >/dev/null
runtime confirm-submitted \
  --request-id request-1 \
  --request-digest "$REQUEST_DIGEST" \
  --json >/dev/null
runtime observe-response \
  --request-id request-1 \
  --request-digest "$REQUEST_DIGEST" \
  --response-digest "$RESPONSE_DIGEST" \
  --json >/dev/null
runtime capture \
  --request-id request-1 \
  --request-digest "$REQUEST_DIGEST" \
  --advisory-status READY \
  --json >/dev/null
verified=$(runtime verify \
  --request-id request-1 \
  --request-digest "$REQUEST_DIGEST" \
  --json)
printf '%s\n' "$verified" | jq -e '
  .state == "VERIFIED" and
  .attempt == 2 and
  .transport == "browser" and
  .response_digest == $response and
  .advisory_status == "READY"
' --arg response "$RESPONSE_DIGEST" >/dev/null ||
  fail "normal response path did not reach VERIFIED"
pass "response capture requires ordered local verification"

runtime prepare \
  --request-id auth-request \
  --project-label 'Private Project Name' \
  --advisor-type release-review \
  --request-digest "$OTHER_DIGEST" \
  --privacy-reviewed \
  --json >/dev/null
runtime mark-error \
  --request-id auth-request \
  --request-digest "$OTHER_DIGEST" \
  --category auth-required \
  --json | jq -e '
    .state == "AUTH_REQUIRED" and
    .last_error.resume_state == "PREPARED"
  ' >/dev/null || fail "auth error did not record its safe resume state"
runtime resume \
  --request-id auth-request \
  --request-digest "$OTHER_DIGEST" \
  --condition auth-restored \
  --json | jq -e '.state == "PREPARED" and .attempt == 1' >/dev/null ||
  fail "auth recovery changed an attempt that never started sending"
runtime begin-send \
  --request-id auth-request \
  --request-digest "$OTHER_DIGEST" \
  --transport codex-app \
  --json >/dev/null
if runtime mark-error \
  --request-id auth-request \
  --request-digest "$OTHER_DIGEST" \
  --category auth-required \
  --json >/dev/null 2>&1; then
  fail "SUBMITTING authentication error bypassed UNKNOWN reconciliation"
fi
runtime status --request-id auth-request --json |
  jq -e '.state == "SUBMITTING" and .attempt == 1' >/dev/null ||
  fail "rejected SUBMITTING error mutated the request"
runtime mark-unknown \
  --request-id auth-request \
  --request-digest "$OTHER_DIGEST" \
  --json >/dev/null
runtime reconcile \
  --request-id auth-request \
  --request-digest "$OTHER_DIGEST" \
  --outcome absent \
  --json | jq -e '.state == "PREPARED" and .attempt == 2' >/dev/null ||
  fail "SUBMITTING auth error did not require confirmed remote absence"
runtime mark-error \
  --request-id auth-request \
  --request-digest "$OTHER_DIGEST" \
  --category provider-unavailable \
  --json >/dev/null
pass "authentication recovery cannot bypass UNKNOWN after send begins"

runtime prepare \
  --request-id rate-request \
  --project-label 'Private Project Name' \
  --advisor-type troubleshooting \
  --request-digest "$REQUEST_DIGEST" \
  --privacy-reviewed \
  --json >/dev/null
runtime begin-send \
  --request-id rate-request \
  --request-digest "$REQUEST_DIGEST" \
  --transport codex-app \
  --json >/dev/null
runtime confirm-submitted \
  --request-id rate-request \
  --request-digest "$REQUEST_DIGEST" \
  --json >/dev/null
runtime mark-error \
  --request-id rate-request \
  --request-digest "$REQUEST_DIGEST" \
  --category rate-limited \
  --retry-after 30 \
  --json | jq -e '
    .state == "RATE_LIMITED" and
    .last_error.resume_state == "SUBMITTED_CONFIRMED" and
    .last_error.retry_after_seconds == 30
  ' >/dev/null || fail "post-submit rate limit lost its resume state"
runtime resume \
  --request-id rate-request \
  --request-digest "$REQUEST_DIGEST" \
  --condition retry-window-elapsed \
  --json | jq -e '
    .state == "SUBMITTED_CONFIRMED" and .attempt == 1
  ' >/dev/null || fail "post-submit recovery incorrectly enabled another send"
runtime mark-error \
  --request-id rate-request \
  --request-digest "$REQUEST_DIGEST" \
  --category deadline-exceeded \
  --json >/dev/null
pass "post-submit rate recovery cannot become a duplicate send"

runtime prepare \
  --request-id terminal-request \
  --project-label 'Private Project Name' \
  --advisor-type requirements-architecture \
  --request-digest "$OTHER_DIGEST" \
  --privacy-reviewed \
  --json >/dev/null
runtime mark-error \
  --request-id terminal-request \
  --request-digest "$OTHER_DIGEST" \
  --category invalid-response \
  --json >/dev/null
pass "terminal requests release their single-flight route"

RUNTIME_ROOT="$RUNTIME_TEST_TMP/state/codex-environment/advisor-runtime"
mkdir "$RUNTIME_ROOT/lock"
chmod 700 "$RUNTIME_ROOT/lock"
if runtime doctor --json >"$RUNTIME_TEST_TMP/locked-doctor.json" 2>/dev/null; then
  fail "Doctor accepted a stale advisor runtime lock"
fi
jq -e '.condition == "BLOCKED" and .lock_present == true' \
  "$RUNTIME_TEST_TMP/locked-doctor.json" >/dev/null ||
  fail "Doctor did not explain the stale lock"
if runtime prepare \
  --request-id locked-request \
  --project-label 'Private Project Name' \
  --advisor-type requirements-architecture \
  --request-digest "$REQUEST_DIGEST" \
  --privacy-reviewed \
  --json >/dev/null 2>&1; then
  fail "mutation ignored an existing advisor runtime lock"
fi
[ -d "$RUNTIME_ROOT/lock" ] || fail "runtime removed a lock it did not own"
rmdir "$RUNTIME_ROOT/lock"
pass "stale locks fail closed and remain for manual inspection"

TERMINAL_LEDGER="$RUNTIME_ROOT/requests/terminal-request.json"
jq '. + {raw_request: "forbidden-test-marker"}' \
  "$TERMINAL_LEDGER" >"$RUNTIME_TEST_TMP/corrupt.json"
cp "$RUNTIME_TEST_TMP/corrupt.json" "$TERMINAL_LEDGER"
chmod 600 "$TERMINAL_LEDGER"
if runtime doctor --json >"$RUNTIME_TEST_TMP/corrupt-doctor.json" 2>/dev/null; then
  fail "Doctor accepted an undeclared raw ledger field"
fi
jq -e '.condition == "BLOCKED" and .invalid_count == 1' \
  "$RUNTIME_TEST_TMP/corrupt-doctor.json" >/dev/null ||
  fail "Doctor did not report the corrupt ledger"
pass "ledger schema rejects raw or undeclared persisted content"

jq 'del(.raw_request)' "$TERMINAL_LEDGER" \
  >"$RUNTIME_TEST_TMP/restored-ledger.json"
cp "$RUNTIME_TEST_TMP/restored-ledger.json" "$TERMINAL_LEDGER"
chmod 600 "$TERMINAL_LEDGER"
mv "$TERMINAL_LEDGER" "$RUNTIME_ROOT/requests/mismatched-name.json"
if runtime doctor --json >"$RUNTIME_TEST_TMP/mismatch-doctor.json" 2>/dev/null; then
  fail "Doctor accepted a ledger whose filename disagrees with request_id"
fi
jq -e '.condition == "BLOCKED" and .invalid_count == 1' \
  "$RUNTIME_TEST_TMP/mismatch-doctor.json" >/dev/null ||
  fail "Doctor did not report the mismatched ledger filename"
pass "Doctor rejects mismatched or invalid request ledger filenames"
