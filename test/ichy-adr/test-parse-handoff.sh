#!/usr/bin/env bash
# parse-handoff.sh の契約テスト。申し送りの項目を落とさず、項目でないものを出さない。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
PARSE="$ROOT/skills/ichy-adr/scripts/parse-handoff.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
cd "$tmp"

fail() {
  echo "test-parse-handoff: FAIL: $*" >&2
  exit 1
}

[[ -x "$PARSE" ]] || fail "parse-handoff.sh is not executable"

expect() { # <name> <expected stdout>; the RETRO body comes from stdin
  local f="$tmp/2026-12-04-$1-RETRO.md" got
  cat >"$f"
  got="$(bash "$PARSE" "$f")" || fail "$1: exit $?"
  [[ "$got" == "$2" ]] || fail "$1: [$got]"
}

expect items "$(printf 'H-001\t-\tone wrapped - nested `a\\b`\nH-002\t-\ttwo\nH-003\t-\tplain paragraph\nH-004\t-\tnumbered\nH-005\t-\tafter heading\nH-006\t-\tsecond section')" <<'MD'
## 決定と理由

- not a handoff

## 次回への申し送り

<!-- 一行の注記 -->
<!--
- commented out
## 学び・教訓
-->
- one
  wrapped
  - nested `a\b`
- 
- two

plain paragraph

1. numbered

### 追記
- after heading
- なし

## ほかの節

- outside

## 次回への申し送り

- second section
MD

expect fence "$(printf 'H-001\t-\trun this ``` ## not a heading ```\nH-002\t-\tnext')" <<'MD'
## 次回への申し送り

- run this
  ```
  ## not a heading
  ```
- next
MD

expect template "" <<'MD'
## 次回への申し送り

- 
MD
expect none "" <<'MD'
## 次回への申し送り

- なし。
MD
expect nosection "" <<'MD'
## 学び・教訓

- x
MD

printf '## 次回への申し送り\r\n\r\n- crlf\r\n' >"$tmp/2026-12-04-crlf-RETRO.md"
[[ "$(bash "$PARSE" "$tmp/2026-12-04-crlf-RETRO.md")" == "$(printf 'H-001\t-\tcrlf')" ]] || fail "crlf"

printf '## 次回への申し送り\n\n<!-- open\n- lost\n' >"$tmp/2026-12-04-open-RETRO.md"
if bash "$PARSE" "$tmp/2026-12-04-open-RETRO.md" >"$tmp/out" 2>"$tmp/err"; then
  fail "an unterminated comment should fail"
fi
grep -q 'unterminated comment' "$tmp/err" || fail "unterminated comment message"

# 見出しだけの項目は、見出しの文を項目にする。本文か「なし」が続く見出しは項目にしない
expect heading "$(printf 'H-001\t-\t未対応: X のテストが無い\nH-002\t-\tbody\nH-003\t-\tlast')" <<'MD'
## 次回への申し送り

### 未対応: X のテストが無い

### with body
- body

### 残り
- なし

### last
- 
MD

# コメントと同じ行の本文は残す
expect comment "$(printf 'H-001\t-\tafter one\nH-002\t-\tafter close\nH-003\t-\ttail\nH-004\t-\tcode `<!--` span\nH-005\t-\tlast')" <<'MD'
## 次回への申し送り

<!-- 注記 --> - after one
<!--
hidden
--> after close
- tail <!-- begins
## 学び・教訓
-->
- code `<!--` span
- last
MD

# ~~~ のフェンスと、長いフェンスの中の短いフェンス
expect fences "$(printf 'H-001\t-\ttilde ~~~ ## a ``` ~~~\nH-002\t-\tlong ```` ``` ## b ````\nH-003\t-\tnested - ```sh ## c ```\nH-004\t-\tlast')" <<'MD'
## 次回への申し送り

- tilde
  ~~~
## a
  ```
  ~~~
- long
  ````
  ```
## b
  ````
- nested
  - ```sh
## c
    ```
- last
MD

expect decision "$(printf 'H-001\t-\tx')" <<'MD'
# RETRO: 申し送りを移す

### D-001 申し送りを移す

- 次回への申し送りを読む

## 次回への申し送り

- x
MD

refuse() { # <name> <message>; the RETRO body comes from stdin
  local f="$tmp/2026-12-04-$1-RETRO.md"
  cat >"$f"
  if bash "$PARSE" "$f" >"$tmp/out" 2>"$tmp/err"; then
    fail "$1 should fail"
  fi
  [[ ! -s "$tmp/out" ]] || fail "$1 printed items"
  grep -q "$2" "$tmp/err" || fail "$1 message: $(cat "$tmp/err")"
}
for heading in '## 次回への申し送り（追記）' '### 次回への申し送り' '##  次回への申し送り' '## 申し送り' '**次回への申し送り**'; do
  printf '%s\n\n- lost\n' "$heading" | refuse odd 'unexpected handoff heading'
done
printf '## 次回への申し送り\n\n- a\n\n## 次回への申し送り（追記）\n\n- lost\n' | refuse second 'unexpected handoff heading'
printf '## 次回への申し送り\n\n<!-- a\n- lost\n<!-- b -->\n' | refuse nestedcomment 'comment opened inside a comment'
printf '## 次回への申し送り\n\n- a\n  ~~~\n- lost\n' | refuse openfence 'unterminated code fence'

ln -s "$tmp/2026-12-04-items-RETRO.md" "$tmp/2026-12-04-link-RETRO.md"
if bash "$PARSE" "$tmp/2026-12-04-link-RETRO.md" >/dev/null 2>"$tmp/err"; then
  fail "a symlink should be refused"
fi
grep -q 'refusing symlink' "$tmp/err" || fail "symlink message"

rc=0
bash "$PARSE" >/dev/null 2>&1 || rc=$?
[[ "$rc" -eq 2 ]] || fail "usage should exit 2, got $rc"

echo "test-parse-handoff: OK"
