#!/bin/sh
# shellcheck disable=SC2016 # the cases are PowerShell text
# Offline test for parallels-ps and parallels-doctor. A fake prlctl, first in PATH, decodes what it
# is sent and, where pwsh is installed, runs it locally with %TEMP% pointing at a temp folder.
# It says nothing about Windows PowerShell 5.1 or Parallels; parallels-ps-smoke.sh does that.
# Usage: sh parallels-ps-test.sh

set -u

scripts=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d -t parallels-ps-test) || exit 1
trap 'rm -rf "$work"' EXIT
mkdir "$work/bin" "$work/guest"
failures=0
pwsh=$(command -v pwsh || true)

cat >"$work/bin/prlctl" <<'FAKE'
#!/bin/sh
[ "$1" = exec ] || { echo "fake prlctl $*"; exit 0; }
shift 3 # exec, VM, --current-user
if [ "$1" = cmd.exe ]; then
  cmd=$4
  case $cmd in
    del*)
      echo del >>"$FAKE/calls"
      [ "${FAKE_HANG_DEL:-}" != 1 ] || { echo "PrlJob_Fake: Invalid argument" >&2; exec sleep 60; }
      chmod u+w "$FAKE/guest"
      [ "${FAKE_NO_DEL:-}" != 1 ] || exit 9
      # a second Ctrl-C reaches the helper and its delete call alike
      [ "${FAKE_INTERRUPT_DEL:-}" != 1 ] || kill -INT "$PPID" "$$"
      name=${cmd#*\%TEMP%\\}
      rm -f "$FAKE/guest/${name%%\**}"*
      ;;
    *)
      echo upload >>"$FAKE/calls"
      name=${cmd#*\%TEMP%\\}
      printf '%s\n' "${cmd##* echo }" >"$FAKE/guest/${name%%\"*}"
      [ "${FAKE_INTERRUPT:-}" != 1 ] || kill -INT "$PPID"
      ;;
  esac
  exit 0
fi
echo run >>"$FAKE/calls"
if [ "${FAKE_NO_SHELL:-}" = 1 ]; then
  echo 'fake: program not found' >&2
  exit 127
fi
[ "${FAKE_UNREADABLE:-}" != 1 ] || chmod 000 "$FAKE/guest/"*
[ "${FAKE_LOCKED:-}" != 1 ] || chmod a-w "$FAKE/guest"
[ "${FAKE_EMPTY:-}" != 1 ] || for f in "$FAKE/guest/"*; do : >"$f"; done
for enc; do :; done
printf '%s' "$enc" | base64 -D | iconv -f UTF-16LE -t UTF-8 >"$FAKE/sent.ps1"
[ -n "$FAKE_PWSH" ] || exit 0
TEMP="$FAKE/guest" exec "$FAKE_PWSH" -NoProfile -NonInteractive -EncodedCommand "$enc"
FAKE

cat >"$work/bin/prlsrvctl" <<'FAKE'
#!/bin/sh
case "$1 $2" in
  'net list') exit 1 ;;
esac
echo "fake prlsrvctl $*"
FAKE
chmod +x "$work/bin/prlctl" "$work/bin/prlsrvctl"

export FAKE="$work" FAKE_PWSH="$pwsh"
PATH="$work/bin:$PATH"

check() {
  if [ "$2" = "$3" ]; then
    printf 'ok   %s\n' "$1"
  else
    printf 'FAIL %s: expected [%s] got [%s]\n' "$1" "$3" "$2"
    failures=$((failures + 1))
  fi
}

# run <script-file> [options]: sets status and out, and starts with an empty guest
run() {
  file=$1
  shift
  rm -f "$work/calls" "$work/sent.ps1" "$work/guest/"*
  status=0
  sh "$scripts/parallels-ps" --vm test-vm "$@" "$file" >"$work/out" 2>"$work/err" || status=$?
  out=$(tr -d '\r' <"$work/out")
}
calls() { cat "$work/calls" 2>/dev/null | grep -c "^$1\$" || true; }
left() { find "$work/guest" -type f | wc -l | tr -d ' '; }
# pad <file>: comment lines that push a script past the short limit
pad() {
  i=0
  while [ "$i" -lt 60 ]; do
    printf '# padding padding padding padding padding\n'
    i=$((i + 1))
  done >>"$1"
}
s="$work/s.ps1"
need_pwsh() {
  [ -n "$pwsh" ] && return 0
  printf 'skip %s: pwsh is not installed\n' "$1"
  return 1
}

# transport
printf "Write-Output 'hello'\n" >"$s"
run "$s"
check "short script: one run, no upload" "$status $(calls run) $(calls upload)" '0 1 0'
if need_pwsh 'short script output'; then check "short script output" "$out" 'hello'; fi
pad "$s"
run "$s"
check "long script: uploaded and run" "$status $(calls run)" '0 1'
# the runner removes the chunks, so this needs a fake that can run it
if need_pwsh 'long script leaves nothing'; then check "long script leaves nothing" "$(left)" 0; fi
check "long script: more than one call" "$([ "$(calls upload)" -ge 1 ] && echo yes)" yes

# uploaded pieces never stay behind, and cleaning up does not change the exit code
printf '"x"\n' >"$s"
pad "$s"
export FAKE_NO_SHELL=1
run "$s"
check 'start fails: exit code, pieces left' "$status $(left)" '127 0'
export FAKE_NO_DEL=1
run "$s"
check 'start fails, delete fails too: exit code' "$status $(calls del)" '127 1'
unset FAKE_NO_SHELL FAKE_NO_DEL
export FAKE_INTERRUPT=1
run "$s"
check 'Ctrl-C during upload: exit code, run, pieces left' "$status $(calls run) $(left)" '130 0 0'
unset FAKE_INTERRUPT
run "$s"
check 'good run: no extra delete call' "$status $(calls del)" '0 0'

# a file that is not UTF-8 is refused before anything reaches the guest
refused() {
  run "$s"
  check "$1: refused" "$status $(calls run) $(calls upload)" '2 0 0'
}
printf "Write-Output 'step 1'\n# \370\nthrow 'x'\n" >"$s"
refused 'short Latin-1 script'
pad "$s"
printf '# \370\n' >>"$s"
refused 'long Latin-1 script'

# the mark that Windows editors put first in a UTF-8 file
printf '\357\273\277$Path = "C:/Temp/old"\n"[$Path]"\n' >"$s"
if need_pwsh 'BOM'; then
  run "$s"
  check 'BOM, file' "$status $out" '0 [C:/Temp/old]'
  out=$(sh "$scripts/parallels-ps" --vm test-vm <"$s" 2>/dev/null | tr -d '\r')
  check 'BOM, stdin' "$out" '[C:/Temp/old]'
  pad "$s"
  run "$s"
  check 'BOM, long' "$status $out" '0 [C:/Temp/old]'
fi

# exit codes and script files with their own first statement, short and long alike
both() { # both <name> <expected "status output"> <script>
  need_pwsh "$1" || return 0
  printf '%s\n' "$3" >"$s"
  run "$s"
  check "$1, short" "$status $out" "$2"
  pad "$s"
  run "$s"
  check "$1, long" "$status $out" "$2"
}
both 'last command fails' '1 ' 'Get-Item /nope-1'
both 'failing command in a block' '1 ' 'if ($true) { Get-Item /nope-1 }'
both "last program's code" '1 ' "& '$pwsh' -NoProfile -c 'exit 7'"
both 'exit N' '4 ' 'exit 4'
both 'throw' '1 ' 'throw "boom"'
both 'earlier failure only' '0 ok' 'Get-Item /nope-1; "ok"'
both 'param block' '0 [x][]' 'param($a = "x", $b)
"[$a][$b]"'
both 'CmdletBinding' '0 x' '[CmdletBinding()]
param($a = "x")
$a'
both 'using namespace' '0 0' 'using namespace System.Text
[StringBuilder]::new().Length'
both 'missing mandatory parameter' '1 ' 'param([Parameter(Mandatory)]$a)
"ran"'
both 'quote characters' "0 ' ‘ ’ ‚ ‛" "@'
' ‘ ’ ‚ ‛
'@"
both 'no runner variables' '0 clean' 'if ($b64 -or $parts) { exit 7 }; "clean"'
both 'cut off after =' '1 ' '"a"
$x ='
both 'trailing comment' '0 a' '"a" # done'
both 'here-string last' '0 a' "@'
a
'@"
both 'empty script' '0 ' ''
both 'trailing backtick' '1 ' 'Get-Item /nope-1 `'

# a piece the runner cannot read must never end as success
printf '"ran"\n' >"$s"
pad "$s"
if need_pwsh 'unreadable piece'; then
  export FAKE_UNREADABLE=1
  run "$s"
  check 'unreadable piece: exit code, output, pieces left' "$status [$out] $(left)" '1 [] 0'
  unset FAKE_UNREADABLE
fi

# pieces the runner cannot delete: the script does not run and the helper deletes them
if need_pwsh 'locked pieces'; then
  export FAKE_LOCKED=1
  run "$s"
  check 'locked pieces: exit code, output, pieces left' "$status [$out] $(left)" '1 [] 0'
  unset FAKE_LOCKED
  chmod u+w "$work/guest"
fi

# NUL bytes (UTF-16 without a mark) are refused before the shell drops them
printf 'e\000x\000i\000t\000\n\000' >"$s"
refused 'UTF-16 script without BOM'
status=0
sh "$scripts/parallels-ps" --vm test-vm <"$s" >/dev/null 2>&1 || status=$?
check 'UTF-16 on stdin: refused' "$status $(calls run)" '2 0'
run "$work/missing.ps1"
check 'missing file: fails, nothing sent' "$([ "$status" -ne 0 ] && echo failed) $(calls run)" 'failed 0'

# a second Ctrl-C does not stop the clean-up
printf '"x"\n' >"$s"
pad "$s"
export FAKE_INTERRUPT=1 FAKE_INTERRUPT_DEL=1
run "$s"
check 'Ctrl-C twice: exit code, pieces left' "$status $(left)" '130 0'
unset FAKE_INTERRUPT FAKE_INTERRUPT_DEL

# the quoting must not depend on the locale of the Mac
printf '"a"\n' >"$s"
export LC_ALL=ja_JP.SJIS
run "$s"
check 'SJIS locale: exit code, one run' "$status $(calls run)" '0 1'
unset LC_ALL

# an empty piece (a full guest disk) must never end as success
printf '"ran"\n' >"$s"
pad "$s"
if need_pwsh 'empty piece'; then
  export FAKE_EMPTY=1
  run "$s"
  check 'empty piece: exit code, output, pieces left' "$status [$out] $(left)" '1 [] 0'
  unset FAKE_EMPTY
fi
# the runner's own error setting does not reach the user's script
both 'error preference' '0 Continue' '"$ErrorActionPreference"'

# a delete call that hangs is given up, and the exit code of the run stays
printf '"x"\n' >"$s"
pad "$s"
export FAKE_NO_SHELL=1 FAKE_HANG_DEL=1 PARALLELS_PS_CLEANUP_SECONDS=2
start=$(date +%s)
run "$s"
check 'hanging delete: exit code, one try, given up in time' "$status $(calls del) $([ $(($(date +%s) - start)) -lt 40 ] && echo yes)" '127 1 yes'
# 0 would switch the limit off
PARALLELS_PS_CLEANUP_SECONDS=0
start=$(date +%s)
run "$s"
check 'hanging delete, limit 0: given up in time' "$([ $(($(date +%s) - start)) -lt 40 ] && echo yes)" yes
unset FAKE_NO_SHELL FAKE_HANG_DEL PARALLELS_PS_CLEANUP_SECONDS

# the doctor goes on to the chosen VM when the network list fails (the fake prlsrvctl does)
status=0
sh "$scripts/parallels-doctor" --vm test-vm >"$work/out" 2>&1 || status=$?
check 'doctor: network list fails' "$status $(grep -c '^fake prlctl list --info test-vm$' "$work/out")" '0 1'

printf '%s\n' "failures: $failures"
[ "$failures" -eq 0 ]
