# How parent-shell detection works

The detector identifies the interactive shell that launched Claude Code by
inspecting the process tree. This document explains why simpler signals fail,
how the walk works, how names are normalized, and where it can fall back or
break.

## Why the obvious approaches fail

- **`$SHELL`** holds your *login* shell, set once at login. If you log in with
  zsh and then start `nu` before running `claude`, `$SHELL` is still `/bin/zsh`.
  It says nothing about which shell actually launched Claude Code.
- **`$ZSH_VERSION` / `$BASH_VERSION`** are shell variables, not environment
  variables, so they are not normally exported into Claude Code's (Node)
  process. When they do appear, they reflect the shell that Claude Code's own
  `Bash` tool spawns to run commands — always zsh on this setup — not the
  parent shell. Nushell exports no equivalent variable.

The reliable signal is the **command name of Claude Code's parent process**.

## The process tree

A command run by Claude Code's `Bash` tool sits below the launching shell, with
the `claude` (Node) process in between:

```text
launching shell (-zsh/bash/nu) ← the target: Claude Code's parent
└── claude                     ← the Claude Code process (Node)
    └── /bin/zsh               ← the shell the Bash tool spawned ($$)
        └── ps ...             ← the running command
```

So the launching shell is the **parent of the `claude` process**.

## Why detection anchors on the `claude` process

A tempting shortcut is to count a fixed number of hops up from `$$` — e.g.
"two parents up." That breaks as soon as an extra process is inserted. Running
the detector as `bash detect.sh` (rather than inline) adds a subshell:

```text
launching shell
└── claude
    └── /bin/zsh        ← the Bash tool's shell
        └── bash        ← the `bash detect.sh` subshell ($$)
            └── ps ...
```

Now `$$` is one level lower, so a fixed two-hop walk lands on `claude` instead
of the launching shell. The same shift happens when Claude Code is started
through a wrapper script or `exec`.

The detector avoids this by **climbing the parent chain until it reaches the
`claude` (or `node`) process, then reading that process's parent**. Because it
anchors on a landmark rather than a hop count, it is correct regardless of how
many subshells sit between the script and `claude` — inline, run as a file, or
run as an executable all produce the same answer. A hop cap (50 levels) and a
stop at PID 1 bound the walk if no `claude` process is found.

## Normalizing the name

`ps -o comm=` does not return a clean shell name, so the raw value is normalized
by stripping a leading `-` and any directory path:

```bash
normalize() { basename "${1#-}"; }
```

Two cases this handles, drawn from real launches on macOS:

- **Login shells** carry a leading dash by convention — a login zsh reports as
  `-zsh`, a login bash as `-bash`. `${raw#-}` removes it.
- **Path-invoked shells** report their absolute path. Nushell from Homebrew
  reports `/opt/homebrew/bin/nu`; bash may be `/opt/homebrew/bin/bash` or the
  system `/bin/bash`. `basename` reduces these to `nu` / `bash`.

Every form converges on the bare name:

```text
-zsh                  -> zsh
/opt/homebrew/bin/nu  -> nu
-bash                 -> bash
/bin/bash             -> bash
```

## Fallback behavior

When the parent of `claude` is not a recognized shell — a wrapper process, an
unsupported shell, or no `claude` process found in the ancestry — the detector
falls back to `$SHELL` rather than failing outright:

- **Recognized parent** (`nu`/`zsh`/`bash`): name on stdout, no warning, exit 0.
- **Unrecognized parent, `$SHELL` known**: `warning:` on stderr, the `$SHELL`
  name on stdout, exit 0. Lower confidence — `$SHELL` is the login shell, not
  necessarily the launcher, so the two can disagree.
- **Neither resolves**: `unknown: ...` on stderr, nothing on stdout, exit 1.

stdout therefore always carries a bare shell name or nothing, so callers can
parse it directly while diagnostics stay out of band on stderr.

## Caveats

- `ps -o comm=` on macOS returns the executable name or path; the normalization
  above accounts for both path and login-dash forms.
- The detector recognizes `zsh`, `bash`, and `nu`. Other shells (fish, xonsh,
  …) take the `$SHELL` fallback or `unknown` path; extend the `case` statements
  in `scripts/detect-parent-shell.sh` to add more.
- Matching on `claude`/`node` assumes Claude Code's process reports one of those
  command names. If a future build renames it, update the anchor test in
  `launcher_pid()`.
