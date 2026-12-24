#!/usr/bin/env bash
# テスト、scripts/、skills/ のスクリプトがコマンドの出力を grep -q へパイプで渡さないこと（printf に限らない）。
# grep -q は一致した時点で終わる。pipefail だと、負荷で書き手が SIGPIPE になり、
# 一致していても失敗になる。否定の検査では違反を見逃す。grep -q ... <<<"$text" を使う。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

fail() {
  echo "test-no-printf-grep-pipe: FAIL: $*" >&2
  exit 1
}

# 違反を <file>:<行番号>: <行> で出す。行末の |、|&、\ で続く行は、つないでから調べる。
# grep の前の代入と command / env など、egrep と fgrep、引数のどこにある -q も見る。
scan() { # <file>...
  LC_ALL=C awk '
    BEGIN {
      quoted = "\"([^\"\\\\]|\\\\.)*\"|\047[^\047]*\047"
      word = "([^[:space:]|;&()\"\047`\\\\]|\\\\.|" quoted ")"
      # grep の引数。引用符の外の |、;、&、括弧で終わる。2>&1 と &> は引数の続きである。
      arg = "([^|;&()\"\047`\\\\]|\\\\.|>&|&>|" quoted ")"
      prefix = "(([A-Za-z_][A-Za-z0-9_]*=" word "*|command|env|exec|-[A-Za-z-]+)[[:space:]]+)*"
      grep = "([^[:space:]|;&()\"\047]*/)?[ef]?grep"
      quiet = "[[:space:]](-[A-Za-z0-9]*q|--quiet|--silent)"
      pattern = "[^|][|]&?[[:space:]]*" prefix grep "([[:space:]]" arg "*)?" quiet
    }
    FNR == 1 { buf = "" }
    /^[[:space:]]*#/ { next }
    {
      if (buf == "") start = FNR
      line = $0
      more = (line ~ /(\\|[^|][|]&?[[:space:]]*)$/)
      sub(/\\$/, "", line)
      buf = buf line " "
      if (more) next
      if (buf ~ pattern)
        print FILENAME ":" start ": " buf
      buf = ""
    }
  ' "$@"
}

# 検査器が違反を検出できる。fixture の | は、このファイル自身を違反にしないように埋め込む。
bad() { # <template: @ がパイプになる>
  printf '%s\n' "$1" | tr '@' '|' >"$tmp/bad.sh"
  [[ -n "$(scan "$tmp/bad.sh")" ]] || fail "scanner missed: $1"
}
bad 'printf "%s\n" "$a" @ grep -q x'
bad 'if ! printf "%s\n" "$a" @ grep -F -qx -- "$b"; then'
bad 'printf "%s\n" "$a" @ sed -n 1p @ grep -Eq x'
bad 'printf "%s\n" "$a" @ grep --quiet x'
bad 'printf "%s\n" "$a" @
  grep -qF x'
bad 'printf "%s\n" "$a" \
  @ grep -qF x'
bad 'printf "%s\n" "$a" @&
  grep -qF x'
bad 'printf "%s\n" "$a" @ LC_ALL=C grep -q x'
bad 'printf "%s\n" "$a" @ A="b c" LC_ALL=C grep -qF x'
bad 'printf "%s\n" "$a" @ command grep -q x'
bad 'printf "%s\n" "$a" @ env LC_ALL=C grep -q x'
bad 'printf "%s\n" "$a" @ /usr/bin/grep -q x'
bad 'printf "%s\n" "$a" @ grep -m1 -q x'
bad 'printf "%s\n" "$a" @ grep -m 1 -q x'
bad 'printf "%s\n" "$a" @ grep -e x -q'
bad 'printf "%s\n" "$a" @ grep x -q'
bad 'printf "%s\n" "$a" @ grep -E "x@y;z" -q'
bad "printf '%s\n' \"\$a\" @ grep -E 'x@y' 2>&1 -q"
bad 'printf "%s\n" "$a" @ egrep -q x'
bad 'fm "$f" @ grep -qxF x'
bad 'git status @ grep -q x'
bad 'grep -F x "$f" @ grep -vqF y'
bad 'printf "%s\n" "$a" @ fgrep -q x'
bad 'printf "%s\n" "$a" @& grep -q x'
bad "printf$(printf '\t')'%s\\n' \"\$a\" @ grep -q x"

cat >"$tmp/good.sh" <<'FIX'
grep -qF x <<<"$a"
grep -F x <<<"$a" | grep y >/dev/null
printf '%s\n' "$a" | grep -c x
printf '%s\n' "$a" || grep -q x "$f"
printf '%s\n' "$a" | LC_ALL=C grep -c "x -q"
printf '%s\n' "$a" | grep x | tool -q
n="$(printf '%s\n' "$a" | grep -c x)"; tool -q
FIX
[[ -z "$(scan "$tmp/good.sh")" ]] || fail "scanner rejected a safe form: $(scan "$tmp/good.sh")"

hits="$(scan "$ROOT"/bin/* "$ROOT"/test/*/*.sh "$ROOT"/scripts/*.sh "$ROOT"/skills/*/scripts/*.sh)"
[[ -z "$hits" ]] || fail "use grep -q ... <<<\"\$text\" instead of a pipe:
$hits"

echo "test-no-printf-grep-pipe: OK"
