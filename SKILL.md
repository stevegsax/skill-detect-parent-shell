---
name: detect-parent-shell
description: >
  Detect which interactive shell — zsh, bash, or nu (Nushell) — launched the
  current Claude Code session, by inspecting the process tree (with a $SHELL
  fallback). Use this whenever you need the user's actual parent shell: when the
  user asks "which shell am I in?", "what shell launched Claude?", or "detect my
  shell", and before generating shell-specific commands, aliases, prompts,
  config, or syntax where zsh vs bash vs nu matters. Do not guess from $SHELL —
  that is the login shell, not necessarily the launcher — run this detector
  instead.
---

# Detect parent shell

Claude Code runs inside a Node process spawned by an interactive shell. That
shell is Claude Code's **parent process**, and its command name is the reliable
signal for which shell the user is actually in. `$SHELL` and `$ZSH_VERSION` do
*not* answer this question — see `references/how-it-works.md` for why.

## Usage

Run the bundled script and read stdout:

```bash
bash scripts/detect-parent-shell.sh
```

(Path is relative to this skill's directory; use the absolute path if you are
elsewhere.) The script is safe to run any way — as a file, as an executable, or
`eval`'d inline — because it anchors on the `claude` process rather than
counting process hops.

## Interpreting the result

- **stdout** carries a bare shell name and nothing else: `nu`, `zsh`, or `bash`.
  Branch your follow-up commands on that value.
- A **`warning:` line on stderr** means the process tree was inconclusive and
  the answer came from the `$SHELL` fallback. Treat it as lower confidence —
  `$SHELL` is the login shell, which need not be the launcher.
- **Exit code 1** with an **`unknown:`** line on stderr means neither the
  process tree nor `$SHELL` named a shell this skill recognizes. Do not assume a
  shell; ask the user or fall back to POSIX-portable commands.

## Acting on the result

Use the detected shell to choose syntax that will actually run. For example, nu
has no `export VAR=value` and uses `$env.VAR`; zsh and bash share most POSIX
syntax but differ in array indexing and some builtins. When the result is the
`$SHELL` fallback or `unknown`, prefer portable constructs over shell-specific
ones.

## How it works

`references/how-it-works.md` covers the process-tree model, why detection
anchors on the `claude` process, the name-normalization rules (login-shell `-`
prefixes and absolute paths), the `$SHELL` fallback, and platform caveats. Read
it when detection returns an unexpected result or you need to adapt the script.
