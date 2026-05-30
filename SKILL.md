---
name: codex-remote-control-reset
description: Diagnose and clear stuck Codex Desktop remote-control enrollment state on macOS, especially failures like "Remote-control client has been revoked", repeated `hasExistingEnrollment=true`, stale `localEnrollmentClientId`, or remote-control connections that keep reconnecting after cache clears. Use when inspecting Codex app logs, resetting local remote-control enrollment/cache, or recovering a broken Codex remote-control connection.
---

# Codex Remote Control Reset

## Workflow

1. Inspect current logs first:

```bash
logdir="$HOME/Library/Logs/com.openai.codex/$(date +%Y/%m/%d)"
ls -lt "$logdir"/*.log | head
rg -n 'remote_control_client|Remote-control client|hasExistingEnrollment|localEnrollmentClientId|transport_connect_failed|connect_from_config_apply_failed' "$logdir"/*.log
```

2. If logs show `Remote-control client has been revoked` with `hasExistingEnrollment=true`, clear local state only while Codex Desktop is fully quit. Closing the window is not enough.

3. Run:

```bash
~/.codex/skills/codex-remote-control-reset/scripts/clear_remote_control_state.sh
```

Use `--wait` only from a normal Terminal if Codex is still running:

```bash
~/.codex/skills/codex-remote-control-reset/scripts/clear_remote_control_state.sh --wait
```

4. Reopen Codex and re-check fresh logs. Success means the old `localEnrollmentClientId` no longer appears and the app either starts a new authorization/enrollment flow or connects cleanly.

## Important Details

- The durable state file is `$HOME/.codex/.codex-global-state.json` plus `.bak`.
- The misleading SQLite table `$HOME/.codex/state_5.sqlite:remote_control_enrollments` stores discovered remote environments, not the active local client identity.
- The active client identity lives under `electron-remote-control-client-enrollments` and includes `clientId`, `keyId`, and account user id.
- If Codex is running, it can flush its in-memory global state back to disk and resurrect the revoked `clientId`. Always quit Codex before clearing.
- Also remove stale `remote-control:*` auto-connect entries and remote projects; otherwise Codex may immediately reconnect to an old revoked environment.

## Script Behavior

`scripts/clear_remote_control_state.sh`:

- Refuses to run while Codex is active unless `--wait` is passed.
- Backs up `.codex-global-state.json`, `.bak`, and `state_5.sqlite`.
- Removes remote-control enrollment, local environment/install ids, discovered remote-control ids, auto-connect entries, and remote-control projects.
- Attempts to delete device keys referenced by the enrollment via Codex's native device-key addon.
- Deletes rows from `state_5.sqlite.remote_control_enrollments` if present.
- Prints verification output.
