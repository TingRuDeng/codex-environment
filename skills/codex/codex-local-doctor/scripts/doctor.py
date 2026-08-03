#!/usr/bin/env python3
"""Read-only health checks for this machine's Codex development setup."""

from __future__ import annotations

import argparse
import json
import os
import re
import signal
import shutil
import subprocess
import sys
from dataclasses import asdict, dataclass
from pathlib import Path
from typing import Any, Dict, List, Optional, Sequence, Tuple

try:
    import tomllib  # type: ignore[attr-defined]
except ModuleNotFoundError:
    import tomli as tomllib  # type: ignore[no-redef]


STATUS_ORDER = {"ok": 0, "info": 0, "warn": 1, "error": 2}
EXPECTED_STATUS_LINE = [
    "model-with-reasoning",
    "git-branch",
    "context-remaining",
    "five-hour-limit",
    "weekly-limit",
]


@dataclass
class Check:
    name: str
    status: str
    detail: str


class Report:
    def __init__(self) -> None:
        self.checks: List[Check] = []

    def add(self, name: str, status: str, detail: str) -> None:
        self.checks.append(Check(name=name, status=status, detail=detail))

    @property
    def overall(self) -> str:
        severity = max((STATUS_ORDER[item.status] for item in self.checks), default=0)
        return {0: "ok", 1: "warning", 2: "error"}[severity]

    def emit(self, as_json: bool) -> None:
        if as_json:
            print(
                json.dumps(
                    {
                        "overall": self.overall,
                        "checks": [asdict(item) for item in self.checks],
                    },
                    ensure_ascii=True,
                    indent=2,
                )
            )
            return

        print(f"Codex local doctor: {self.overall.upper()}")
        for item in self.checks:
            print(f"[{item.status.upper():5}] {item.name}: {item.detail}")


def run(
    command: Sequence[str],
    *,
    timeout: float = 5,
    cwd: Optional[Path] = None,
) -> Tuple[int, str, str]:
    try:
        process = subprocess.Popen(
            list(command),
            cwd=str(cwd) if cwd else None,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            start_new_session=os.name != "nt",
        )
        try:
            stdout, stderr = process.communicate(timeout=timeout)
        except subprocess.TimeoutExpired:
            if os.name != "nt":
                os.killpg(process.pid, signal.SIGKILL)
            else:
                process.kill()
            process.communicate()
            return 124, "", f"timed out after {timeout:g}s"
        return process.returncode, stdout.strip(), stderr.strip()
    except subprocess.TimeoutExpired:
        return 124, "", f"timed out after {timeout:g}s"
    except OSError as exc:
        return 127, "", str(exc)


def load_toml(path: Path) -> Dict[str, Any]:
    with path.open("rb") as handle:
        return tomllib.load(handle)


def parse_version(text: str) -> Optional[str]:
    match = re.search(r"\b(\d+\.\d+\.\d+(?:[-+][0-9A-Za-z.-]+)?)\b", text)
    return match.group(1) if match else None


def format_gib(byte_count: int) -> str:
    return f"{byte_count / (1024 ** 3):.1f} GiB"


def check_cli(report: Report, home: Path) -> None:
    executable = shutil.which("codex")
    if not executable:
        report.add("cli.current", "error", "codex is not on PATH")
        return

    code, stdout, stderr = run([executable, "--version"])
    version = parse_version(stdout)
    if code == 0 and version:
        report.add("cli.current", "ok", f"{version} at {executable}")
    else:
        report.add("cli.current", "error", stderr or stdout or f"exit {code}")
        return

    managed_versions: Dict[str, str] = {}
    standalone = home / ".local/bin/codex"
    if standalone.exists():
        code, stdout, _ = run([str(standalone), "--version"], timeout=3)
        standalone_version = parse_version(stdout)
        if code == 0 and standalone_version:
            managed_versions["standalone"] = standalone_version

    nvm_root = home / ".nvm/versions/node"
    for node_dir in sorted(nvm_root.glob("*")):
        candidate = node_dir / "bin/codex"
        if not candidate.exists():
            continue
        code, stdout, _ = run([str(candidate), "--version"], timeout=3)
        candidate_version = parse_version(stdout)
        if code == 0 and candidate_version:
            managed_versions[f"nvm-{node_dir.name}"] = candidate_version

    current_mismatches = [
        f"{name}={candidate}"
        for name, candidate in managed_versions.items()
        if candidate != version
    ]
    if current_mismatches:
        report.add(
            "cli.duplicates",
            "info",
            "inactive versions differ: " + ", ".join(current_mismatches),
        )
    else:
        summary = ", ".join(f"{name}={value}" for name, value in managed_versions.items())
        report.add("cli.duplicates", "ok", summary or "no additional managed installs")


def check_config(report: Report, codex_home: Path) -> Dict[str, Any]:
    config_path = codex_home / "config.toml"
    if not config_path.is_file():
        report.add("config.toml", "error", f"missing: {config_path}")
        return {}

    try:
        config = load_toml(config_path)
    except (OSError, ValueError) as exc:
        report.add("config.toml", "error", f"parse failed: {exc}")
        return {}

    report.add("config.toml", "ok", "valid TOML")
    features = config.get("features", {})
    multi_agent = features.get("multi_agent_v2", {})
    expected = {
        "enabled": True,
        "hide_spawn_agent_metadata": True,
        "tool_namespace": "agents",
        "max_concurrent_threads_per_session": 3,
        "min_wait_timeout_ms": 10000,
        "default_wait_timeout_ms": 30000,
        "max_wait_timeout_ms": 120000,
    }
    mismatches = [
        f"{key}={multi_agent.get(key)!r}"
        for key, value in expected.items()
        if multi_agent.get(key) != value
    ]
    if mismatches:
        report.add("config.multi_agent_v2", "warn", ", ".join(mismatches))
    else:
        report.add("config.multi_agent_v2", "ok", "expected V2 settings are active")

    if "agents" in config:
        report.add("config.agents_table", "info", "optional [agents] table is present")
    else:
        report.add("config.agents_table", "ok", "optional [agents] table is absent")

    if features.get("hooks", True) is False:
        report.add("config.hooks", "warn", "hooks are explicitly disabled")
    else:
        report.add("config.hooks", "ok", "hooks are enabled")

    status_line = config.get("tui", {}).get("status_line")
    if status_line == EXPECTED_STATUS_LINE:
        report.add("config.status_line", "ok", "lightweight TUI status line is configured")
    else:
        report.add("config.status_line", "warn", f"unexpected value: {status_line!r}")
    return config


def check_goal_checkpoint_rules(
    report: Report,
    codex_home: Path,
    config: Dict[str, Any],
) -> None:
    features = config.get("features", {})
    if features.get("goals", True) is False:
        report.add("config.goals", "warn", "goals are explicitly disabled")
    else:
        executable = shutil.which("codex")
        enabled: Optional[bool] = None
        if executable:
            code, stdout, _ = run([executable, "features", "list"], timeout=5)
            if code == 0:
                for line in stdout.splitlines():
                    fields = line.split()
                    if fields and fields[0] == "goals":
                        enabled = fields[-1].lower() == "true"
                        break
        if enabled is True:
            report.add("config.goals", "ok", "goals feature is enabled")
        elif enabled is False:
            report.add("config.goals", "warn", "goals feature is unavailable or disabled")
        else:
            report.add("config.goals", "info", "goals are not disabled; runtime state unavailable")

    agents_path = codex_home / "AGENTS.md"
    if not agents_path.is_file():
        report.add("agents.goal_checkpoint", "error", f"missing: {agents_path}")
        return
    try:
        text = agents_path.read_text(encoding="utf-8")
    except OSError as exc:
        report.add("agents.goal_checkpoint", "error", str(exc))
        return

    required = {
        "section": "Goal 与 Checkpoint",
        "explicit activation": "`create_goal`",
        "recovery": "`get_goal`",
        "terminal update": "`update_goal`",
        "checkpoint fields": "验证证据",
        "drift handling": "报告漂移",
    }
    missing = [label for label, marker in required.items() if marker not in text]
    if missing:
        report.add(
            "agents.goal_checkpoint",
            "warn",
            "missing rules: " + ", ".join(missing),
        )
    else:
        report.add(
            "agents.goal_checkpoint",
            "ok",
            "activation, checkpoint, completion, blocking, and recovery rules are configured",
        )


def check_default_agent(report: Report, codex_home: Path) -> None:
    path = codex_home / "agents/default.toml"
    if not path.is_file():
        report.add("agent.default", "error", f"missing: {path}")
        return
    try:
        config = load_toml(path)
    except (OSError, ValueError) as exc:
        report.add("agent.default", "error", f"parse failed: {exc}")
        return

    expected = {
        "model": "gpt-5.6-luna",
        "model_reasoning_effort": "low",
    }
    mismatches = [
        f"{key}={config.get(key)!r}"
        for key, value in expected.items()
        if config.get(key) != value
    ]
    transport_errors = []
    if config.get("features", {}).get("image_generation") is not False:
        mismatches.append("features.image_generation is not false")
    mcp_servers = config.get("mcp_servers", {})
    for server_name in ("node_repl", "codegraph"):
        server = (
            mcp_servers.get(server_name, {})
            if isinstance(mcp_servers, dict)
            else {}
        )
        if not isinstance(server, dict):
            transport_errors.append(f"mcp_servers.{server_name} is not a table")
            continue
        if server.get("enabled") is not False:
            mismatches.append(f"mcp_servers.{server_name}.enabled is not false")
        command = server.get("command")
        url = server.get("url")
        has_command = isinstance(command, str) and bool(command.strip())
        has_url = isinstance(url, str) and bool(url.strip())
        if not has_command and not has_url:
            transport_errors.append(
                f"mcp_servers.{server_name} has no complete command or url transport"
            )
    if transport_errors:
        report.add(
            "agent.default",
            "error",
            ", ".join(transport_errors + mismatches),
        )
    elif mismatches:
        report.add("agent.default", "warn", ", ".join(mismatches))
    else:
        report.add(
            "agent.default",
            "ok",
            "gpt-5.6-luna, low reasoning, image generation off, and high-cost "
            "MCP disabled with complete transports",
        )


def hook_references_script(groups: Any, script_path: Path) -> bool:
    if not isinstance(groups, list):
        return False
    for group in groups:
        if not isinstance(group, dict):
            continue
        for handler in group.get("hooks", []):
            if not isinstance(handler, dict):
                continue
            if str(script_path) in str(handler.get("command", "")):
                return True
    return False


def has_resource_admission_hook(groups: Any, command: str) -> bool:
    if not isinstance(groups, list):
        return False
    for group in groups:
        if not isinstance(group, dict):
            continue
        if group.get("matcher") != "^(spawn_agent|Agent)$":
            continue
        for handler in group.get("hooks", []):
            if not isinstance(handler, dict):
                continue
            if (
                handler.get("type") == "command"
                and handler.get("command") == command
                and handler.get("timeout") == 3
            ):
                return True
    return False


def check_hook(report: Report, codex_home: Path, config: Dict[str, Any]) -> None:
    hooks_path = codex_home / "hooks.json"
    session_script = codex_home / "hooks/session_start_drift.py"
    stop_script = codex_home / "hooks/stop_validation_reminder.py"
    resource_command = str(
        Path.home() / ".local/bin/codex-environment"
    ) + " resource-admission --hook-audit"
    if not hooks_path.is_file():
        report.add("hook.session_start", "warn", "hooks.json is missing")
        report.add("hook.stop_validation", "warn", "hooks.json is missing")
        report.add("hook.resource_admission", "warn", "hooks.json is missing")
        return
    try:
        hooks = json.loads(hooks_path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        report.add("hook.session_start", "error", f"invalid hooks.json: {exc}")
        report.add("hook.stop_validation", "error", f"invalid hooks.json: {exc}")
        report.add("hook.resource_admission", "error", f"invalid hooks.json: {exc}")
        return

    hook_map = hooks.get("hooks", {})
    session_groups = hook_map.get("SessionStart", [])
    if not session_groups:
        report.add("hook.session_start", "warn", "SessionStart is not configured")
    elif not hook_references_script(session_groups, session_script):
        report.add("hook.session_start", "warn", "SessionStart does not reference the drift script")
    elif not session_script.is_file():
        report.add("hook.session_start", "error", f"script is missing: {session_script}")
    else:
        report.add("hook.session_start", "ok", "read-only drift hook is configured")

    stop_groups = hook_map.get("Stop", [])
    if not stop_groups:
        report.add("hook.stop_validation", "warn", "Stop is not configured")
    elif not hook_references_script(stop_groups, stop_script):
        report.add("hook.stop_validation", "warn", "Stop does not reference the validation script")
    elif not stop_script.is_file():
        report.add("hook.stop_validation", "error", f"script is missing: {stop_script}")
    else:
        try:
            source = stop_script.read_text(encoding="utf-8")
        except OSError as exc:
            report.add("hook.stop_validation", "error", str(exc))
            return
        required = ["stop_hook_active", "GIT_OPTIONAL_LOCKS", '"decision": "block"']
        missing = [marker for marker in required if marker not in source]
        if missing:
            report.add(
                "hook.stop_validation",
                "warn",
                "missing safety markers: " + ", ".join(missing),
            )
        else:
            report.add(
                "hook.stop_validation",
                "ok",
                "read-only, loop-guarded completion reminder is configured",
            )

    resource_groups = hook_map.get("PreToolUse", [])
    if not resource_groups:
        report.add("hook.resource_admission", "warn", "PreToolUse is not configured")
    elif not has_resource_admission_hook(resource_groups, resource_command):
        report.add(
            "hook.resource_admission",
            "warn",
            "PreToolUse does not have the exact audit-only spawn matcher",
        )
    else:
        report.add(
            "hook.resource_admission",
            "ok",
            "exact spawn matcher invokes audit-only resource admission",
        )

    state = config.get("hooks", {}).get("state", {})
    trusted_events = set()
    if isinstance(state, dict):
        for key, value in state.items():
            if not isinstance(value, dict) or not value.get("trusted_hash"):
                continue
            if str(key).startswith(f"{hooks_path}:session_start:"):
                trusted_events.add("SessionStart")
            if str(key).startswith(f"{hooks_path}:stop:"):
                trusted_events.add("Stop")
            if str(key).startswith(f"{hooks_path}:pre_tool_use:"):
                trusted_events.add("PreToolUse")
    missing_trust = [
        event
        for event in ("SessionStart", "Stop", "PreToolUse")
        if event not in trusted_events
    ]
    if missing_trust:
        report.add(
            "hook.trust",
            "warn",
            "review required for: " + ", ".join(missing_trust),
        )
    else:
        report.add(
            "hook.trust",
            "ok",
            "SessionStart, Stop, and PreToolUse hooks are trusted",
        )


def check_resource_admission(report: Report, home: Path) -> None:
    executable = home / ".local/bin/codex-environment"
    if not executable.is_file() or not os.access(executable, os.X_OK):
        report.add(
            "resource.admission",
            "warn",
            f"command unavailable: {executable}",
        )
        return

    code, stdout, stderr = run(
        [str(executable), "resource-admission", "--json"],
        timeout=5,
    )
    if code != 0:
        report.add(
            "resource.admission",
            "warn",
            stderr or stdout or f"exit {code}",
        )
        return
    try:
        payload = json.loads(stdout)
    except json.JSONDecodeError:
        report.add("resource.admission", "warn", "command returned non-JSON output")
        return

    state = payload.get("state")
    admission = payload.get("admission", {})
    valid = (
        payload.get("schema_version") == 1
        and payload.get("role") == "subagent-resource-admission"
        and payload.get("mode") == "audit-only"
        and payload.get("enforcement") is False
        and state in {"GREEN", "YELLOW", "RED", "UNKNOWN"}
        and admission.get("hard_session_thread_cap") == 3
        and admission.get("max_additional_subagents") in {0, 1, 2}
    )
    if not valid:
        report.add("resource.admission", "warn", "unexpected contract output")
        return
    report.add(
        "resource.admission",
        "ok",
        f"audit-only state={state}, max additional subagents="
        f"{admission['max_additional_subagents']}",
    )


def check_codegraph(report: Report, config: Dict[str, Any], repo_path: Path) -> None:
    server = config.get("mcp_servers", {}).get("codegraph", {})
    command_text = server.get("command")
    if not command_text:
        report.add("codegraph.mcp", "warn", "CodeGraph MCP is not configured")
        return

    command = Path(os.path.expanduser(str(command_text)))
    wrapped = False
    if command.name == "codex-environment":
        args = server.get("args")
        wrapper_prefix = [
            "mcp-admission",
            "run",
            "--server",
            "codegraph",
            "--",
        ]
        if (
            not isinstance(args, list)
            or args[: len(wrapper_prefix)] != wrapper_prefix
            or len(args) <= len(wrapper_prefix)
            or not isinstance(args[len(wrapper_prefix)], str)
        ):
            report.add(
                "codegraph.mcp",
                "warn",
                "invalid CodeGraph MCP admission wrapper arguments",
            )
            return
        command = Path(os.path.expanduser(args[len(wrapper_prefix)]))
        wrapped = True
    if not command.is_file() or not os.access(command, os.X_OK):
        report.add("codegraph.mcp", "warn", f"binary unavailable: {command}")
        return

    code, stdout, stderr = run([str(command), "--version"], timeout=3)
    if code == 0:
        detail = f"version {stdout or 'unknown'}"
        if wrapped:
            detail += " via MCP admission wrapper"
        report.add("codegraph.mcp", "ok", detail)
    else:
        report.add("codegraph.mcp", "warn", stderr or stdout or f"exit {code}")

    code, stdout, _ = run(["git", "-C", str(repo_path), "rev-parse", "--show-toplevel"], timeout=2)
    if code != 0:
        report.add("codegraph.repo", "info", "current path is not inside a Git repository")
        return

    root = Path(stdout)
    index = root / ".codegraph"
    if not index.is_dir():
        report.add("codegraph.repo", "info", "no index in current repository; no init attempted")
        return

    code, stdout, stderr = run([str(command), "status", str(root), "--json"], timeout=5)
    if code == 0:
        try:
            json.loads(stdout)
            report.add("codegraph.repo", "ok", f"indexed: {root}")
        except json.JSONDecodeError:
            report.add("codegraph.repo", "warn", "status returned non-JSON output")
    else:
        report.add("codegraph.repo", "warn", stderr or stdout or f"status exit {code}")


def check_context_pack(report: Report, repo_path: Path) -> None:
    code, stdout, _ = run(["git", "-C", str(repo_path), "rev-parse", "--show-toplevel"], timeout=2)
    if code != 0:
        return
    root = Path(stdout)
    candidates = [
        root / "AGENTS.md",
        root / "docs/README.md",
        root / "docs/AI_CONTEXT.md",
        root / "scripts/validate_docs.py",
    ]
    present = [str(path.relative_to(root)) for path in candidates if path.is_file()]
    if present:
        report.add("context.pack", "info", ", ".join(present))
    else:
        report.add("context.pack", "info", "no project-context-bootstrap authority pack detected")


def configured_external_volume() -> Optional[Path]:
    configured = os.environ.get("CODEX_LOCAL_DOCTOR_EXTERNAL_VOLUME", "").strip()
    if not configured:
        return None
    candidate = Path(configured).expanduser()
    return candidate if candidate.is_absolute() else None


def check_storage(report: Report, home: Path, external_volume: Optional[Path]) -> None:
    internal = shutil.disk_usage(home)
    internal_status = "warn" if internal.free < 20 * 1024 ** 3 else "ok"
    report.add("storage.internal", internal_status, f"{format_gib(internal.free)} free")

    if external_volume is None:
        report.add(
            "storage.external",
            "info",
            "disabled; set CODEX_LOCAL_DOCTOR_EXTERNAL_VOLUME to inspect one",
        )
        return

    if not external_volume.is_dir() or not os.path.ismount(external_volume):
        report.add("storage.external", "warn", f"{external_volume} is not mounted")
    else:
        external = shutil.disk_usage(external_volume)
        status = "warn" if external.free < 50 * 1024 ** 3 else "ok"
        report.add("storage.external", status, f"{format_gib(external.free)} free")


def check_sqlite_log(
    report: Report,
    codex_home: Path,
    external_volume: Optional[Path],
) -> None:
    log_path = codex_home / "logs_2.sqlite"
    if not log_path.exists() and not log_path.is_symlink():
        report.add("storage.logs_2", "info", "logs_2.sqlite is absent")
        return

    if log_path.is_symlink():
        target = log_path.resolve(strict=False)
        if external_volume is not None:
            try:
                target.relative_to(external_volume)
                status = "ok"
            except ValueError:
                status = "info"
        else:
            status = "info"
        report.add("storage.logs_2", status, f"symlink -> {target}")
        return

    try:
        size = log_path.stat().st_size
        report.add("storage.logs_2", "info", f"regular file, {format_gib(size)}")
    except OSError as exc:
        report.add("storage.logs_2", "warn", str(exc))


def check_native_doctor(report: Report, timeout: float) -> None:
    executable = shutil.which("codex")
    if not executable:
        return
    code, stdout, stderr = run([executable, "doctor", "--json"], timeout=timeout)
    if code == 124:
        report.add("doctor.native", "warn", stderr)
        return
    if code != 0:
        report.add("doctor.native", "warn", stderr or stdout or f"exit {code}")
        return
    try:
        payload = json.loads(stdout)
    except json.JSONDecodeError:
        report.add("doctor.native", "warn", "returned non-JSON output")
        return
    status = payload.get("overallStatus") or payload.get("overall_status") or "completed"
    report.add("doctor.native", "ok", str(status))


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--json", action="store_true", help="emit machine-readable JSON")
    parser.add_argument("--repo", type=Path, default=Path.cwd(), help="repository path to inspect")
    parser.add_argument("--native", action="store_true", help="also run the built-in codex doctor")
    parser.add_argument(
        "--native-timeout",
        type=float,
        default=20,
        help="timeout in seconds for built-in doctor (default: 20)",
    )
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    home = Path.home()
    codex_home = Path(os.environ.get("CODEX_HOME", home / ".codex")).expanduser()
    repo_path = args.repo.expanduser().resolve()
    external_volume = configured_external_volume()
    report = Report()

    check_cli(report, home)
    config = check_config(report, codex_home)
    check_goal_checkpoint_rules(report, codex_home, config)
    check_default_agent(report, codex_home)
    check_hook(report, codex_home, config)
    check_resource_admission(report, home)
    check_codegraph(report, config, repo_path)
    check_context_pack(report, repo_path)
    check_storage(report, home, external_volume)
    check_sqlite_log(report, codex_home, external_volume)
    if args.native:
        check_native_doctor(report, max(1, args.native_timeout))

    report.emit(args.json)
    return 1 if report.overall == "error" else 0


if __name__ == "__main__":
    sys.exit(main())
