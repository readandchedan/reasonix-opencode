#!/usr/bin/env bash
# install.sh — symlink reasonix-opencode into opencode's global config + PATH.
# Idempotent: re-running refreshes the symlinks.
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OC_HOME="${HOME}/.config/opencode"
BIN_DIR="${HOME}/.local/bin"

AGENTS_SRC="$REPO_DIR/agents"
COMMANDS_SRC="$REPO_DIR/commands"
SCRIPTS_SRC="$REPO_DIR/scripts"

AGENTS_DST="$OC_HOME/agents"
COMMANDS_DST="$OC_HOME/commands"

link() {
  local src="$1" dst="$2"
  mkdir -p "$(dirname "$dst")"
  ln -sfn "$src" "$dst"
  printf '  linked %s -> %s\n' "$dst" "$src"
}

printf 'Installing reasonix-opencode into %s and %s\n\n' "$OC_HOME" "$BIN_DIR"

# Agent
link "$AGENTS_SRC/reasonix-rescue.md" "$AGENTS_DST/reasonix-rescue.md"

# Commands
for f in delegate delegate-plan investigate init; do
  link "$COMMANDS_SRC/$f.md" "$COMMANDS_DST/$f.md"
done

# Delegate wrapper onto PATH (cache-smoke-test stays callable by path)
link "$SCRIPTS_SRC/reasonix-delegate.sh" "$BIN_DIR/reasonix-delegate.sh"
link "$SCRIPTS_SRC/cache-smoke-test.sh" "$BIN_DIR/cache-smoke-test.sh"

# Make scripts executable regardless of source
chmod +x "$SCRIPTS_SRC"/*.sh

printf '\nDone.\n'
printf 'Make sure %s is on your PATH (it usually is on macOS/Linux).\n' "$BIN_DIR"
printf 'Verify: command -v reasonix-delegate.sh\n'
printf 'Restart opencode for the new agent/commands to be discovered.\n'

# Preflight: reasonix itself
if ! command -v reasonix >/dev/null 2>&1; then
  printf '\nNote: reasonix CLI not found. Install from github.com/esengine/deepseek-reasonix\n' >&2
  printf "and run 'reasonix setup' before delegating.\n" >&2
fi
