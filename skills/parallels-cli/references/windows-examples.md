# Windows VM Examples

Set a generic target discovered from `prlctl list --all --json`:

```bash
VM='<windows-vm-uuid-or-name>'
prlctl status "$VM"
prlctl list --info "$VM"
```

## Read-Only Guest Checks

```bash
prlctl exec "$VM" --current-user cmd.exe /d /s /c ver
prlctl exec "$VM" --current-user whoami.exe
printf '%s' '$PSVersionTable.PSVersion.ToString()' | sh "$SKILL_DIR/scripts/parallels-ps" --vm "$VM"
```

Windows PowerShell 5.1 (`powershell.exe`) is always present. Use PowerShell 7 (`pwsh.exe`, helper flag `--pwsh`) only after detecting it:

```bash
printf '%s' '(Get-Command pwsh.exe -ErrorAction SilentlyContinue).Source' | sh "$SKILL_DIR/scripts/parallels-ps" --vm "$VM"
```

## Running PowerShell

Anything beyond a one-word expression goes through the helper. Inline `-Command` breaks on quotes, `$_`, backslash paths and `-replace` as they pass the host shell, `prlctl` and PowerShell's parser, and the guest command line is capped at about 3,900 characters.

```bash
PS="$SKILL_DIR/scripts/parallels-ps"

sh "$PS" --vm "$VM" <<'EOF'
Get-CimInstance Win32_OperatingSystem | Select-Object Caption, Version, OSArchitecture | Format-List
Get-Service | Where-Object Status -eq Running | Select-Object -First 10 Name, Status
EOF

sh "$PS" --vm "$VM" ./inventory.ps1     # a host-side script file of any length
```

What it does:

- Runs as `--current-user` with `-NoProfile -NonInteractive`, output as UTF-8 without ANSI colour. Add `--pwsh` for PowerShell 7.
- Up to about 1,000 characters of script: one `-EncodedCommand` call (UTF-16LE base64).
- Longer: uploads the script in chunks to `%TEMP%\parallels-ps-*` in the guest, runs it as a script block, and deletes the chunks, also when the run cannot start or is interrupted with Ctrl-C (as far as the guest can still be reached; that delete call is given up after 20 seconds). No shared folder, no `.ps1` execution policy involved.
- The script must be UTF-8. Anything else (an old Latin-1 or a UTF-16 file) is refused with exit 2 before it is sent.
- The script runs as its own script block, so `param()`, `[CmdletBinding()]` and `using namespace` work at the top of a file. The helper passes no arguments to it: parameters get their defaults.
- A script that leaves early with `return` right after a failed command exits 0. Use `exit 1` where that matters.
- Turns PowerShell's CLIXML error stream into plain text and returns the script's exit code (`exit 3` gives 3; an unhandled `throw` or a failed last command gives 1, also when that command is a program with its own code).
- macOS keeps only the low 8 bits of an exit code, so Windows codes over 255 arrive as another number (3010 as 194, 1536 as 0). Where the code matters, print it in the script (`$LASTEXITCODE`) and read the output.
- Retries only Parallels transport errors (`PrlJob_*: Invalid argument`) that never reached the guest.

Write scripts with single-quoted PowerShell literals for paths (`'C:\Program Files'`) and keep the host here-doc quoted (`<<'EOF'`). Do not build your own base64 pipeline or copy `.ps1` files through a shared folder.

## Package Work

Detect whether `winget.exe` is available:

```bash
prlctl exec "$VM" --current-user where.exe winget.exe
```

Before an authorized install, identify the exact package ID and source. A typical pattern is:

```bash
prlctl exec "$VM" --current-user winget.exe install --exact \
  --id '<package-id>' --accept-source-agreements --accept-package-agreements
```

Package installation can prompt, reboot, or require elevation. Do not assume `--current-user` is elevated, bypass UAC, or place credentials on the command line.

## Windows Paths

Prefer PowerShell literal paths in single quotes, sent through the helper so no host shell or transport layer touches them:

```bash
sh "$SKILL_DIR/scripts/parallels-ps" --vm "$VM" <<'EOF'
Get-Item -LiteralPath 'C:\Program Files'
EOF
```

For `cmd.exe`, a digit right before `>` is read as a handle (`echo 1>>file` writes nothing); put the redirection first: `>"%TEMP%\out.txt" echo 1`.

## GUI and Recovery Flows

1. Capture the current display.
2. Inspect whether Windows is at boot, lock, UAC, desktop, or recovery UI.
3. Prefer guest execution when Tools and a session are available.
4. Use key events only for UI that cannot be controlled by guest commands.
5. Never type a password or recovery key into a logged command; use a user-controlled secure entry path.
6. Capture the result and report exactly what is visible.

For Windows security changes, preserve BitLocker recovery material and understand TPM/Secure Boot effects before changing VM configuration.
