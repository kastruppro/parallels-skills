#!/bin/sh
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
calls() { grep -c "^$1\$" "$work/calls" 2>/dev/null || true; }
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
check "long script: uploaded, run, nothing left" "$status $(calls run) $(left)" '0 1 0'
check "long script: more than one call" "$([ "$(calls upload)" -ge 1 ] && echo yes)" yes

printf '%s\n' "failures: $failures"
[ "$failures" -eq 0 ]
