#!/bin/zsh
set -euo pipefail

wait_for_exit=false
if [[ "${1:-}" == "--wait" ]]; then
  wait_for_exit=true
elif [[ "${1:-}" == "--help" || "${1:-}" == "-h" ]]; then
  echo "Usage: $0 [--wait]"
  echo "Clear Codex Desktop remote-control enrollment state. Run only after Codex has quit."
  exit 0
elif [[ $# -gt 0 ]]; then
  echo "Unknown argument: $1" >&2
  exit 64
fi

codex_main="/Applications/Codex.app/Contents/MacOS/Codex"
if pgrep -f "$codex_main" >/dev/null 2>&1; then
  if [[ "$wait_for_exit" == true ]]; then
    echo "Waiting for Codex.app to exit..."
    while pgrep -f "$codex_main" >/dev/null 2>&1; do
      sleep 1
    done
    sleep 3
  else
    echo "Codex.app is still running. Quit Codex first, or rerun with --wait from a normal Terminal." >&2
    exit 2
  fi
fi

codex_home="${CODEX_HOME:-$HOME/.codex}"
backup_dir="$codex_home/backups/remote-control-reset/$(date +%Y%m%d-%H%M%S)"
mkdir -p "$backup_dir"

for file in \
  "$codex_home/.codex-global-state.json" \
  "$codex_home/.codex-global-state.json.bak" \
  "$codex_home/state_5.sqlite"
do
  [[ -f "$file" ]] && cp -p "$file" "$backup_dir/$(basename "$file")"
done

node_bin="/Applications/Codex.app/Contents/Resources/node"
[[ -x "$node_bin" ]] || node_bin="$(command -v node)"

"$node_bin" <<'NODE'
(async () => {
  const fs = require('fs');
  const codexHome = process.env.CODEX_HOME || `${process.env.HOME}/.codex`;
  const files = [
    `${codexHome}/.codex-global-state.json`,
    `${codexHome}/.codex-global-state.json.bak`,
  ];
  const topLevelKeys = [
    'electron-remote-control-client-enrollments',
    'electron-local-remote-control-environment-id',
    'electron-local-remote-control-installation-id',
    'added-remote-control-env-ids',
  ];

  let addon = null;
  try {
    addon = require('/Applications/Codex.app/Contents/Resources/native/remote-control-device-key.node');
  } catch {}

  const deviceKeyIds = new Set();
  for (const file of files) {
    if (!fs.existsSync(file)) continue;
    const state = JSON.parse(fs.readFileSync(file, 'utf8'));
    const enrollments = state['electron-remote-control-client-enrollments'];
    if (enrollments && typeof enrollments === 'object') {
      for (const record of Object.values(enrollments)) {
        if (record && typeof record.keyId === 'string') deviceKeyIds.add(record.keyId);
      }
    }
  }

  if (addon) {
    for (const keyId of deviceKeyIds) {
      const before = await addon.getDeviceKeyPublic(keyId).catch(() => null);
      if (before) await addon.deleteDeviceKey(keyId).catch((err) => {
        console.log(`deviceKey ${keyId}: delete failed: ${err.message}`);
      });
      const after = await addon.getDeviceKeyPublic(keyId).catch(() => null);
      console.log(`deviceKey ${keyId}: ${before ? 'found' : 'not-found-before'}, ${after ? 'still-present' : 'deleted-or-absent'}`);
    }
  }

  for (const file of files) {
    if (!fs.existsSync(file)) continue;
    const state = JSON.parse(fs.readFileSync(file, 'utf8'));
    const removed = [];
    const removedProjectIds = new Set();

    for (const key of topLevelKeys) {
      if (Object.prototype.hasOwnProperty.call(state, key)) {
        delete state[key];
        removed.push(key);
      }
    }

    const autoConnect = state['remote-connection-auto-connect-by-host-id'];
    if (autoConnect && typeof autoConnect === 'object') {
      for (const key of Object.keys(autoConnect)) {
        if (key.startsWith('remote-control:')) {
          delete autoConnect[key];
          removed.push(`remote-connection-auto-connect-by-host-id.${key}`);
        }
      }
    }

    if (Array.isArray(state['remote-projects'])) {
      state['remote-projects'] = state['remote-projects'].filter((project) => {
        if (String(project?.hostId).startsWith('remote-control:')) {
          if (typeof project.id === 'string') removedProjectIds.add(project.id);
          removed.push(`remote-projects.${project?.id ?? project?.hostId}`);
          return false;
        }
        return true;
      });
    }

    if (removedProjectIds.size > 0 && Array.isArray(state['project-order'])) {
      state['project-order'] = state['project-order'].filter((id) => !removedProjectIds.has(id));
    }

    if (String(state['selected-remote-host-id'] ?? '').startsWith('remote-control:')) {
      delete state['selected-remote-host-id'];
      removed.push('selected-remote-host-id');
    }

    const atomState = state['electron-persisted-atom-state'];
    if (atomState && typeof atomState === 'object') {
      const agentModeByHost = atomState['agent-mode-by-host-id'];
      if (agentModeByHost && typeof agentModeByHost === 'object') {
        for (const key of Object.keys(agentModeByHost)) {
          if (key.startsWith('remote-control:')) {
            delete agentModeByHost[key];
            removed.push(`electron-persisted-atom-state.agent-mode-by-host-id.${key}`);
          }
        }
      }
      const collapsed = atomState['sidebar-collapsed-groups'];
      if (collapsed && typeof collapsed === 'object') {
        for (const key of removedProjectIds) {
          if (Object.prototype.hasOwnProperty.call(collapsed, key)) {
            delete collapsed[key];
            removed.push(`electron-persisted-atom-state.sidebar-collapsed-groups.${key}`);
          }
        }
      }
    }

    fs.writeFileSync(file, JSON.stringify(state), 'utf8');
    const text = JSON.stringify(state);
    console.log(`${file}: removed ${removed.length ? removed.join(', ') : '(none)'}`);
    console.log(`  has enrollment key: ${Object.prototype.hasOwnProperty.call(state, 'electron-remote-control-client-enrollments')}`);
    console.log(`  has any remote-control auto-connect: ${Object.keys(state['remote-connection-auto-connect-by-host-id'] ?? {}).some((key) => key.startsWith('remote-control:'))}`);
    console.log(`  contains old-looking client ids: ${/\bcli_[A-Za-z0-9_ -]+/.test(text)}`);
  }
})().catch((err) => {
  console.error(err);
  process.exit(1);
});
NODE

if [[ -f "$codex_home/state_5.sqlite" ]]; then
  sqlite3 "$codex_home/state_5.sqlite" <<'SQL' || true
DELETE FROM remote_control_enrollments;
PRAGMA wal_checkpoint(PASSIVE);
SQL
fi

echo "Backups: $backup_dir"
echo "Done. Reopen Codex and inspect fresh logs if needed."
