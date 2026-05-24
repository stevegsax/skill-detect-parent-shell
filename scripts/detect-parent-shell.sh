#!/usr/bin/env bash
# Identify the interactive shell that launched Claude Code.
#
# Strategy: from this process, climb the parent chain until we reach the
# `claude` (Node) process, then read the command name of *its* parent — that
# parent is the shell that launched Claude Code. Anchoring on the claude process
# rather than counting a fixed number of hops keeps detection correct no matter
# how many subshells sit between this script and claude. In particular it works
# whether the script is sourced/eval'd inline or run as `bash detect.sh`, which
# adds an extra process layer.
#
# Output contract:
#   - stdout: a bare shell name (nu | zsh | bash), nothing else.
#   - stderr: a warning when the answer came from the $SHELL fallback.
#   - exit 1: neither the process tree nor $SHELL named a known shell.

set -euo pipefail

# Normalize a `ps -o comm=` value to a bare shell name: strip a leading '-'
# (login-shell marker, e.g. -zsh) and any directory path (e.g.
# /opt/homebrew/bin/nu -> nu).
normalize() { basename "${1#-}"; }

# Process-tree readers. Both swallow errors and return empty for a dead/missing
# PID so the caller can simply test for an empty string.
comm_of() { ps -o comm= -p "$1" 2>/dev/null || true; }
ppid_of() { ps -o ppid= -p "$1" 2>/dev/null | tr -d ' ' || true; }

# Climb from the given PID to the claude/node process and echo its parent's PID.
# Returns non-zero if no claude process is found in the ancestry.
launcher_pid() {
  local pid="$1" name hops=0
  while [ -n "$pid" ] && [ "$pid" != 0 ] && [ "$pid" != 1 ] && [ "$hops" -lt 50 ]; do
    name=$(normalize "$(comm_of "$pid")")
    if [ "$name" = claude ] || [ "$name" = node ]; then
      ppid_of "$pid"
      return 0
    fi
    pid=$(ppid_of "$pid")
    hops=$((hops + 1))
  done
  return 1
}

shell=""
if pid=$(launcher_pid "$$") && [ -n "$pid" ]; then
  shell=$(normalize "$(comm_of "$pid")")
fi

case "$shell" in
  nu)   echo "nu"   ;;  # Nushell
  zsh)  echo "zsh"  ;;
  bash) echo "bash" ;;
  *)
    # Fallback: either no claude process was found in the ancestry (an unusual
    # launch), or claude's parent is something we don't recognize — a wrapper
    # script, or a shell this skill doesn't cover. Fall back to the login shell
    # in $SHELL, warning that it is lower confidence: $SHELL is the login shell,
    # which need not be the shell that actually launched Claude Code.
    fallback=$(normalize "${SHELL:-}")
    case "$fallback" in
      nu | zsh | bash)
        echo "warning: process tree gave '${shell:-<none>}'; falling back to \$SHELL" >&2
        echo "$fallback"
        ;;
      *)
        echo "unknown: process tree gave '${shell:-<none>}', \$SHELL gave '$fallback'" >&2
        exit 1
        ;;
    esac
    ;;
esac
