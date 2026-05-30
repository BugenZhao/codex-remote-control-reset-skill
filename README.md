# Codex Remote Control Reset Skill

This Codex skill diagnoses and clears stuck Codex Desktop remote-control enrollment state on macOS, especially failures like:

- `Remote-control client has been revoked`
- repeated `hasExistingEnrollment=true`
- stale `localEnrollmentClientId=cli_...`
- remote-control connections that keep reconnecting after local cache clears

## Install

Clone or copy this folder into your Codex skills directory:

```bash
mkdir -p ~/.codex/skills
git clone git@github.com:BugenZhao/codex-remote-control-reset-skill.git ~/.codex/skills/codex-remote-control-reset
```

Then ask Codex to use `$codex-remote-control-reset`.

## Manual Reset

Fully quit Codex Desktop first. Closing the window is not enough.

Then run:

```bash
~/.codex/skills/codex-remote-control-reset/scripts/clear_remote_control_state.sh
```

Or, from a normal Terminal, let the script wait for Codex to exit:

```bash
~/.codex/skills/codex-remote-control-reset/scripts/clear_remote_control_state.sh --wait
```

The script backs up local state before changing anything.

## What It Clears

- `~/.codex/.codex-global-state.json`
- `~/.codex/.codex-global-state.json.bak`
- `~/.codex/state_5.sqlite:remote_control_enrollments`
- stale `remote-control:*` auto-connect entries
- stale remote-control projects
- device keys referenced by the stale enrollment, when available

The key lesson: `state_5.sqlite:remote_control_enrollments` is not the active local client identity. The active identity is in `electron-remote-control-client-enrollments` inside `.codex-global-state.json`, and Codex can write it back from memory if the app is still running.
