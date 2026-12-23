#!/bin/bash
# tests/add-key.test.sh - the first sign-in's command (ADD_KEY_COMMAND in
# scripts/mac/lib.sh, which the Linux steps share) adds the key to the
# account's keys file and keeps every line already there, whether or not
# the file's last line ends with a line break.
# Intent: a key added to a keys file whose last line had no line break
# joined that line, so sign-in with the key failed (sshd reads one key per
# line).
#
# A bounded check: every keys file of up to 3 lines drawn from a key, a
# comment and a blank line, with and without a final line break, an empty
# file and no file, adding a key already there and a new one, under each of
# sh, bash, zsh and dash found here, run as sshd runs it (the shell with -c,
# the key on standard input).
#
# usage: tests/add-key.test.sh
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=skills/headless/scripts/mac/lib.sh
. "$HERE/../skills/headless/scripts/mac/lib.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
fails=0

there='ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIDebf+yMc0W2dMiP0mE+0P+qORoP+rmBOUCpehT2s7Ug laptop@home'
new='ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAICQ30gzWyXoodmWvlepShBuu6TZFfpCR6uFuRmyH5jw6 headless-test'
choices=("$there" '# keys for this account' '')
home="$tmp/home"
keys="$home/.ssh/authorized_keys"

# check SHELL KEY FILE [LINE...]: FILE is none (no keys file), ended (the
# LINEs, each ending with a line break) or open (the same, without the last
# line break). When a LINE already is KEY, the keys file must stay as it
# was; otherwise it must hold every LINE, each ending with a line break,
# then KEY on a line of its own.
check() {
  local sh="$1" key="$2" file="$3" l content="" want="" has=0
  shift 3
  rm -rf "$home"
  mkdir -p "$home"
  if [ "$file" != none ]; then
    mkdir -m 0700 "$home/.ssh"
    for l in "$@"; do
      content="$content$l"$'\n'
      [ "$l" != "$key" ] || has=1
    done
    want="$content"
    [ "$file" != open ] || content="${content%$'\n'}"
    printf '%s' "$content" > "$keys"
  fi
  if [ "$has" = 1 ]; then want="$content"; else want="$want$key"$'\n'; fi
  printf '%s' "$want" > "$tmp/want"
  cases=$((cases + 1))
  if ! HOME="$home" "$sh" -c "$ADD_KEY_COMMAND" <<< "$key" > "$tmp/out" 2>&1; then
    fails=$((fails + 1))
    echo "FAIL  $sh: the command failed for $(printf '%q' "$content"): $(cat "$tmp/out")"
  elif ! cmp -s "$keys" "$tmp/want"; then
    fails=$((fails + 1))
    echo "FAIL  $sh: adding the key ${key##* } to $(printf '%q' "$content") gave $(printf '%q' "$(cat "$keys"; echo .)")"
  fi
}

for name in sh bash zsh dash; do
  sh="$(command -v "$name")" || continue
  cases=0 before=$fails
  for key in "$there" "$new"; do
    check "$sh" "$key" none
    check "$sh" "$key" ended
    for n in 1 2 3; do
      total=$((3 ** n))
      for ((i = 0; i < total; i++)); do
        picked=() rest=$i
        for ((j = 0; j < n; j++)); do
          picked+=("${choices[rest % 3]}")
          rest=$((rest / 3))
        done
        check "$sh" "$key" ended "${picked[@]}"
        # A blank last line without its line break is no line at all.
        [ -z "${picked[n - 1]}" ] || check "$sh" "$key" open "${picked[@]}"
      done
    done
  done
  [ "$fails" != "$before" ] || echo "ok    $sh: $cases keys files keep every line, and get the key on a line of its own once"
done

[ "$fails" = 0 ] || { echo "$fails failed"; exit 1; }
