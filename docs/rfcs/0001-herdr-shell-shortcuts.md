# RFC 0001 — Herdr shell shortcuts

Use `h` as the entry point for Herdr in both Bash and Zsh. With no arguments,
`h` opens the default session. Full Herdr commands and options work through
`h`. The shortcuts below also work after global options such as
`--session work` or `--machine dev`.

Start a named session from a project directory with `h --session work`.
Agents start in their pane's current directory. Attaching to an existing
session preserves the working directory of each pane.

Inside a Herdr pane, `codex`, `claude`, and the Configs account aliases run
in that pane. To use `h as`, invoke it from a different terminal and choose
a target pane whose foreground process is an idle shell.

Run `h codex` to split the active pane in Default and start Codex in the
calling directory. Arguments such as `h codex --model MODEL --profile PROFILE`
go to Codex. Put any `--env NAME=VALUE` options first to set environment
variables in the new pane, as in
`h codex --env RUST_LOG=debug -- --model MODEL`.
`h codex --background` leaves focus on the existing pane.
`h codex --background exec 'TASK'` runs a non-interactive Codex task there.

| Shortcut | Herdr command |
| --- | --- |
| `h sl` | `herdr session list` |
| `h sa NAME` | `herdr session attach NAME` |
| `h ss NAME` | `herdr session stop NAME` |
| `h sd NAME` | `herdr session delete NAME` |
| `h al` | `herdr agent list` |
| `h aa TARGET` | `herdr agent attach TARGET` |
| `h af TARGET` | `herdr agent focus TARGET` |
| `h ag TARGET` | `herdr agent get TARGET` |
| `h ak TARGET KEY` | `herdr agent send-keys TARGET KEY` |
| `h an TARGET NAME` | `herdr agent rename TARGET NAME` |
| `h ap TARGET TEXT` | `herdr agent prompt TARGET TEXT` |
| `h ar TARGET` | `herdr agent read TARGET` |
| `h as NAME --kind KIND --pane ID` | `herdr agent start NAME --kind KIND --pane ID` |
| `h aw TARGET --until done` | `herdr agent wait TARGET --until done` |
| `h wl` | `herdr workspace list` |
| `h wc --cwd PATH` | `herdr workspace create --cwd PATH` |
| `h wf ID` | `herdr workspace focus ID` |
| `h wn ID NAME` | `herdr workspace rename ID NAME` |
| `h wx ID` | `herdr workspace close ID` |
| `h pl` | `herdr pane list` |
| `h pc` | `herdr pane current` |
| `h pf --direction right` | `herdr pane focus --direction right` |
| `h pr ID` | `herdr pane read ID` |
| `h ps ID --direction right` | `herdr pane split ID --direction right` |
| `h px ID` | `herdr pane close ID` |
| `h pz ID` | `herdr pane zoom ID` |
| `h tl` | `herdr tab list` |
| `h tc --label NAME` | `herdr tab create --label NAME` |
| `h tf ID` | `herdr tab focus ID` |
| `h tn ID NAME` | `herdr tab rename ID NAME` |
| `h tx ID` | `herdr tab close ID` |
| `h wtl` | `herdr worktree list` |
| `h wtc --branch BRANCH` | `herdr worktree create --branch BRANCH` |
| `h wto --branch BRANCH` | `herdr worktree open --branch BRANCH` |
| `h wtr --workspace ID` | `herdr worktree remove --workspace ID` |
| `h ml` | `herdr machine list` |
| `h ms` | `herdr machine status` |
| `h is` | `herdr integration status` |
| `h sv` | `herdr status server` |
| `h cr` | `herdr server reload-config` |

For example, `h --session work al` lists agents in `work`.
`h --session work aw TARGET --until done` waits for one of them to finish.
Use `h aw --help` to see the options for that command.

Install Herdr through the [Herdr module](../../ai/herdr/README.md). A new
interactive shell loads `h` through the shared `shell/rc` loader.
