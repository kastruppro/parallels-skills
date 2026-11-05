#!/bin/sh
# Smoke test for parallels-ps against a running Windows VM. Read-only apart from the
# helper's own temporary files in the guest's %TEMP%.
# Usage: sh parallels-ps-smoke.sh '<windows-vm-name-or-uuid>' [--pwsh]

set -u

vm=${1:?usage: parallels-ps-smoke.sh <windows-vm-name-or-uuid> [--pwsh]}
shift
ps="$(dirname "$0")/../parallels-ps"
edition=Desktop
[ "${1:-}" = '--pwsh' ] && edition=Core
failures=0

run() {
  sh "$ps" --vm "$vm" "$@"
}

check() {
  if [ "$2" = "$3" ]; then
    printf 'ok   %s\n' "$1"
  else
    printf 'FAIL %s: expected [%s] got [%s]\n' "$1" "$3" "$2"
    failures=$((failures + 1))
  fi
}

check "edition" "$(printf '%s' '$PSVersionTable.PSEdition' | run "$@" | tr -d '\r')" "$edition"

quoting=$(cat <<'EOF'
$p = 'C:\Program Files\x "y"'
Write-Output (($p -replace '\\', '/') + " $('æøå')")
EOF
)
check "quoting and unicode" "$(printf '%s' "$quoting" | run "$@" | tr -d '\r')" 'C:/Program Files/x "y" æøå'

printf 'exit 3' | run "$@" >/dev/null 2>&1
check "short exit code" "$?" 3

errtext=$(printf 'throw "boom & <x>"' | run "$@" 2>&1 >/dev/null | tr -d '\r')
check "plain-text errors" "$(printf '%s' "$errtext" | grep -qF 'boom & <x>' && echo found)" found
check "no ANSI or CLIXML in errors" "$(printf '%s' "$errtext" | grep -cE "$(printf '\033')|_x[0-9A-F]{4}_|CLIXML")" 0

table=$(printf '%s' "Get-Item -LiteralPath 'C:\\Windows' | Format-Table Name, Attributes" | run "$@")
check "no ANSI in table output" "$(printf '%s' "$table" | grep -c "$(printf '\033')")" 0

long=$(i=0; while [ "$i" -lt 400 ]; do printf '$n = %s  # padding padding padding\n' "$i"; i=$((i + 1)); done
  printf 'Write-Output "long $n"\nexit 4')
out=$(printf '%s' "$long" | run "$@")
check "long exit code" "$?" 4
check "long script output" "$(printf '%s' "$out" | tr -d '\r')" 'long 399'

leftover=$(printf '%s' '@(Get-ChildItem $env:TEMP -Filter "parallels-ps-*").Count' | run "$@" | tr -d '\r')
check "no leftover chunks" "$leftover" 0

[ "$failures" -eq 0 ]
