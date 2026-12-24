# AGENTS.md - parallels-skills

An Agent Skill that lets AI agents inspect and automate Parallels Desktop for Mac and its Linux
or Windows VMs with `prlctl` and `prlsrvctl`. This repo is two things at once:

1. An [Agent Skills](https://agentskills.io/specification) collection installable into any agent
   with `npx skills add kastruppro/parallels-skills` (Vercel's `skills` CLI).
2. A Claude Code plugin + marketplace (`/plugin marketplace add kastruppro/parallels-skills`,
   then `/plugin install parallels@parallels-skills`).

Based on [wieslawsoltes/ParallelsSkill](https://github.com/wieslawsoltes/ParallelsSkill)
(MIT, commit `a1434b6`). Keep the upstream copyright line in `LICENSE`.

## Layout

```
skills/parallels-cli/SKILL.md                  the skill; `name` in frontmatter == folder name
skills/parallels-cli/references/               topic guides, loaded on demand from SKILL.md
skills/parallels-cli/scripts/parallels-doctor  read-only host and VM inventory (POSIX sh)
skills/parallels-cli/scripts/parallels-ps      runs PowerShell in a Windows guest without quoting/length limits
skills/parallels-cli/scripts/tests/            offline test (fake prlctl) and a smoke test against a real Windows VM
skills/parallels-cli/agents/openai.yaml        Codex UI metadata for the skill
.claude-plugin/plugin.json                     Claude Code plugin "parallels" (skills only)
.claude-plugin/marketplace.json                marketplace "parallels-skills", one plugin, source "./"
.codex-plugin/plugin.json                      Codex plugin manifest, skills -> ./skills/
```

## Rules for editing skills

- Follow the Agent Skills spec: frontmatter `name` (lowercase kebab, equal to the folder name,
  max 64 chars) and `description` (max 1024 chars). The description decides whether an agent
  uses the skill: say what it does AND when, with the words a user would actually say.
- Keep `SKILL.md` short (well under 500 lines). Long material goes in `references/`, linked by
  a relative path one level from `SKILL.md`.
- Write tool-neutral instructions. Refer to the script as `$SKILL_DIR/scripts/...` so it works
  wherever the skill is installed.
- Scripts are POSIX `sh` with only macOS built-ins (`awk`, `iconv`, `base64`, `fold`, and `perl` for the
  time limit on the guest clean-up, which runs without a limit if `perl` is missing).
  `parallels-doctor` must stay read-only.
- PowerShell in a Windows guest always goes through `parallels-ps`; never document inline
  `powershell.exe -Command`, hand-made base64 or shared-folder `.ps1` workarounds.
- Treat local `prlctl <cmd> --help` as the syntax authority; cite first-party Parallels docs for
  new workflows.
- No absolute paths to anyone's machine, no real VM names, UUIDs or credentials. Use placeholders.
- Use plain hyphens, not em/en dashes.

## Checks before committing

```bash
# skills discovered by the skills CLI (needs Node.js)
npx skills add ./ --list

# plugin + marketplace manifests
claude plugin validate .

# offline test with a fake prlctl; needs no Parallels, runs the PowerShell locally if pwsh is installed
sh skills/parallels-cli/scripts/tests/parallels-ps-test.sh

# script syntax, a read-only doctor run, and the parallels-ps smoke test. The last three commands
# need a Mac with Parallels Desktop and a running Windows VM; without that, report them as not run
sh -n skills/parallels-cli/scripts/parallels-doctor
sh -n skills/parallels-cli/scripts/parallels-ps
sh skills/parallels-cli/scripts/parallels-doctor
sh skills/parallels-cli/scripts/tests/parallels-ps-smoke.sh '<windows-vm-name-or-uuid>'
sh skills/parallels-cli/scripts/tests/parallels-ps-smoke.sh '<windows-vm-name-or-uuid>' --pwsh

# no personal paths
git grep -nE "/Users/|/home/[a-z]" -- skills && echo "FOUND - fix before commit"
```

## Git

Conventional Commits, one line. Do not push without an explicit instruction.
