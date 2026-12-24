# Parallels Desktop skills

![License](https://img.shields.io/badge/License-MIT-green)

An agent skill for automating [Parallels Desktop](https://www.parallels.com/products/desktop/)
for Mac and its Linux or Windows virtual machines through the official `prlctl` and `prlsrvctl`
command-line tools. Your agent discovers VMs instead of guessing names, reads local `--help`
before changing anything, and verifies every change with a fresh read.

Should work with Claude Code, Codex, Cursor, Gemini CLI, Antigravity, GitHub Copilot, OpenCode
and any other agent that reads [Agent Skills](https://agentskills.io). No test with a particular
agent is recorded.

## Skills

| Skill | What it does |
|-------|--------------|
| `parallels-cli` | Inventory, lifecycle (start, stop, suspend, clone, move, archive, unregister), CPU, memory, disks, network adapters, USB and shared folders, guest commands via Parallels Tools, screenshots and key events, snapshots and backups, host networks and preferences, sharp GNOME Retina/HiDPI scaling. Includes `parallels-doctor`, a read-only host and VM inventory, and `parallels-ps`, which runs PowerShell of any length in a Windows guest without quoting problems. |

## Install

### Any agent: the `skills` CLI

```bash
npx skills add kastruppro/parallels-skills
```

Non-interactive examples:

```bash
npx skills add kastruppro/parallels-skills -a claude-code -a codex -y   # this project
npx skills add kastruppro/parallels-skills -g -y                        # globally, all detected agents
```

### Claude Code: the plugin

```text
/plugin marketplace add kastruppro/parallels-skills
/plugin install parallels@parallels-skills
```

Use either the plugin or the `skills` CLI for Claude Code, not both, or the skill appears twice.

### Codex

`.codex-plugin/plugin.json` lets Codex load this repo as a plugin.

### Manually

Copy `skills/parallels-cli` into your agent's skills directory, for example `~/.claude/skills/`
(Claude Code) or `~/.agents/skills/` (Codex, Cursor, Gemini CLI, Antigravity, OpenCode, Copilot).

## Use

- "List my Parallels VMs and summarize their state and Parallels Tools status."
- "Start my Linux dev VM, verify it booted and show its IP addresses."
- "Run a read-only PowerShell inventory in my Windows VM."
- "Snapshot the VM before changing its CPU and memory."
- "Make GNOME text sharp at Retina density without fractional scaling."

## Safety

The skill separates read-only inspection, reversible operations and destructive work. Deleting
or unregistering VMs, removing snapshots or disks, forced stop/reset, moving, encrypting or
archiving storage, and network or licensing changes require an exact target and, where data can
be lost, your confirmation. Passwords and keys are never put on the command line or in logs.

## Requirements

- macOS with Parallels Desktop; `prlctl` and `prlsrvctl` in `PATH`.
- Parallels Tools in guests for guest command execution.

## Tested with

- The command-line limit and the transient transport errors that `parallels-ps` works around:
  measured 2026-11-05 with Parallels Desktop 27.1.0 (58756), a Windows 11 ARM64 guest
  (10.0.26300), Windows PowerShell 5.1.26100 and PowerShell 7.6.9. macOS version: not recorded.
- The offline test of `parallels-ps` and `parallels-doctor`: 2026-12-24, macOS, PowerShell 7.7.1,
  fake `prlctl`. The helper has not been run through Parallels since the changes of that day.
- The PowerShell text that `parallels-ps` sends, short and long (exit codes, `param`, byte order
  mark, quote characters, cut-off scripts), and the long runner with an unreadable, empty or
  locked chunk: 2026-12-24, Windows PowerShell 5.1.26100 on Windows 11 25H2 (26200.10075), over
  SSH instead of `prlctl`. The delete call from the Mac and its time limit were tested with the
  fake only.

## Credits

Based on [ParallelsSkill](https://github.com/wieslawsoltes/ParallelsSkill) by Wiesław Šoltés
(MIT). Parallels and Parallels Desktop are trademarks of Parallels International GmbH. This is
an independent project, not affiliated with or endorsed by Parallels.

## License

MIT - see [LICENSE](LICENSE).
