#!/usr/bin/env bash
# テストが printf の出力を grep -q へパイプで渡さないこと。
# grep -q は一致した時点で終わる。pipefail だと、負荷で printf が SIGPIPE になり、
# 一致していても失敗になる。否定の検査では違反を見逃す。grep -q ... <<<"$text" を使う。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

fail() {
  echo "test-no-printf-grep-pipe: FAIL: $*" >&2
  exit 1
}

# 違反を <file>:<行番号>: <行> で出す。行末の | と \ で続く行は、つないでから調べる。
scan() { # <file>...
  LC_ALL=C awk '
    FNR == 1 { buf = "" }
    /^[[:space:]]*#/ { next }
    {
      if (buf == "") start = FNR
      line = $0
      more = (line ~ /(\\|[^|]\|[[:space:]]*)$/)
      sub(/\\$/, "", line)
      buf = buf line " "
      if (more) next
      if (buf ~ /printf .*[^|]\|[[:space:]]*grep[[:space:]]+(-[A-Za-z-]+[[:space:]]+)*(-[A-Za-z]*q|--quiet|--silent)/)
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

cat >"$tmp/good.sh" <<'FIX'
grep -qF x <<<"$a"
grep -F x <<<"$a" | grep y >/dev/null
printf '%s\n' "$a" | grep -c x
printf '%s\n' "$a" || grep -q x "$f"
FIX
[[ -z "$(scan "$tmp/good.sh")" ]] || fail "scanner rejected a safe form: $(scan "$tmp/good.sh")"

hits="$(scan "$ROOT"/test/*/*.sh)"
[[ -z "$hits" ]] || fail "use grep -q ... <<<\"\$text\" instead of a pipe:
$hits"

echo "test-no-printf-grep-pipe: OK"
