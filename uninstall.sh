#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
MANIFEST="${XDG_STATE_HOME:-$HOME/.local/state}/blackshell/installed-files.tsv"
log() { printf '[BlackShell] %s\n' "$*"; }

if [[ "${1:-}" != --yes ]]; then
  printf 'Remove unchanged BlackShell-managed configuration files? Backups and personal data are kept.\n'
  read -r -p '[y/N] ' answer
  [[ "${answer,,}" == y || "${answer,,}" == yes ]] || { log "Cancelled."; exit 0; }
fi

if [[ ! -f "$MANIFEST" ]]; then
  log "No installation manifest was found; no files were removed."
  exit 0
fi

while IFS=$'\t' read -r target source; do
  [[ -n "$target" && -n "$source" ]] || continue
  case "$target" in "$HOME"/*) ;; *) log "Ignoring out-of-home manifest path: $target"; continue ;; esac
  case "$source" in "$ROOT"/*) ;; *) log "Ignoring source outside this project: $source"; continue ;; esac
  resolved="$(realpath -m -- "$target")"
  case "$resolved" in "$HOME"/*) ;; *) log "Ignoring path outside the home directory: $target"; continue ;; esac
  same=0
  if [[ -f "$target" && ! -L "$target" ]]; then
    if grep -q '@HOME@' "$source"; then
      cmp -s -- "$target" <(python3 -c 'from pathlib import Path; import sys; print(Path(sys.argv[1]).read_text().replace("@HOME@", sys.argv[2]), end="")' "$source" "$HOME") && same=1
    else
      cmp -s -- "$source" "$target" && same=1
    fi
  fi
  if (( same )); then
    rm -- "$target"
    log "Removed unchanged managed file: $target"
  elif [[ -e "$target" || -L "$target" ]]; then
    log "Kept modified file: $target"
  fi
done < "$MANIFEST"

log "Uninstall finished. Backups, wallpapers, settings and modified files were left untouched."
